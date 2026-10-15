import {
  DriveTogetherDestination,
  DriveTogetherSession,
  DriveTogetherTripSummary,
  Env,
} from '../types';
import { FirestoreClient, FirestoreTransaction } from '../firebase/firestore';
import { sendDriveTogetherNotification } from '../firebase/fcm';

export const DRIVE_TOGETHER_MAX_PARTICIPANTS = 10;
export const DRIVE_TOGETHER_OPEN = new Set(['lobby', 'active']);
export const DRIVE_TOGETHER_CONTINUING = new Set(['joined', 'ready', 'driving', 'arrived']);

export function identifier(value: any): string {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) {
    throw new Error('Invalid identifier');
  }
  return value;
}

export function friendshipId(a: string, b: string): string {
  return [identifier(a), identifier(b)].sort().join('_');
}

export function generateSessionId(): string {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  const array = new Uint8Array(20);
  crypto.getRandomValues(array);
  return Array.from(array, (byte) => chars[byte % chars.length]).join('');
}

export function validateDestination(dest: any): DriveTogetherDestination | null {
  if (!dest || typeof dest !== 'object') return null;
  const name = typeof dest.name === 'string' ? dest.name.trim() : '';
  const lat = typeof dest.latitude === 'number' ? dest.latitude : NaN;
  const lon = typeof dest.longitude === 'number' ? dest.longitude : NaN;
  if (!name || isNaN(lat) || isNaN(lon) || lat < -90 || lat > 90 || lon < -180 || lon > 180) {
    throw new Error('Invalid destination coordinates or name.');
  }
  return {
    name: name.slice(0, 120),
    latitude: lat,
    longitude: lon,
    ...(typeof dest.placeId === 'string' && dest.placeId.trim()
      ? { placeId: dest.placeId.trim().slice(0, 120) }
      : {}),
  };
}

export function sanitizeTripSummary(raw: any): DriveTogetherTripSummary | null {
  if (!raw || typeof raw !== 'object') return null;
  return {
    distanceKm: Math.max(0, Number(raw.distanceKm) || 0),
    durationSeconds: Math.max(0, Math.round(Number(raw.durationSeconds) || 0)),
    driverIndex: Math.min(100, Math.max(0, Number(raw.driverIndex) || 0)),
    smoothnessScore: Math.min(100, Math.max(0, Number(raw.smoothnessScore) || 0)),
    averageSpeedKmh: Math.max(0, Number(raw.averageSpeedKmh) || 0),
    hardBrakingCount: Math.max(0, Math.round(Number(raw.hardBrakingCount) || 0)),
    hardAccelerationCount: Math.max(0, Math.round(Number(raw.hardAccelerationCount) || 0)),
    hardCornerCount: Math.max(0, Math.round(Number(raw.hardCornerCount) || 0)),
  };
}

export function serializeDriveSession(id: string, data: Record<string, any>): DriveTogetherSession {
  const toMillis = (val: any) => {
    if (!val) return null;
    if (typeof val === 'number') return val;
    if (typeof val === 'string') {
      const parsed = Date.parse(val);
      return isNaN(parsed) ? val : parsed;
    }
    return val;
  };

  return {
    id,
    hostUserId: data.hostUserId,
    status: data.status,
    participantIds: Array.isArray(data.participantIds) ? data.participantIds : [],
    destination: data.destination || null,
    allowLateJoin: data.allowLateJoin !== false,
    createdAt: toMillis(data.createdAt),
    startedAt: toMillis(data.startedAt),
    endedAt: toMillis(data.endedAt),
  };
}

export async function acceptedFriendInTransaction(
  tx: FirestoreTransaction,
  firstUid: string,
  secondUid: string
): Promise<boolean> {
  const pairKey = friendshipId(firstUid, secondUid);
  const [friendship, firstBlock, secondBlock] = await Promise.all([
    tx.get(`friendships/${pairKey}`),
    tx.get(`users/${firstUid}/blocks/${secondUid}`),
    tx.get(`users/${secondUid}/blocks/${firstUid}`),
  ]);

  if (!friendship.exists) return false;
  const relation = friendship.data();
  return (
    relation?.status === 'accepted' &&
    Array.isArray(relation.participants) &&
    relation.participants.includes(firstUid) &&
    relation.participants.includes(secondUid) &&
    !firstBlock.exists &&
    !secondBlock.exists
  );
}

export async function hasOtherJoinedDriveSession(
  tx: FirestoreTransaction,
  uid: string,
  excludedSessionId: string | null
): Promise<boolean> {
  const sessions = await tx.queryOpenDriveSessionsFor(uid);
  const candidateSessions = sessions.filter((s) => s.id !== excludedSessionId);
  if (candidateSessions.length === 0) return false;

  const results = await Promise.all(
    candidateSessions.map(async (session) => {
      const membership = await tx.get(`${session.refPath}/participants/${uid}`);
      const sessionData = session.data();
      const pState = membership.data()?.state;
      const isContinuing = membership.exists && DRIVE_TOGETHER_CONTINUING.has(pState);
      if (isContinuing) {
        // Safe development diagnostic (no auth tokens or secrets logged)
        console.log('[DriveTogether Conflict Detected]', {
          conflictingSessionId: session.id,
          sessionStatus: sessionData?.status,
          participantState: pState,
          createdAt: sessionData?.createdAt,
          startedAt: sessionData?.startedAt,
        });
      }
      return isContinuing;
    })
  );
  return results.some(Boolean);
}

export async function handleDriveTogetherAction(
  firestore: FirestoreClient,
  env: Env,
  uid: string,
  input: Record<string, any>
): Promise<DriveTogetherSession> {
  const action = input.action;
  if (!action || typeof action !== 'string') {
    throw new Error('Action must be specified.');
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Action: CREATE
  // ─────────────────────────────────────────────────────────────────────────────
  if (action === 'create') {
    const requested = Array.isArray(input.friendIds) ? input.friendIds : [];
    const friendIds = [...new Set(requested.map(identifier).filter((id) => id !== uid))];
    if (!friendIds.length) {
      throw new Error('Select at least one friend.');
    }
    if (friendIds.length + 1 > DRIVE_TOGETHER_MAX_PARTICIPANTS) {
      throw new Error(`Drive Together supports up to ${DRIVE_TOGETHER_MAX_PARTICIPANTS} people.`);
    }

    const destination = validateDestination(input.destination);
    const sessionId = generateSessionId();
    const sessionDocPath = `driveTogetherSessions/${sessionId}`;
    const nowIso = new Date().toISOString();

    const created = await firestore.runTransaction(async (tx) => {
      if (await hasOtherJoinedDriveSession(tx, uid, null)) {
        throw new Error('You already have an open Drive Together session.');
      }

      for (const friendUid of friendIds) {
        if (!(await acceptedFriendInTransaction(tx, uid, friendUid))) {
          throw new Error('Every invited driver must be an accepted friend.');
        }
      }

      const participantIds = [uid, ...friendIds];
      const session = {
        id: sessionId,
        hostUserId: uid,
        status: 'lobby',
        participantIds,
        destination,
        allowLateJoin: input.allowLateJoin !== false,
        createdAt: nowIso,
        startedAt: null,
        endedAt: null,
      };

      tx.create(sessionDocPath, session);
      tx.create(`${sessionDocPath}/participants/${uid}`, {
        userId: uid,
        state: 'ready',
        invitedAt: nowIso,
        joinedAt: nowIso,
        startedAt: null,
        finishedAt: null,
        leftAt: null,
        arrivedAt: null,
        tripId: null,
      });

      for (const friendUid of friendIds) {
        tx.create(`${sessionDocPath}/participants/${friendUid}`, {
          userId: friendUid,
          state: 'invited',
          invitedAt: nowIso,
          joinedAt: null,
          startedAt: null,
          finishedAt: null,
          leftAt: null,
          arrivedAt: null,
          tripId: null,
        });
      }

      return session;
    });

    // Side effect: send FCM invite notifications
    try {
      const hostDoc = await firestore.getDoc(`users/${uid}`);
      const hostName = hostDoc?.displayName || 'A friend';
      const inviteMsg = destination
        ? `${hostName} invited you to Drive Together to ${destination.name}`
        : `${hostName} invited you to Drive Together`;

      await sendDriveTogetherNotification(
        firestore,
        {
          projectId: env.FIREBASE_PROJECT_ID,
          clientEmail: env.GOOGLE_CLIENT_EMAIL,
          privateKey: env.GOOGLE_PRIVATE_KEY,
        },
        friendIds,
        inviteMsg,
        'Open TripRank to join the drive.',
        sessionId,
        'drive_together_invite'
      );
    } catch (error) {
      console.error('Drive Together invite notification failed', error);
    }

    return serializeDriveSession(sessionId, created);
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Non-create Actions
  // ─────────────────────────────────────────────────────────────────────────────
  const sessionId = identifier(input.sessionId);
  const sessionDocPath = `driveTogetherSessions/${sessionId}`;
  let participantStateBefore: string | null = null;
  const nowIso = new Date().toISOString();

  const response = await firestore.runTransaction(async (tx) => {
    const sessionDoc = await tx.get(sessionDocPath);
    if (!sessionDoc.exists) {
      throw new Error('Drive Together session is unavailable.');
    }
    const session = sessionDoc.data()!;
    if (!Array.isArray(session.participantIds) || !session.participantIds.includes(uid)) {
      throw new Error('You are not part of this session.');
    }

    const participantRefPath = `${sessionDocPath}/participants/${uid}`;
    const participantDoc = await tx.get(participantRefPath);
    if (!participantDoc.exists) {
      throw new Error('Session membership is unavailable.');
    }
    const participant = participantDoc.data()!;
    participantStateBefore = participant.state;

    // ─────────────────────────────────────────────────────────────────────────
    // Action: ACCEPT
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'accept') {
      if (
        participant.state === 'joined' ||
        participant.state === 'ready' ||
        participant.state === 'driving' ||
        participant.state === 'arrived'
      ) {
        return session;
      }
      if (participant.state !== 'invited') {
        throw new Error('This invite is no longer available.');
      }
      if (session.status !== 'lobby' && !(session.status === 'active' && session.allowLateJoin === true)) {
        throw new Error('This session is no longer accepting drivers.');
      }
      if (!(await acceptedFriendInTransaction(tx, uid, session.hostUserId))) {
        throw new Error('This invite is no longer available.');
      }
      if (await hasOtherJoinedDriveSession(tx, uid, sessionId)) {
        throw new Error('Leave your other Drive Together session first.');
      }
      tx.update(participantRefPath, { state: 'joined', joinedAt: nowIso });
      return { ...session };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: DECLINE
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'decline') {
      if (participant.state === 'declined') return session;
      if (session.status === 'completed' || session.status === 'cancelled') {
        return session;
      }
      if (participant.state !== 'invited') {
        throw new Error('This invite is no longer available.');
      }
      tx.update(participantRefPath, { state: 'declined' });
      return { ...session };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: READY
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'ready') {
      if (session.status !== 'lobby') {
        throw new Error('The lobby has already ended.');
      }
      if (uid !== session.hostUserId && !(await acceptedFriendInTransaction(tx, uid, session.hostUserId))) {
        throw new Error('Friendship is no longer active.');
      }
      const next = input.ready === true ? 'ready' : 'joined';
      if (participant.state === next) return session;
      if (!['joined', 'ready'].includes(participant.state)) {
        throw new Error('Join the lobby first.');
      }
      tx.update(participantRefPath, { state: next });
      return { ...session };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: SET DESTINATION
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'setDestination') {
      if (session.hostUserId !== uid) {
        throw new Error('Only the host can set the destination.');
      }
      if (session.status !== 'lobby') {
        throw new Error('Destination can only be changed during the lobby.');
      }
      const nextDest = validateDestination(input.destination);
      tx.update(sessionDocPath, { destination: nextDest });
      return { ...session, destination: nextDest };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: START
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'start') {
      if (session.hostUserId !== uid) {
        throw new Error('Only the host can start.');
      }
      if (session.status === 'active') return session;
      if (session.status !== 'lobby') {
        throw new Error('This session cannot be started.');
      }

      const allParticipants = await tx.queryParticipants(sessionDocPath);

      const validContinuing: string[] = [];
      const nextParticipantIds: string[] = [];
      const invalidParticipants: Array<{ id: string; refPath: string }> = [];

      for (const pDoc of allParticipants) {
        const pData = pDoc.data();
        const pId = pDoc.id;

        // Host is always authorized and continuing
        if (pId === uid) {
          validContinuing.push(pId);
          nextParticipantIds.push(pId);
          continue;
        }

        const isFriend = await acceptedFriendInTransaction(tx, uid, pId);

        if (DRIVE_TOGETHER_CONTINUING.has(pData.state)) {
          if (isFriend) {
            validContinuing.push(pId);
            nextParticipantIds.push(pId);
          } else {
            invalidParticipants.push({
              id: pId,
              refPath: `${sessionDocPath}/participants/${pId}`,
            });
          }
        } else if (pData.state === 'invited') {
          // Pending invitee: preserve authorized membership for late join only if still valid friends
          if (isFriend && session.allowLateJoin !== false) {
            nextParticipantIds.push(pId);
          } else {
            invalidParticipants.push({
              id: pId,
              refPath: `${sessionDocPath}/participants/${pId}`,
            });
          }
        } else {
          // Declined or left participants are excluded from authorized membership
        }
      }

      if (validContinuing.length < 2) {
        throw new Error('At least one friend must join before starting.');
      }

      for (const inv of invalidParticipants) {
        tx.update(inv.refPath, { state: 'left', leftAt: nowIso });
      }

      tx.update(sessionDocPath, {
        status: 'active',
        startedAt: nowIso,
        participantIds: nextParticipantIds,
      });
      return {
        ...session,
        status: 'active',
        startedAt: nowIso,
        participantIds: nextParticipantIds,
      };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: DRIVING
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'driving') {
      if (session.status !== 'active') {
        throw new Error('The session has not started.');
      }
      if (uid !== session.hostUserId && !(await acceptedFriendInTransaction(tx, uid, session.hostUserId))) {
        throw new Error('Friendship is no longer active.');
      }
      const tripId = identifier(input.tripId);
      if (participant.state === 'driving' && participant.tripId === tripId) {
        return session;
      }
      if (!['joined', 'ready'].includes(participant.state)) {
        throw new Error('You cannot start from this state.');
      }
      tx.update(participantRefPath, { state: 'driving', startedAt: nowIso, tripId });
      return { ...session };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: ARRIVED
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'arrived') {
      if (session.status !== 'active') {
        throw new Error('The session is not active.');
      }
      if (!session.destination) {
        throw new Error('This session has no destination.');
      }
      if (participant.state === 'arrived') return session; // Idempotent
      if (participant.state !== 'driving') {
        throw new Error('Only driving participants can arrive.');
      }
      tx.update(participantRefPath, { state: 'arrived', arrivedAt: nowIso });
      return { ...session };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: FINISH or LEAVE
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'finish' || action === 'leave') {
      if (participant.state === 'finished' && action === 'finish') {
        const summary = sanitizeTripSummary(input.summary);
        if (summary) tx.update(participantRefPath, { summary });
        return session;
      }

      if (['finished', 'left'].includes(participant.state)) return session;
      if (!DRIVE_TOGETHER_OPEN.has(session.status)) return session;

      const participantSnapshot =
        session.status === 'active' ? await tx.queryParticipants(sessionDocPath) : [];

      if (action === 'finish') {
        const tripId = identifier(input.tripId);
        if (!['driving', 'arrived'].includes(participant.state) || participant.tripId !== tripId) {
          throw new Error('Trip does not match this participant.');
        }
        const summary = sanitizeTripSummary(input.summary);
        const updates: Record<string, any> = { state: 'finished', finishedAt: nowIso };
        if (summary) updates.summary = summary;
        tx.update(participantRefPath, updates);
      } else {
        tx.update(participantRefPath, { state: 'left', leftAt: nowIso });
      }

      let updatedStatus = session.status;
      if (session.status === 'lobby' && session.hostUserId === uid) {
        tx.update(sessionDocPath, { status: 'cancelled', endedAt: nowIso });
        updatedStatus = 'cancelled';
      } else if (session.status === 'active') {
        const anyoneContinuing = participantSnapshot.some((document) => {
          if (document.id === uid) return false;
          return DRIVE_TOGETHER_CONTINUING.has(document.data().state);
        });
        if (!anyoneContinuing) {
          tx.update(sessionDocPath, { status: 'completed', endedAt: nowIso });
          updatedStatus = 'completed';
        }
      }

      return { ...session, status: updatedStatus };
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: SUBMIT SUMMARY
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'submitSummary') {
      const tripId = identifier(input.tripId);
      if (participant.tripId !== tripId) {
        throw new Error('Trip does not match this participant.');
      }
      if (!['driving', 'arrived', 'finished'].includes(participant.state)) {
        throw new Error('Participant is not eligible for summary submission.');
      }
      const summary = sanitizeTripSummary(input.summary);
      if (summary) {
        tx.update(participantRefPath, { summary });
      }
      return session;
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Action: CANCEL
    // ─────────────────────────────────────────────────────────────────────────
    if (action === 'cancel') {
      if (session.hostUserId !== uid) {
        throw new Error('Only the host can cancel.');
      }
      if (session.status === 'cancelled') return session;
      if (session.status !== 'lobby') {
        throw new Error('Only a lobby can be cancelled.');
      }
      tx.update(sessionDocPath, { status: 'cancelled', endedAt: nowIso });
      return { ...session, status: 'cancelled' };
    }

    throw new Error('Unknown Drive Together action.');
  });

  // Post-transaction notifications
  if (action === 'start') {
    try {
      const allParticipants = await firestore.runTransaction(async (tx) =>
        tx.queryParticipants(sessionDocPath)
      );
      const sessionDoc = await firestore.getDoc(sessionDocPath);
      const authorizedIds = new Set(sessionDoc?.participantIds || []);
      const recipients = allParticipants
        .filter(
          (doc) =>
            doc.id !== uid &&
            ['joined', 'ready'].includes(doc.data().state) &&
            authorizedIds.has(doc.id)
        )
        .map((doc) => doc.id);

      await sendDriveTogetherNotification(
        firestore,
        {
          projectId: env.FIREBASE_PROJECT_ID,
          clientEmail: env.GOOGLE_CLIENT_EMAIL,
          privateKey: env.GOOGLE_PRIVATE_KEY,
        },
        recipients,
        'Your Drive Together session started',
        'Open TripRank when you are ready to record.',
        sessionId,
        'drive_together_started'
      );
    } catch (error) {
      console.error('Drive Together start notification failed', error);
    }
  } else if (action === 'arrived' && participantStateBefore !== 'arrived') {
    try {
      const userDoc = await firestore.getDoc(`users/${uid}`);
      const driverName = userDoc?.displayName || 'A driver';
      const sessionDoc = await firestore.getDoc(sessionDocPath);
      const destName = sessionDoc?.destination?.name || 'the destination';
      const allParticipants = await firestore.runTransaction(async (tx) =>
        tx.queryParticipants(sessionDocPath)
      );
      const recipients = allParticipants
        .filter((doc) => doc.id !== uid && DRIVE_TOGETHER_CONTINUING.has(doc.data().state))
        .map((doc) => doc.id);

      await sendDriveTogetherNotification(
        firestore,
        {
          projectId: env.FIREBASE_PROJECT_ID,
          clientEmail: env.GOOGLE_CLIENT_EMAIL,
          privateKey: env.GOOGLE_PRIVATE_KEY,
        },
        recipients,
        `${driverName} arrived`,
        `Arrived at ${destName}.`,
        sessionId,
        'drive_together_arrived'
      );
    } catch (error) {
      console.error('Drive Together arrival notification failed', error);
    }
  }

  const latest = (await firestore.getDoc(sessionDocPath)) || response;
  return serializeDriveSession(sessionId, latest);
}

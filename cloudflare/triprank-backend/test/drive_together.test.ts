import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  handleDriveTogetherAction,
  validateDestination,
  sanitizeTripSummary,
} from '../src/drive_together/drive_together_service';
import { FirestoreClient, FirestoreTransaction } from '../src/firebase/firestore';
import { Env } from '../src/types';

// Mock in-memory Firestore client that simulates transaction semantics faithfully
class MockFirestoreClient extends FirestoreClient {
  public docs = new Map<string, Record<string, any>>();

  constructor() {
    super({ projectId: 'triprank-46696' });
  }

  setDocDirect(path: string, data: Record<string, any>) {
    this.docs.set(path.replace(/^\/+/, ''), { ...data });
  }

  override async getDoc(docPath: string): Promise<Record<string, any> | null> {
    const clean = docPath.replace(/^\/+/, '');
    const found = this.docs.get(clean);
    return found ? { ...found } : null;
  }

  override async runTransaction<T>(fn: (tx: FirestoreTransaction) => Promise<T>): Promise<T> {
    const staged = new Map<string, Record<string, any> | null>();

    const tx: FirestoreTransaction = {
      get: async (docPath: string) => {
        const clean = docPath.replace(/^\/+/, '');
        if (staged.has(clean)) {
          const s = staged.get(clean);
          return { exists: s !== null, data: () => (s ? { ...s } : undefined) };
        }
        const current = this.docs.get(clean);
        return {
          exists: current !== undefined,
          data: () => (current ? { ...current } : undefined),
        };
      },

      queryParticipants: async (sessionPath: string) => {
        const cleanSession = sessionPath.replace(/^\/+/, '');
        const prefix = `${cleanSession}/participants/`;
        const res: Array<{ id: string; data: () => Record<string, any> }> = [];

        // Check committed docs
        for (const [k, v] of this.docs.entries()) {
          if (k.startsWith(prefix)) {
            const id = k.slice(prefix.length);
            if (!staged.has(k) || staged.get(k) !== null) {
              const data = staged.has(k) ? staged.get(k)! : v;
              res.push({ id, data: () => ({ ...data }) });
            }
          }
        }
        // Check staged new docs
        for (const [k, v] of staged.entries()) {
          if (k.startsWith(prefix) && v !== null && !this.docs.has(k)) {
            const id = k.slice(prefix.length);
            res.push({ id, data: () => ({ ...v }) });
          }
        }
        return res;
      },

      queryOpenDriveSessionsFor: async (uid: string) => {
        const res: Array<{ id: string; refPath: string; data: () => Record<string, any> }> = [];
        for (const [k, v] of this.docs.entries()) {
          if (k.startsWith('driveTogetherSessions/') && !k.includes('/participants/')) {
            const data = staged.has(k) ? (staged.get(k) || v) : v;
            if (
              (data.status === 'lobby' || data.status === 'active') &&
              Array.isArray(data.participantIds) &&
              data.participantIds.includes(uid)
            ) {
              const id = k.split('/')[1];
              res.push({
                id,
                refPath: k,
                data: () => ({ ...data }),
              });
            }
          }
        }
        return res;
      },

      create: (docPath: string, data: Record<string, any>) => {
        const clean = docPath.replace(/^\/+/, '');
        staged.set(clean, { ...data });
      },

      update: (docPath: string, data: Record<string, any>) => {
        const clean = docPath.replace(/^\/+/, '');
        const existing = staged.get(clean) || this.docs.get(clean) || {};
        staged.set(clean, { ...existing, ...data });
      },

      set: (docPath: string, data: Record<string, any>) => {
        const clean = docPath.replace(/^\/+/, '');
        staged.set(clean, { ...data });
      },

      delete: (docPath: string) => {
        const clean = docPath.replace(/^\/+/, '');
        staged.set(clean, null);
      },
    };

    const result = await fn(tx);

    // Commit staged writes
    for (const [k, v] of staged.entries()) {
      if (v === null) {
        this.docs.delete(k);
      } else {
        this.docs.set(k, v);
      }
    }

    return result;
  }
}

const testEnv: Env = {
  FIREBASE_PROJECT_ID: 'triprank-46696',
};

function seedFriendship(mock: MockFirestoreClient, uidA: string, uidB: string) {
  const pairKey = [uidA, uidB].sort().join('_');
  mock.setDocDirect(`friendships/${pairKey}`, {
    status: 'accepted',
    participants: [uidA, uidB],
  });
}

function seedBlock(mock: MockFirestoreClient, blockerUid: string, blockedUid: string) {
  mock.setDocDirect(`users/${blockerUid}/blocks/${blockedUid}`, {
    uid: blockedUid,
  });
}

test('Drive Together: validation helpers', () => {
  assert.equal(validateDestination(null), null);
  assert.equal(validateDestination(undefined), null);
  assert.throws(
    () => validateDestination({ name: 'Test', latitude: 95, longitude: 74 }),
    /Invalid destination coordinates/
  );
  assert.throws(
    () => validateDestination({ name: 'Test', latitude: 31, longitude: 185 }),
    /Invalid destination coordinates/
  );
  assert.throws(
    () => validateDestination({ name: '', latitude: 31, longitude: 74 }),
    /Invalid destination coordinates or name/
  );

  const dest = validateDestination({
    name: 'Mall of Lahore',
    latitude: 31.52,
    longitude: 74.35,
    placeId: 'mol_1',
  });
  assert.equal(dest?.name, 'Mall of Lahore');
  assert.equal(dest?.latitude, 31.52);

  const summary = sanitizeTripSummary({
    distanceKm: '15.5',
    durationSeconds: '1200',
    driverIndex: '95',
    smoothnessScore: '88',
    averageSpeedKmh: '45.2',
    hardBrakingCount: '1',
    hardAccelerationCount: '2',
    hardCornerCount: '0',
  });
  assert.equal(summary?.distanceKm, 15.5);
  assert.equal(summary?.durationSeconds, 1200);
  assert.equal(summary?.driverIndex, 95);
});

test('Drive Together CREATE: creates lobby with friend and destination', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
    destination: { name: 'Packages Mall', latitude: 31.47, longitude: 74.35 },
  });

  assert.equal(session.status, 'lobby');
  assert.equal(session.hostUserId, 'host-1');
  assert.deepEqual(session.participantIds, ['host-1', 'friend-2']);
  assert.equal(session.destination?.name, 'Packages Mall');

  // Verify participant docs
  const hostP = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/host-1`);
  assert.equal(hostP?.state, 'ready');

  const friendP = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-2`);
  assert.equal(friendP?.state, 'invited');
});

test('Drive Together CREATE: Just Drive (null destination) succeeds', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
    destination: null,
  });

  assert.equal(session.status, 'lobby');
  assert.equal(session.destination, null);
});

test('Drive Together CREATE: non-friend is rejected', async () => {
  const mock = new MockFirestoreClient();
  // No friendship seeded

  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'host-1', {
        action: 'create',
        friendIds: ['stranger-2'],
      }),
    /Every invited driver must be an accepted friend/
  );
});

test('Drive Together CREATE: blocked friend is rejected', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-blocked');
  seedBlock(mock, 'friend-blocked', 'host-1');

  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'host-1', {
        action: 'create',
        friendIds: ['friend-blocked'],
      }),
    /Every invited driver must be an accepted friend/
  );
});

test('Drive Together CREATE: max 10 participants enforced', async () => {
  const mock = new MockFirestoreClient();
  const friends = Array.from({ length: 11 }, (_, i) => `f-${i}`);
  for (const f of friends) seedFriendship(mock, 'host-1', f);

  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'host-1', {
        action: 'create',
        friendIds: friends,
      }),
    /supports up to 10 people/
  );
});

test('Drive Together CREATE: duplicate create rejected if already in session', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  // Session 1
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
  });

  // Attempt duplicate session while session 1 is open
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'host-1', {
        action: 'create',
        friendIds: ['friend-2'],
      }),
    /already have an open Drive Together session/
  );
});

test('Drive Together ACCEPT & DECLINE: lifecycle and idempotency', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-1', 'friend-3');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2', 'friend-3'],
  });

  // Accept
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  // Repeated accept is idempotent
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  const p2 = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-2`);
  assert.equal(p2?.state, 'joined');

  // Decline
  await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'decline',
    sessionId: session.id,
  });
  // Repeated decline is idempotent
  await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'decline',
    sessionId: session.id,
  });
  const p3 = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-3`);
  assert.equal(p3?.state, 'declined');
});

test('Drive Together REAL-DEVICE: Decline during ACTIVE and COMPLETED session succeeds', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-1', 'friend-3');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2', 'friend-3'],
  });

  // friend-2 accepts
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });

  // Host starts the session -> status becomes active
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  // Invited participant declines during ACTIVE session
  const declinedActive = await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'decline',
    sessionId: session.id,
  });
  assert.equal(declinedActive.id, session.id);
  const p3 = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-3`);
  assert.equal(p3?.state, 'declined');

  // Complete session
  mock.docs.set(`driveTogetherSessions/${session.id}`, {
    ...declinedActive,
    status: 'completed',
  });

  // Decline on completed session is idempotent
  const declinedCompleted = await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'decline',
    sessionId: session.id,
  });
  assert.equal(declinedCompleted.id, session.id);
});

test('Drive Together REAL-DEVICE: hasOtherJoinedDriveSession rejects continuing states and accepts non-continuing states', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-2', 'friend-2');

  // Session 1: host-1 and friend-2
  const s1 = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
  });

  // friend-2 joins session 1
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: s1.id,
  });

  // Session 2: host-2 creates session and invites friend-2
  const s2 = await handleDriveTogetherAction(mock, testEnv, 'host-2', {
    action: 'create',
    friendIds: ['friend-2'],
  });

  // friend-2 tries to accept session 2 while joined in session 1 -> REJECTED
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'friend-2', {
        action: 'accept',
        sessionId: s2.id,
      }),
    /Leave your other Drive Together session first/
  );

  // friend-2 leaves session 1
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'leave',
    sessionId: s1.id,
  });

  // Now friend-2 can accept session 2
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: s2.id,
  });
  const p2 = await mock.getDoc(`driveTogetherSessions/${s2.id}/participants/friend-2`);
  assert.equal(p2?.state, 'joined');
});

test('Drive Together READY & SET DESTINATION & START', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });

  // Friend sets ready
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });
  const p2 = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-2`);
  assert.equal(p2?.state, 'ready');

  // Non-host cannot set destination
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'friend-2', {
        action: 'setDestination',
        sessionId: session.id,
        destination: { name: 'Mall', latitude: 31.5, longitude: 74.3 },
      }),
    /Only the host can set the destination/
  );

  // Host updates destination during lobby
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'setDestination',
    sessionId: session.id,
    destination: { name: 'Gaddafi Stadium', latitude: 31.51, longitude: 74.33 },
  });

  // Non-host cannot start
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'friend-2', {
        action: 'start',
        sessionId: session.id,
      }),
    /Only the host can start/
  );

  // Host starts
  const started = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });
  assert.equal(started.status, 'active');

  // Cannot update destination once active
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'host-1', {
        action: 'setDestination',
        sessionId: session.id,
        destination: { name: 'Other Mall', latitude: 31.5, longitude: 74.3 },
      }),
    /during the lobby/
  );
});

test('Drive Together DRIVING, ARRIVED, FINISH, and COMPLETION', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
    destination: { name: 'Packages Mall', latitude: 31.47, longitude: 74.35 },
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  // Host and friend begin driving
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'driving',
    sessionId: session.id,
    tripId: 'trip-host-1',
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'driving',
    sessionId: session.id,
    tripId: 'trip-f2',
  });

  // Friend arrives
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'arrived',
    sessionId: session.id,
  });
  const p2Arrived = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-2`);
  assert.equal(p2Arrived?.state, 'arrived');

  // Friend finishes personal trip with summary
  const summary2 = {
    distanceKm: 8.5,
    durationSeconds: 900,
    driverIndex: 92,
    smoothnessScore: 94,
    averageSpeedKmh: 34.0,
    hardBrakingCount: 0,
    hardAccelerationCount: 1,
    hardCornerCount: 0,
  };
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'finish',
    sessionId: session.id,
    tripId: 'trip-f2',
    summary: summary2,
  });

  // Session remains ACTIVE because host is still driving
  let currentSession = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.equal(currentSession?.status, 'active');

  // Host arrives and finishes
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'arrived',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'finish',
    sessionId: session.id,
    tripId: 'trip-host-1',
  });

  // Since all participants finished, session completes
  currentSession = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.equal(currentSession?.status, 'completed');
});

test('Drive Together CANCEL & LEAVE', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
  });

  // Host cancels lobby
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'cancel',
    sessionId: session.id,
  });
  const doc = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.equal(doc?.status, 'cancelled');

  // Cancelled lobby no longer accepts drivers
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'friend-2', {
        action: 'accept',
        sessionId: session.id,
      }),
    /no longer accepting drivers/
  );
});

test('Drive Together DT-001: driving participant discards/leaves -> state becomes left, other driver stays active, idempotent', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-1', 'friend-3');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
    destination: { name: 'Pier 39', latitude: 37.8087, longitude: -122.4098 },
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  // Both mark driving
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'driving',
    sessionId: session.id,
    tripId: 'trip-host-1',
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'driving',
    sessionId: session.id,
    tripId: 'trip-friend-2',
  });

  // Friend discards or has <10m trip -> calls leave
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'leave',
    sessionId: session.id,
  });

  // 1. Participant is now 'left'
  const p2Doc = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-2`);
  assert.equal(p2Doc?.state, 'left');

  // 2. Host is STILL 'driving' and session is STILL 'active'
  const hostDoc = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/host-1`);
  assert.equal(hostDoc?.state, 'driving');
  const sessDoc = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.equal(sessDoc?.status, 'active');

  // 3. Repeated leave is idempotent
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'leave',
    sessionId: session.id,
  });
  const p2DocRepeat = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-2`);
  assert.equal(p2DocRepeat?.state, 'left');

  // 4. Friend is free to create a new session (not blocked by open session)
  const newSession = await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'create',
    friendIds: ['host-1'],
  });
  assert.ok(newSession.id);

  // 5. Host finishes their drive -> session completes
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'arrived',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'finish',
    sessionId: session.id,
    tripId: 'trip-host-1',
  });
  const completedSess = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.equal(completedSess?.status, 'completed');

  // 6. Leaving completed session is idempotent
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'leave',
    sessionId: session.id,
  });
});

test('Drive Together DT-006: Normal two-person start preserves both in participantIds', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });

  const started = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  assert.equal(started.status, 'active');
  assert.deepEqual(started.participantIds.sort(), ['friend-2', 'host-1']);

  const doc = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.deepEqual(doc?.participantIds?.sort(), ['friend-2', 'host-1']);
});

test('Drive Together DT-006: Three-person session with unfriended participant evicts and removes from participantIds', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-1', 'friend-3');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2', 'friend-3'],
  });

  // Both friends join and ready
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });

  // Host unfriends friend-3 before starting
  const pairKey = ['host-1', 'friend-3'].sort().join('_');
  mock.setDocDirect(`friendships/${pairKey}`, { status: 'deleted' });

  // Host starts session
  const started = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  // 1. Session is active with ONLY host and friend-2 in participantIds
  assert.equal(started.status, 'active');
  assert.deepEqual(started.participantIds.sort(), ['friend-2', 'host-1']);

  const doc = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.deepEqual(doc?.participantIds?.sort(), ['friend-2', 'host-1']);
  assert.ok(!doc?.participantIds?.includes('friend-3'), 'friend-3 must NOT be in participantIds');

  // 2. Friend-3 participant document is marked 'left'
  const f3Doc = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-3`);
  assert.equal(f3Doc?.state, 'left');

  // 3. Friend-2 participant document remains 'ready'
  const f2Doc = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-2`);
  assert.equal(f2Doc?.state, 'ready');

  // 4. Firestore security rule check simulation:
  // driveTogetherMember(sessionId) evaluates: request.auth.uid in session.data.participantIds
  const isHostMember = doc?.participantIds?.includes('host-1');
  const isFriend2Member = doc?.participantIds?.includes('friend-2');
  const isFriend3Member = doc?.participantIds?.includes('friend-3');
  assert.equal(isHostMember, true, 'Host is authorized');
  assert.equal(isFriend2Member, true, 'Friend 2 is authorized');
  assert.equal(isFriend3Member, false, 'Evicted Friend 3 is NOT authorized');
});

test('Drive Together DT-006: Blocked participant is evicted and removed from participantIds', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-1', 'friend-3');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2', 'friend-3'],
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-3', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });

  // Host blocks friend-3
  seedBlock(mock, 'host-1', 'friend-3');

  // Host starts
  const started = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  assert.equal(started.status, 'active');
  assert.deepEqual(started.participantIds.sort(), ['friend-2', 'host-1']);
  assert.ok(!started.participantIds.includes('friend-3'));

  const f3Doc = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-3`);
  assert.equal(f3Doc?.state, 'left');
});

test('Drive Together DT-006: Valid pending invite with allowLateJoin=true remains in participantIds and can accept during ACTIVE', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-1', 'friend-late');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2', 'friend-late'],
    allowLateJoin: true,
  });

  // friend-2 joins and readies; friend-late does NOT join during lobby
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });

  // Host starts session
  const started = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  assert.equal(started.status, 'active');
  // friend-late is preserved in participantIds!
  assert.deepEqual(started.participantIds.sort(), ['friend-2', 'friend-late', 'host-1']);

  const lateDocBefore = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-late`);
  assert.equal(lateDocBefore?.state, 'invited');

  // friend-late accepts during active drive -> succeeds!
  await handleDriveTogetherAction(mock, testEnv, 'friend-late', {
    action: 'accept',
    sessionId: session.id,
  });

  const lateDocAfter = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-late`);
  assert.equal(lateDocAfter?.state, 'joined');
});

test('Drive Together DT-006: Invalid pending invite (unfriended before start) is evicted and cannot accept during ACTIVE', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');
  seedFriendship(mock, 'host-1', 'friend-late');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2', 'friend-late'],
    allowLateJoin: true,
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });
  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'ready',
    sessionId: session.id,
    ready: true,
  });

  // Host unfriends friend-late before start
  const pairKey = ['host-1', 'friend-late'].sort().join('_');
  mock.setDocDirect(`friendships/${pairKey}`, { status: 'deleted' });

  // Host starts
  const started = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'start',
    sessionId: session.id,
  });

  // friend-late is removed from participantIds and marked left
  assert.deepEqual(started.participantIds.sort(), ['friend-2', 'host-1']);
  assert.ok(!started.participantIds.includes('friend-late'));

  const lateDoc = await mock.getDoc(`driveTogetherSessions/${session.id}/participants/friend-late`);
  assert.equal(lateDoc?.state, 'left');

  // friend-late attempts to accept -> rejected!
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'friend-late', {
        action: 'accept',
        sessionId: session.id,
      }),
    /You are not part of this session|This invite is no longer available/
  );
});

test('Drive Together DT-006: Host is never accidentally removed even if alone with invalid participants', async () => {
  const mock = new MockFirestoreClient();
  seedFriendship(mock, 'host-1', 'friend-2');

  const session = await handleDriveTogetherAction(mock, testEnv, 'host-1', {
    action: 'create',
    friendIds: ['friend-2'],
  });

  await handleDriveTogetherAction(mock, testEnv, 'friend-2', {
    action: 'accept',
    sessionId: session.id,
  });

  // Unfriend before start -> only host would remain
  const pairKey = ['host-1', 'friend-2'].sort().join('_');
  mock.setDocDirect(`friendships/${pairKey}`, { status: 'deleted' });

  // Host starts -> fails with threshold error because valid friends < 1
  await assert.rejects(
    () =>
      handleDriveTogetherAction(mock, testEnv, 'host-1', {
        action: 'start',
        sessionId: session.id,
      }),
    /At least one friend must join before starting/
  );

  // Session remains in lobby, host is still in participantIds
  const lobbyDoc = await mock.getDoc(`driveTogetherSessions/${session.id}`);
  assert.equal(lobbyDoc?.status, 'lobby');
  assert.ok(lobbyDoc?.participantIds?.includes('host-1'));
});

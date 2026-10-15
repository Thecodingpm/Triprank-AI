'use strict';
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, Timestamp, FieldValue} = require('firebase-admin/firestore');
const {getMessaging} = require('firebase-admin/messaging');
const {onCall, HttpsError} = require('firebase-functions/v2/https');
const {getStorage} = require('firebase-admin/storage');
const {onDocumentWritten, onDocumentCreated} = require('firebase-functions/v2/firestore');
const {defineString} = require('firebase-functions/params');
const {randomBytes, createHash} = require('node:crypto');
const {number, validTrip, winner, driver, liveUpdate, summarizeRoute, storeAccess} = require('./domain');
initializeApp();
const db = getFirestore();
const revenueCatPublicKey = defineString('REVENUECAT_PUBLIC_API_KEY', {default: 'goog_wuyvwymEOhOTFONyunBgBVKZacq'});
const options = {region: 'us-central1', maxInstances: 10};
const callable = (handler) => onCall(options, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  try { return await handler(request.auth.uid, request.data || {}, request.auth.token); }
  catch (e) {
    if (e instanceof HttpsError) throw e;
    throw new HttpsError('failed-precondition', e.message || 'Request failed.');
  }
});
function linked(token) {
  if (token.firebase?.sign_in_provider === 'anonymous') {
    throw new HttpsError('failed-precondition', 'Link your account before redeeming rewards.');
  }
}
function identifier(value) {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(value)) throw new Error('Invalid identifier');
  return value;
}
function code(value) {
  if (typeof value !== 'string') throw new Error('Invalid code');
  const normalized = value.trim().toUpperCase();
  if (!/^[A-Z0-9-]{5,64}$/.test(normalized)) throw new Error('Invalid code');
  return normalized;
}
const hash = (value) => createHash('sha256').update(value).digest('hex');
const roomCode = () => randomBytes(5).toString('hex').slice(0, 6).toUpperCase();

// Read-only RevenueCat lookup: the caller cannot supply an access flag or another UID.
exports.syncStoreAccess = callable(async (uid) => {
  const response=await fetch(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(uid)}`, {
    headers:{Authorization:`Bearer ${revenueCatPublicKey.value()}`}, signal:AbortSignal.timeout(10000),
  });
  if (!response.ok) throw new HttpsError('unavailable','Could not verify Google Play access.');
  const body=await response.json();
  const access=storeAccess(body.subscriber,Date.now());
  const checkedAt=number(body.request_date_ms,0,Date.now()+300000);
  await db.runTransaction(async (tx) => {
    const mirror=db.doc(`store_access/${uid}`);
    const [current,grant] = await Promise.all([tx.get(mirror),tx.get(db.doc(`premium_grants/${uid}`))]);
    if ((current.data()?.checkedAt || 0)>checkedAt) return;
    tx.set(mirror,{...access,checkedAt});
    const promoExpiry=grant.data()?.expiresAt?.toMillis() || 0;
    const expiry=Math.max(promoExpiry,access.expiresAt || 0);
    tx.set(db.doc(`leaderboard/${uid}`),{
      isPro:access.active || promoExpiry>Date.now(),proLifetime:access.lifetime,
      proExpiresAt:expiry,updatedAt:FieldValue.serverTimestamp(),
    },{merge:true});
  });
  return {active:access.active};
});

exports.redeemPromo = callable(async (uid, input, token) => {
  linked(token);
  const normalized = code(input.code);
  const redemption = db.doc(`promo_redemptions/${uid}_${hash(normalized)}`);
  const grant = db.doc(`premium_grants/${uid}`);
  return db.runTransaction(async (tx) => {
    const used = await tx.get(redemption);
    if (used.exists) throw new Error('This code was already redeemed.');
    let promo = await tx.get(db.doc(`promo_codes/${normalized}`));
    if (!promo.exists && normalized.includes('-')) promo = await tx.get(db.doc(`promo_codes/${normalized.replaceAll('-', '')}`));
    const p = promo.data();
    const now = Date.now();
    if (!p || p.active !== true || (p.expiresAt && p.expiresAt.toMillis() <= now)) throw new Error('Code is invalid or expired.');
    const days = number(p.durationDays, 1, 365);
    const existing = await tx.get(grant);
    const expiry = Math.max(existing.data()?.expiresAt?.toMillis() || 0, now + days * 86400000);
    tx.set(grant, {expiresAt: Timestamp.fromMillis(expiry), source: 'promo', updatedAt: FieldValue.serverTimestamp()});
    tx.create(redemption, {uid, codeHash: hash(normalized), createdAt: FieldValue.serverTimestamp()});
    if (p.singleUse === true) tx.update(promo.ref, {active: false, usedBy: uid});
    return {days};
  });
});
async function battleParticipant(tx, uid) {
  const [profile, trips] = await Promise.all([
    tx.get(db.doc(`users/${uid}`)),
    tx.get(db.collection(`verified_trips/${uid}/trips`).orderBy('startTime', 'desc').limit(20)),
  ]);
  const trip = trips.docs.map((doc) => doc.data()).find(validTrip);
  if (!trip) throw new Error('Record and sync a completed trip first.');
  const p = profile.data() || {};
  return {userId: uid, displayName: p.displayName || 'Driver', avatarId: p.avatarId || null,
    driverScore: trip.score, smoothness: trip.smoothness,
    topSpeedKmh: trip.topSpeedKmh, distanceKm: trip.distanceMeters / 1000,
    harshBrakingCount: trip.harshBrakingCount,
    harshAccelCount: trip.harshAccelCount,
    grade: trip.score >= 90 ? 'A' : trip.score >= 75 ? 'B' : 'C', carModel: null,
    tripDate: new Date(trip.startTime).toISOString()};
}
exports.driverBattle = callable(async (uid, input) => {
  if (input.action === 'create') {
    const grant = await db.doc(`premium_grants/${uid}`).get();
    if ((grant.data()?.expiresAt?.toMillis() || 0) <= Date.now()) {
      const access = await exports.syncStoreAccess.run({auth: {uid, token: {}}, data: {}});
      if (!access.active) throw new HttpsError('permission-denied', 'Pro is required to create a driver battle.');
    }
    const ref = db.collection('driver_battles').doc();
    return db.runTransaction(async (tx) => {
      const creator = await battleParticipant(tx, uid);
      const battle = {id: ref.id, code: roomCode(), creator, opponent: null, status: 'waiting', winnerId: null,
        createdAt: new Date().toISOString(), completedAt: null, participants: [uid]};
      tx.create(ref, battle); return battle;
    });
  }
  if (input.action !== 'join') throw new Error('Unknown battle action');
  const normalized = code(input.code);
  return db.runTransaction(async (tx) => {
    const matches = await tx.get(db.collection('driver_battles').where('code', '==', normalized).where('status', '==', 'waiting').limit(1));
    if (matches.empty) throw new Error('Battle is unavailable.');
    const doc = matches.docs[0]; const battle = doc.data();
    if (battle.creator.userId === uid || battle.opponent) throw new Error('Cannot join this battle.');
    const opponent = await battleParticipant(tx, uid);
    const updated = {...battle, opponent, winnerId: winner(battle.creator, opponent), status: 'completed',
      completedAt: new Date().toISOString(), participants: [battle.creator.userId, uid]};
    tx.update(doc.ref, updated); return updated;
  });
});

exports.liveBattle = callable(async (uid, input) => {
  const action = input.action;
  if (action === 'create') {
    const target = number(input.targetDistanceMeters, 0, 100000);
    const p = (await db.doc(`users/${uid}`).get()).data() || {};
    const ref = db.collection('live_battles').doc();
    const session = {id: ref.id, code: roomCode(), targetDistanceMeters: target, status: 'waiting', host: driver(uid, p),
      opponent: null, countdownStartTime: null, winnerId: null, createdAt: new Date().toISOString(), completedAt: null,
      isPrivate: input.isPrivate === true, participants: [uid]};
    await ref.create(session); return session;
  }
  if (action === 'join') {
    const normalized = code(input.code);
    return db.runTransaction(async (tx) => {
      const matches = await tx.get(db.collection('live_battles').where('code', '==', normalized).where('status', '==', 'waiting').limit(1));
      if (matches.empty) throw new Error('Room is unavailable.');
      const doc = matches.docs[0]; const session = doc.data();
      if (session.host.userId === uid || session.opponent) throw new Error('Cannot join this room.');
      const profile = await tx.get(db.doc(`users/${uid}`));
      const updated = {...session, opponent: driver(uid, profile.data() || {}), status: 'bothReady', participants: [session.host.userId, uid]};
      tx.update(doc.ref, updated); return updated;
    });
  }
  const ref = db.doc(`live_battles/${identifier(input.battleId)}`);
  return db.runTransaction(async (tx) => {
    const doc = await tx.get(ref);
    if (!doc.exists) throw new Error('Room does not exist.');
    const session = doc.data(); const now = Date.now();
    let updates;
    if (action === 'bot') {
      if (session.host.userId !== uid || session.status !== 'waiting' || session.opponent) throw new Error('Cannot add a bot to this room.');
      const bot = {...driver(`ai_bot_${ref.id}`, {displayName: 'TripRank Ghost'}), isReady: true};
      updates = {host: {...session.host, isReady: true}, opponent: bot, status: 'countdown', countdownStartTime: new Date(now + 4000).toISOString(), participants: [uid, bot.userId]};
    } else { updates = liveUpdate(session, uid, action, input, now); }
    tx.update(ref, updates); return {...session, ...updates};
  });
});

function publicFriendProfile(uid, profile) {
  return {uid, displayName: profile.displayName || 'Driver',
    displayNameLower: (profile.displayNameLower || profile.displayName || 'driver').toLowerCase(),
    avatarId: profile.avatarId || 'img1'};
}
function friendshipId(a, b) { return [identifier(a), identifier(b)].sort().join('_'); }

// All social graph mutations are server-controlled so clients cannot forge a
// friendship, accept somebody else's request, or read private profile fields.
exports.friends = callable(async (uid, input) => {
  const action = input.action;
  if (action === 'search') {
    const query = String(input.query || '').trim().toLowerCase();
    if (query.length < 3 || query.length > 20 || !/^[a-z0-9_. -]+$/.test(query)) {
      throw new Error('Enter at least 3 valid username characters.');
    }
    const [matches, ownFriends, ownBlocks] = await Promise.all([
      db.collection('users').orderBy('displayNameLower').startAt(query).endAt(`${query}\uf8ff`).limit(12).get(),
      db.collection(`users/${uid}/friends`).get(),
      db.collection(`users/${uid}/blocks`).get(),
    ]);
    const excluded = new Set([uid, ...ownFriends.docs.map((d) => d.id), ...ownBlocks.docs.map((d) => d.id)]);
    const candidates = matches.docs.filter((doc) => !excluded.has(doc.id));
    if (!candidates.length) return {users: []};
    const [reverseBlocks, pendingRequests] = await Promise.all([
      db.getAll(...candidates.map((doc) => db.doc(`users/${doc.id}/blocks/${uid}`))),
      db.getAll(...candidates.map((doc) => db.doc(`friend_requests/${friendshipId(uid, doc.id)}`))),
    ]);
    const blockedBy = new Set(reverseBlocks.filter((doc) => doc.exists).map((doc) => doc.ref.parent.parent.id));
    const requested = new Set(pendingRequests.filter((doc) => doc.exists).map((doc) => doc.id));
    return {users: candidates.filter((doc) => !blockedBy.has(doc.id) && !requested.has(friendshipId(uid, doc.id)))
      .map((doc) => publicFriendProfile(doc.id, doc.data()))};
  }

  if (action === 'respond') {
    const requestId = identifier(input.requestId);
    const requestRef = db.doc(`friend_requests/${requestId}`);
    return db.runTransaction(async (tx) => {
      const request = await tx.get(requestRef);
      const data = request.data();
      if (!data || data.status !== 'pending' || data.toUid !== uid) throw new Error('This request is no longer available.');
      if (input.accept !== true) { tx.delete(requestRef); return {accepted: false}; }
      const [from, to, blockA, blockB] = await Promise.all([
        tx.get(db.doc(`users/${data.fromUid}`)), tx.get(db.doc(`users/${uid}`)),
        tx.get(db.doc(`users/${data.fromUid}/blocks/${uid}`)), tx.get(db.doc(`users/${uid}/blocks/${data.fromUid}`)),
      ]);
      if (!from.exists || !to.exists || blockA.exists || blockB.exists) throw new Error('This request cannot be accepted.');
      tx.set(db.doc(`users/${uid}/friends/${data.fromUid}`), {...publicFriendProfile(data.fromUid, from.data()), createdAt: FieldValue.serverTimestamp()});
      tx.set(db.doc(`users/${data.fromUid}/friends/${uid}`), {...publicFriendProfile(uid, to.data()), createdAt: FieldValue.serverTimestamp()});
      tx.delete(requestRef);
      return {accepted: true};
    });
  }

  const targetUid = identifier(input.targetUid);
  if (targetUid === uid) throw new Error('You cannot add yourself.');
  const pairId = friendshipId(uid, targetUid);
  if (action === 'send') {
    return db.runTransaction(async (tx) => {
      const refs = {
        me: db.doc(`users/${uid}`), them: db.doc(`users/${targetUid}`), request: db.doc(`friend_requests/${pairId}`),
        mine: db.doc(`users/${uid}/friends/${targetUid}`), blockA: db.doc(`users/${uid}/blocks/${targetUid}`), blockB: db.doc(`users/${targetUid}/blocks/${uid}`),
      };
      const [me, them, existing, friend, blockA, blockB] = await Promise.all(Object.values(refs).map((ref) => tx.get(ref)));
      if (!them.exists) throw new Error('Driver not found.');
      if (friend.exists) throw new Error('You are already friends.');
      if (blockA.exists || blockB.exists) throw new Error('This driver is unavailable.');
      if (existing.exists) throw new Error('A request already exists.');
      tx.create(refs.request, {id: pairId, fromUid: uid, toUid: targetUid,
        fromProfile: publicFriendProfile(uid, me.data() || {}), toProfile: publicFriendProfile(targetUid, them.data()),
        participants: [uid, targetUid], status: 'pending', createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
      return {sent: true};
    });
  }
  if (action === 'remove') {
    const batch = db.batch();
    batch.delete(db.doc(`users/${uid}/friends/${targetUid}`));
    batch.delete(db.doc(`users/${targetUid}/friends/${uid}`));
    batch.delete(db.doc(`friend_requests/${pairId}`));
    await batch.commit(); return {removed: true};
  }
  if (action === 'block') {
    const batch = db.batch();
    batch.set(db.doc(`users/${uid}/blocks/${targetUid}`), {uid: targetUid, createdAt: FieldValue.serverTimestamp()});
    batch.delete(db.doc(`users/${uid}/friends/${targetUid}`));
    batch.delete(db.doc(`users/${targetUid}/friends/${uid}`));
    batch.delete(db.doc(`friend_requests/${pairId}`));
    await batch.commit(); return {blocked: true};
  }
  throw new Error('Unknown friends action.');
});


const DRIVE_TOGETHER_MAX_PARTICIPANTS = 10;
const DRIVE_TOGETHER_OPEN = new Set(['lobby', 'active']);
const DRIVE_TOGETHER_CONTINUING = new Set(['joined', 'ready', 'driving', 'arrived']);

function validateDestination(dest) {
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
      ? {placeId: dest.placeId.trim().slice(0, 120)}
      : {}),
  };
}

function driveSessionRef(value) {
  return db.doc(`driveTogetherSessions/${identifier(value)}`);
}
function acceptedFriendshipRef(firstUid, secondUid) {
  return db.doc(`friendships/${friendshipId(firstUid, secondUid)}`);
}
async function acceptedFriendInTransaction(tx, firstUid, secondUid) {
  const [friendship, firstBlock, secondBlock] = await Promise.all([
    tx.get(acceptedFriendshipRef(firstUid, secondUid)),
    tx.get(db.doc(`users/${firstUid}/blocks/${secondUid}`)),
    tx.get(db.doc(`users/${secondUid}/blocks/${firstUid}`)),
  ]);
  const relation = friendship.data();
  return relation?.status === 'accepted'
    && Array.isArray(relation.participants)
    && relation.participants.includes(firstUid)
    && relation.participants.includes(secondUid)
    && !firstBlock.exists && !secondBlock.exists;
}
function serializeDriveSession(id, data) {
  const millis = (value) => value?.toMillis ? value.toMillis() : value || null;
  return {...data, id, createdAt: millis(data.createdAt),
    startedAt: millis(data.startedAt), endedAt: millis(data.endedAt)};
}
async function openDriveSessionsFor(tx, uid) {
  const snapshot = await tx.get(
    db.collection('driveTogetherSessions').where('participantIds', 'array-contains', uid),
  );
  return snapshot.docs.filter((document) => DRIVE_TOGETHER_OPEN.has(document.data().status));
}
async function hasOtherJoinedDriveSession(tx, uid, excludedSessionId) {
  const sessions = await openDriveSessionsFor(tx, uid);
  for (const session of sessions) {
    if (session.id === excludedSessionId) continue;
    const membership = await tx.get(session.ref.collection('participants').doc(uid));
    if (membership.exists && DRIVE_TOGETHER_CONTINUING.has(membership.data().state)) return true;
  }
  return false;
}
async function sendDriveTogetherNotification(userIds, title, body, sessionId, type) {
  if (!userIds.length) return;
  const profiles = await db.getAll(...userIds.map((uid) => db.doc(`users/${uid}`)));
  const tokens = [...new Set(profiles.map((doc) => doc.data()?.fcmToken)
    .filter((token) => typeof token === 'string' && token.length > 20))];
  if (!tokens.length) return;
  await getMessaging().sendEachForMulticast({tokens, notification: {title, body},
    data: {type, sessionId, route: '/friends'}, android: {priority: 'high'},
    apns: {payload: {aps: {sound: 'default'}}}});
}

function sanitizeTripSummary(raw) {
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

// Drive Together uses the existing friendship graph, personal trip recorder,
// and live_presence coordinates. This callable owns session mutations so no
// client can spoof another participant or race a lifecycle transition.
exports.driveTogether = callable(async (uid, input) => {
  const action = input.action;
  if (action === 'create') {
    const requested = Array.isArray(input.friendIds) ? input.friendIds : [];
    const friendIds = [...new Set(requested.map(identifier).filter((id) => id !== uid))];
    if (!friendIds.length) throw new Error('Select at least one friend.');
    if (friendIds.length + 1 > DRIVE_TOGETHER_MAX_PARTICIPANTS) {
      throw new Error(`Drive Together supports up to ${DRIVE_TOGETHER_MAX_PARTICIPANTS} people.`);
    }
    const destination = validateDestination(input.destination);
    const ref = db.collection('driveTogetherSessions').doc();
    const result = await db.runTransaction(async (tx) => {
      if (await hasOtherJoinedDriveSession(tx, uid, null)) {
        throw new Error('You already have an open Drive Together session.');
      }
      for (const friendUid of friendIds) {
        if (!await acceptedFriendInTransaction(tx, uid, friendUid)) {
          throw new Error('Every invited driver must be an accepted friend.');
        }
      }
      const participantIds = [uid, ...friendIds];
      const session = {id: ref.id, hostUserId: uid, status: 'lobby', participantIds,
        destination, allowLateJoin: input.allowLateJoin !== false, createdAt: FieldValue.serverTimestamp(),
        startedAt: null, endedAt: null};
      tx.create(ref, session);
      tx.create(ref.collection('participants').doc(uid), {userId: uid, state: 'ready',
        invitedAt: FieldValue.serverTimestamp(), joinedAt: FieldValue.serverTimestamp(),
        startedAt: null, finishedAt: null, leftAt: null, arrivedAt: null, tripId: null});
      for (const friendUid of friendIds) {
        tx.create(ref.collection('participants').doc(friendUid), {userId: friendUid,
          state: 'invited', invitedAt: FieldValue.serverTimestamp(), joinedAt: null,
          startedAt: null, finishedAt: null, leftAt: null, arrivedAt: null, tripId: null});
      }
      return {...session, createdAt: Date.now()};
    });
    try {
      const host = (await db.doc(`users/${uid}`).get()).data()?.displayName || 'A friend';
      const inviteMsg = destination
        ? `${host} invited you to Drive Together to ${destination.name}`
        : `${host} invited you to Drive Together`;
      await sendDriveTogetherNotification(friendIds, inviteMsg,
        'Open TripRank to join the drive.', ref.id, 'drive_together_invite');
    } catch (error) { console.error('Drive Together invite notification failed', error); }
    return serializeDriveSession(ref.id, result);
  }

  const ref = driveSessionRef(input.sessionId);
  let participantStateBefore = null;
  const response = await db.runTransaction(async (tx) => {
    const sessionDoc = await tx.get(ref);
    if (!sessionDoc.exists) throw new Error('Drive Together session is unavailable.');
    const session = sessionDoc.data();
    if (!session.participantIds?.includes(uid)) throw new Error('You are not part of this session.');
    const participantRef = ref.collection('participants').doc(uid);
    const participantDoc = await tx.get(participantRef);
    if (!participantDoc.exists) throw new Error('Session membership is unavailable.');
    const participant = participantDoc.data();
    participantStateBefore = participant.state;
    const now = FieldValue.serverTimestamp();

    if (action === 'accept') {
      if (participant.state === 'joined' || participant.state === 'ready' ||
          participant.state === 'driving' || participant.state === 'arrived') {
        return session;
      }
      if (participant.state !== 'invited') throw new Error('This invite is no longer available.');
      if (session.status !== 'lobby' && !(session.status === 'active' && session.allowLateJoin === true)) {
        throw new Error('This session is no longer accepting drivers.');
      }
      if (!await acceptedFriendInTransaction(tx, uid, session.hostUserId)) {
        throw new Error('This invite is no longer available.');
      }
      if (await hasOtherJoinedDriveSession(tx, uid, ref.id)) {
        throw new Error('Leave your other Drive Together session first.');
      }
      tx.update(participantRef, {state: 'joined', joinedAt: now});
    } else if (action === 'decline') {
      if (participant.state === 'declined') return session;
      if (participant.state !== 'invited' || session.status !== 'lobby') {
        throw new Error('This invite can no longer be declined.');
      }
      tx.update(participantRef, {state: 'declined'});
    } else if (action === 'ready') {
      if (session.status !== 'lobby') throw new Error('The lobby has already ended.');
      if (uid !== session.hostUserId &&
          !await acceptedFriendInTransaction(tx, uid, session.hostUserId)) {
        throw new Error('Friendship is no longer active.');
      }
      const next = input.ready === true ? 'ready' : 'joined';
      if (participant.state === next) return session;
      if (!['joined', 'ready'].includes(participant.state)) throw new Error('Join the lobby first.');
      tx.update(participantRef, {state: next});
    } else if (action === 'setDestination') {
      if (session.hostUserId !== uid) throw new Error('Only the host can set the destination.');
      if (session.status !== 'lobby') throw new Error('Destination can only be changed during the lobby.');
      const nextDest = validateDestination(input.destination);
      tx.update(ref, {destination: nextDest});
      return {...session, destination: nextDest};
    } else if (action === 'start') {
      if (session.hostUserId !== uid) throw new Error('Only the host can start.');
      if (session.status === 'active') return session;
      if (session.status !== 'lobby') throw new Error('This session cannot be started.');
      const participantSnapshot = await tx.get(ref.collection('participants'));
      const continuing = participantSnapshot.docs.filter((document) =>
        DRIVE_TOGETHER_CONTINUING.has(document.data().state));
      const valid = [];
      const invalid = [];
      for (const document of continuing) {
        if (document.id === uid || await acceptedFriendInTransaction(tx, uid, document.id)) {
          valid.push(document.id);
        } else {
          invalid.push(document);
        }
      }
      if (valid.length < 2) throw new Error('At least one friend must join before starting.');
      for (const document of invalid) {
        tx.update(document.ref, {state: 'left', leftAt: now});
      }
      tx.update(ref, {status: 'active', startedAt: now});
    } else if (action === 'driving') {
      if (session.status !== 'active') throw new Error('The session has not started.');
      if (uid !== session.hostUserId &&
          !await acceptedFriendInTransaction(tx, uid, session.hostUserId)) {
        throw new Error('Friendship is no longer active.');
      }
      const tripId = identifier(input.tripId);
      if (participant.state === 'driving' && participant.tripId === tripId) return session;
      if (!['joined', 'ready'].includes(participant.state)) throw new Error('You cannot start from this state.');
      tx.update(participantRef, {state: 'driving', startedAt: now, tripId});
    } else if (action === 'arrived') {
      if (session.status !== 'active') throw new Error('The session is not active.');
      if (!session.destination) throw new Error('This session has no destination.');
      if (participant.state === 'arrived') return session; // Idempotent
      if (participant.state !== 'driving') throw new Error('Only driving participants can arrive.');
      tx.update(participantRef, {state: 'arrived', arrivedAt: now});
    } else if (action === 'finish' || action === 'leave') {
      if (participant.state === 'finished' && action === 'finish') {
        const summary = sanitizeTripSummary(input.summary);
        if (summary) tx.update(participantRef, {summary});
        return session;
      }
      if (['finished', 'left'].includes(participant.state)) return session;
      if (!DRIVE_TOGETHER_OPEN.has(session.status)) return session;
      const participantSnapshot = session.status === 'active'
        ? await tx.get(ref.collection('participants')) : null;
      if (action === 'finish') {
        const tripId = identifier(input.tripId);
        if (!['driving', 'arrived'].includes(participant.state) || participant.tripId !== tripId) {
          throw new Error('Trip does not match this participant.');
        }
        const summary = sanitizeTripSummary(input.summary);
        const updates = {state: 'finished', finishedAt: now};
        if (summary) updates.summary = summary;
        tx.update(participantRef, updates);
      } else {
        tx.update(participantRef, {state: 'left', leftAt: now});
      }
      if (session.status === 'lobby' && session.hostUserId === uid) {
        tx.update(ref, {status: 'cancelled', endedAt: now});
      } else if (session.status === 'active') {
        const anyoneContinuing = participantSnapshot.docs.some((document) => {
          if (document.id === uid) return false;
          return DRIVE_TOGETHER_CONTINUING.has(document.data().state);
        });
        if (!anyoneContinuing) tx.update(ref, {status: 'completed', endedAt: now});
      }
    } else if (action === 'submitSummary') {
      const tripId = identifier(input.tripId);
      if (participant.tripId !== tripId) {
        throw new Error('Trip does not match this participant.');
      }
      if (!['driving', 'arrived', 'finished'].includes(participant.state)) {
        throw new Error('Participant is not eligible for summary submission.');
      }
      const summary = sanitizeTripSummary(input.summary);
      if (summary) {
        tx.update(participantRef, {summary});
      }
    } else if (action === 'cancel') {
      if (session.hostUserId !== uid) throw new Error('Only the host can cancel.');
      if (session.status === 'cancelled') return session;
      if (session.status !== 'lobby') throw new Error('Only a lobby can be cancelled.');
      tx.update(ref, {status: 'cancelled', endedAt: now});
    } else {
      throw new Error('Unknown Drive Together action.');
    }
    return session;
  });

  if (action === 'start' && response.status === 'lobby') {
    try {
      const participants = await ref.collection('participants').get();
      const recipients = participants.docs.filter((document) =>
        document.id !== uid && ['joined', 'ready'].includes(document.data().state)).map((document) => document.id);
      await sendDriveTogetherNotification(recipients, 'Your Drive Together session started',
        'Open TripRank when you are ready to record.', ref.id, 'drive_together_started');
    } catch (error) { console.error('Drive Together start notification failed', error); }
  } else if (action === 'arrived' && participantStateBefore !== 'arrived') {
    try {
      const userDoc = await db.doc(`users/${uid}`).get();
      const driverName = userDoc.data()?.displayName || 'A driver';
      const sessionDoc = await ref.get();
      const destName = sessionDoc.data()?.destination?.name || 'the destination';
      const participants = await ref.collection('participants').get();
      const recipients = participants.docs.filter((document) =>
        document.id !== uid && DRIVE_TOGETHER_CONTINUING.has(document.data().state)).map((document) => document.id);
      await sendDriveTogetherNotification(recipients, `${driverName} arrived`,
        `Arrived at ${destName}.`, ref.id, 'drive_together_arrived');
    } catch (error) { console.error('Drive Together arrival notification failed', error); }
  }
  const latest = (await ref.get()).data() || response;
  return serializeDriveSession(ref.id, latest);
});

// Validate the owned route object and derive ranking inputs on the server.

// A presence document is created once per drive and updated while moving.
// Notify accepted friends only on creation so GPS updates never create spam.
exports.notifyFriendsDriveStarted = onDocumentCreated(
  {...options, document: 'live_presence/{uid}'},
  async (event) => {
    const presence = event.data?.data();
    const driverUid = event.params.uid;
    const visibleTo = Array.isArray(presence?.visibleTo)
      ? [...new Set(presence.visibleTo.filter((uid) => typeof uid === 'string' && uid !== driverUid))].slice(0, 100)
      : [];
    if (!visibleTo.length) return;

    const [driver, ...friends] = await db.getAll(
      db.doc(`users/${driverUid}`),
      ...visibleTo.map((uid) => db.doc(`users/${identifier(uid)}`)),
    );
    const driverName = driver.data()?.displayName || 'A friend';
    const tokens = [...new Set(friends.map((doc) => doc.data()?.fcmToken).filter((token) => typeof token === 'string' && token.length > 20))];
    if (!tokens.length) return;

    await getMessaging().sendEachForMulticast({
      tokens,
      notification: {
        title: `${driverName} started a drive`,
        body: 'Open TripRank to follow them live.',
      },
      data: {type: 'friend_drive_started', friendUid: driverUid, route: '/friends'},
      android: {priority: 'high'},
      apns: {payload: {aps: {sound: 'default'}}},
    });
  },
);

exports.verifyTrip = onDocumentWritten({...options, retry: true, document: 'users/{uid}/trips/{tripId}'}, async (event) => {
  const {uid, tripId} = event.params;
  const source = event.data.after;
  const verified = db.doc(`verified_trips/${uid}/trips/${tripId}`);
  if (!source.exists) {
    await db.runTransaction(async(tx)=> {
      if (!(await tx.get(source.ref)).exists) tx.delete(verified);
    });
    return;
  }
  const trip = source.data();
  if (trip.status !== 'completed') {
    return db.runTransaction(async(tx)=> {
      const latest=await tx.get(source.ref);
      if(latest.updateTime?.isEqual(source.updateTime)) tx.delete(verified);
    });
  }
  const expected = `users/${uid}/trips/${tripId}/route.polyline`;
  let payload;
  if (trip.userId !== uid || trip.id !== tripId || trip.routeStoragePath !== expected) {
    return db.runTransaction(async (tx) => {
      const latest=await tx.get(source.ref);
      if (latest.updateTime?.isEqual(source.updateTime)) tx.delete(verified);
    });
  }
  let file=getStorage().bucket('triprank-46696.firebasestorage.app').file(expected);
  let metadata;
  try { [metadata]=await file.getMetadata(); }
  catch(e) {
    if(e.code!==404) throw e;
    file=getStorage().bucket('triprank-46696.appspot.com').file(expected);
    [metadata]=await file.getMetadata();
  }
  if (Number(metadata.size)>5*1024*1024) {
    return db.runTransaction(async(tx)=> {
      const latest=await tx.get(source.ref);
      if(latest.updateTime?.isEqual(source.updateTime)) tx.delete(verified);
    });
  }
  const [buffer]=await file.download(); payload=buffer.toString('utf8');
  let summary;
  try { summary=summarizeRoute(payload); }
  catch (_) {
    return db.runTransaction(async (tx) => {
      const latest=await tx.get(source.ref);
      if (latest.updateTime?.isEqual(source.updateTime)) tx.delete(verified);
    });
  }
  const fingerprint=hash(payload);
  await db.runTransaction(async (tx) => {
    const latest = await tx.get(source.ref);
    // Old trigger events cannot overwrite a newer edited/deleted trip.
    if (!latest.exists || !latest.updateTime.isEqual(source.updateTime)) return;
    const routeRef=db.doc(`verified_route_ids/${uid}_${fingerprint}`);
    const existing=await tx.get(routeRef);
    if (existing.exists && existing.data().tripId !== tripId) { tx.delete(verified); return; }
    tx.set(routeRef,{tripId});
    tx.set(verified,{...summary,routeStoragePath:expected,routeHash:fingerprint});
  });
});

// Clients cannot write rankings. Independent route summaries supply the totals.
exports.rebuildLeaderboard = onDocumentWritten({...options, retry: true, document: 'verified_trips/{uid}/trips/{tripId}'}, async (event) => {
  const uid = event.params.uid;
  // Transactional reads prevent concurrent events overwriting newer totals.
  await db.runTransaction(async (tx) => {
    const [trips, profile, grant, store] = await Promise.all([
      tx.get(db.collection(`verified_trips/${uid}/trips`)), tx.get(db.doc(`users/${uid}`)), tx.get(db.doc(`premium_grants/${uid}`)), tx.get(db.doc(`store_access/${uid}`)),
    ]);
    const valid = trips.docs.map((doc) => doc.data()).filter(validTrip);
    const p = profile.data() || {};
    const distance = valid.reduce((sum, t) => sum + t.distanceMeters / 1000, 0);
    const score = valid.length ? valid.reduce((sum, t) => sum + t.score, 0) / valid.length : 0;
    const now = new Date();
    const thursday = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
    thursday.setUTCDate(thursday.getUTCDate() + 4 - (thursday.getUTCDay() || 7));
    const yearStart = new Date(Date.UTC(thursday.getUTCFullYear(), 0, 1));
    const week = Math.ceil((((thursday - yearStart) / 86400000) + 1) / 7);
    tx.set(db.doc(`leaderboard/${uid}`), {
      userId: uid, displayName: p.displayName || 'Driver', avatarId: p.avatarId || null,
      totalTrips: valid.length, totalDistanceKm: distance, driverScore: score,
      maxSpeedKmh: Math.max(0, ...valid.map((t) => t.topSpeedKmh)), xp: Math.floor(distance * 10), challengePoints: 0,
      grade: score >= 90 ? 'A' : score >= 75 ? 'B' : 'C', levelEmoji: '🔰',
      isPro: (grant.data()?.expiresAt?.toMillis() || 0) > Date.now() || store.data()?.lifetime === true || (store.data()?.expiresAt || 0)>Date.now(),
      proLifetime: store.data()?.lifetime === true,
      proExpiresAt: Math.max(grant.data()?.expiresAt?.toMillis() || 0, store.data()?.expiresAt || 0),
      city: p.city || '', state: p.state || '', country: p.country || '', countryCode: p.countryCode || '', region: p.region || '',
      weekKey: `${thursday.getUTCFullYear()}-W${String(week).padStart(2, '0')}`,
      monthKey: `${now.getUTCFullYear()}-${String(now.getUTCMonth() + 1).padStart(2, '0')}`,
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
  });
});

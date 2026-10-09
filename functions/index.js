'use strict';
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, Timestamp, FieldValue} = require('firebase-admin/firestore');
const {onCall, HttpsError} = require('firebase-functions/v2/https');
const {getStorage} = require('firebase-admin/storage');
const {onDocumentWritten} = require('firebase-functions/v2/firestore');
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

// Validate the owned route object and derive ranking inputs on the server.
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

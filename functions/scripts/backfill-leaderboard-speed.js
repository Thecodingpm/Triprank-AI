'use strict';

// Rebuilds the missing leaderboard maxSpeedKmh mirror from users/{uid}/trips.
// Dry-run is the default. Pass --apply to write only the derived speed field.

const {initializeApp, applicationDefault} = require('firebase-admin/app');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');

initializeApp({credential: applicationDefault(), projectId: 'triprank-46696'});
const db = getFirestore();
const apply = process.argv.includes('--apply');

function tripSpeed(fields) {
  const analytics = fields.analytics;
  if (analytics && typeof analytics === 'object') {
    const value = Number(analytics.maxSpeedKmh);
    if (Number.isFinite(value) && value > 0 && value <= 350) return value;
  }
  if (typeof analytics === 'string') {
    try {
      const value = Number(JSON.parse(analytics).maxSpeedKmh);
      if (Number.isFinite(value) && value > 0 && value <= 350) return value;
    } catch (_) {}
  }
  return 0;
}

function ownerUid(doc) {
  const parts = doc.ref.path.split('/');
  return parts.length >= 4 && parts[0] === 'users' && parts[2] === 'trips'
    ? parts[1]
    : null;
}

async function main() {
  const trips = await db.collectionGroup('trips').get();
  const maxima = new Map();

  for (const doc of trips.docs) {
    const uid = ownerUid(doc);
    if (!uid) continue;
    const speed = tripSpeed(doc.data());
    if (speed > (maxima.get(uid) || 0)) maxima.set(uid, speed);
  }

  const candidates = [...maxima.entries()].filter(([, speed]) => speed > 0);
  const existingByUid = new Map();
  for (let offset = 0; offset < candidates.length; offset += 100) {
    const chunk = candidates.slice(offset, offset + 100);
    const snapshots = await db.getAll(
      ...chunk.map(([uid]) => db.collection('leaderboard').doc(uid)),
    );
    for (let index = 0; index < chunk.length; index++) {
      existingByUid.set(chunk[index][0], snapshots[index]);
    }
  }
  let changed = 0;
  let batch = db.batch();
  let batchSize = 0;

  for (const [uid, speed] of candidates) {
    const ref = db.collection('leaderboard').doc(uid);
    const current = existingByUid.get(uid);
    const existing = Number(current.data()?.maxSpeedKmh || 0);
    if (existing >= speed) continue;
    changed++;
    if (apply) {
      batch.set(
        ref,
        {userId: uid, maxSpeedKmh: speed, updatedAt: FieldValue.serverTimestamp()},
        {merge: true},
      );
      batchSize++;
      if (batchSize === 400) {
        await batch.commit();
        batch = db.batch();
        batchSize = 0;
      }
    }
  }

  if (apply && batchSize > 0) await batch.commit();
  console.log(JSON.stringify({
    mode: apply ? 'apply' : 'dry-run',
    tripsScanned: trips.size,
    usersWithValidSpeed: candidates.length,
    leaderboardDocumentsToUpdate: changed,
  }, null, 2));
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});

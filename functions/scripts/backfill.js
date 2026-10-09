'use strict';
// Admin-only migration. Dry run is the default; never copy client premium flags or scores.
const project = process.argv.find((arg) => arg.startsWith('--project='))?.slice(10);
if (!project || !/^[a-z][a-z0-9-]+$/.test(project)) {
  throw new Error('Pass --project=YOUR_FIREBASE_PROJECT; add --apply only after reviewing the dry run.');
}
process.env.GCLOUD_PROJECT = project;
const {getFirestore, FieldPath} = require('firebase-admin/firestore');
const backend = require('../index');
const db = getFirestore();
const apply = process.argv.includes('--apply');
(async () => {
  let cursor, scanned = 0, failed = 0;
  const owners = new Set();
  do {
    let query = db.collectionGroup('trips').orderBy(FieldPath.documentId()).limit(200);
    if (cursor) query = query.startAfter(cursor);
    const page = await query.get();
    if (page.empty) break;
    for (const trip of page.docs) {
      const match = /^users\/([^/]+)\/trips\/([^/]+)$/.exec(trip.ref.path);
      if (!match) continue;
      scanned++; owners.add(match[1]);
      if (!apply) continue;
      try {
        await backend.verifyTrip.run({params: {uid: match[1], tripId: match[2]}, data: {after: trip}});
      } catch (error) {
        failed++;
        console.error('Verification failed:', trip.ref.path, error.message);
      }
    }
    cursor = page.docs.at(-1);
  } while (cursor);
  // Include accounts with an existing ranking but no remaining trips.
  for (const entry of (await db.collection('leaderboard').get()).docs) owners.add(entry.id);
  if (apply) for (const uid of owners) {
    await backend.rebuildLeaderboard.run({params: {uid}});
    try {
      await backend.syncStoreAccess.run({auth: {uid, token: {}}, data: {}});
    } catch (error) {
      failed++; console.error('Store verification failed:', uid, error.message);
    }
  }
  console.log(JSON.stringify({mode: apply ? 'apply' : 'dry-run', sourceTrips: scanned, accounts: owners.size, failures: failed}));
  if (failed) process.exitCode = 1;
})().catch((error) => { console.error(error.message); process.exitCode = 1; });

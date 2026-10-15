'use strict';
// Creates name reservations only. Never changes existing user profiles.
const {initializeApp, applicationDefault} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const projectId = process.env.GOOGLE_CLOUD_PROJECT;
if (!projectId) throw new Error('Set GOOGLE_CLOUD_PROJECT explicitly.');
initializeApp({credential: applicationDefault(), projectId});
const db = getFirestore();
(async () => {
  const users = await db.collection('users').get();
  const names = new Map();
  for (const user of users.docs) {
    const key = (user.data().displayName || '').trim().toLowerCase();
    // New usernames cannot contain these characters, so they cannot collide.
    if (!key || key === '.' || key === '..' || !/^[a-z0-9_. -]+$/.test(key)) continue;
    if (!names.has(key)) names.set(key, []);
    names.get(key).push(user.id);
  }
  const conflicts = [];
  for (const [key, owners] of names) {
    const claim = await db.collection('usernames').doc(key).get();
    if (claim.exists) {
      const previous=claim.data().legacyOwners || [claim.data().userId];
      if (owners.some(id => !previous.includes(id)) || previous.some(id => !owners.includes(id))) conflicts.push(key);
    }
  }
  console.log(JSON.stringify({users:users.size, names:names.size, legacyDuplicateGroups:[...names.values()].filter(ids=>ids.length>1).length, conflicts},null,2));
  if (conflicts.length) throw new Error('Reservation conflicts found. No writes performed.');
  if (!process.argv.includes('--apply')) return;
  // Activate only after reviewed rules are deployed and app release is ready.
  await db.doc('config/username_registry').set({ready:false});
  for (const [key, owners] of names) {
    await db.runTransaction(async tx => {
      const claim=db.collection('usernames').doc(key);
      const profiles=await Promise.all(owners.map(id=>tx.get(db.doc(`users/${id}`))));
      const reserved=await tx.get(claim);
      if (profiles.some(p=>(p.data()?.displayName || '').trim().toLowerCase()!==key)) throw new Error('Profile changed; rerun migration.');
      if (!reserved.exists) tx.create(claim,{legacyOwners:owners});
    });
  }
  await db.doc('config/username_registry').set({ready:true});
  console.log('Name registry activated; existing profiles unchanged.');
})().catch(error => {console.error(error.message);process.exitCode=1;});

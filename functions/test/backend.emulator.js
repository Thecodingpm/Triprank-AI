'use strict';
const {test,before} = require('node:test');
const assert=require('node:assert/strict');
const backend=require('../index');
const {getFirestore,Timestamp}=require('firebase-admin/firestore');
const db=getFirestore();
const request=(uid,data,provider='google.com')=>({auth:{uid,token:{firebase:{sign_in_provider:provider}}},data});
before(async()=>{
  await db.doc('promo_codes/SINGLE7').set({active:true,durationDays:7,singleUse:true});
  await db.doc('promo_codes/MULTI7').set({active:true,durationDays:7,singleUse:false});
  await db.doc('promo_codes/EXPIRED7').set({active:true,durationDays:7,expiresAt:Timestamp.fromMillis(1)});
});
test('promo redemption is atomic: concurrent users cannot reuse a single-use code',async()=>{
  const results=await Promise.allSettled([
    backend.redeemPromo.run(request('promo-a',{code:'SINGLE7'})),
    backend.redeemPromo.run(request('promo-b',{code:'SINGLE7'})),
  ]);
  assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
  const redeemed=(await db.doc('promo_codes/SINGLE7').get()).data();
  assert.equal(redeemed.active,false);
  assert.ok((await db.doc(`premium_grants/${redeemed.usedBy}`).get()).data().expiresAt.toMillis()>Date.now());
});
test('same user cannot replay a reusable promo; expired and anonymous redemptions rejected',async()=>{
  await backend.redeemPromo.run(request('promo-c',{code:'MULTI7'}));
  await assert.rejects(()=>backend.redeemPromo.run(request('promo-c',{code:'MULTI7'})));
  await assert.rejects(()=>backend.redeemPromo.run(request('promo-d',{code:'EXPIRED7'})));
  await assert.rejects(()=>backend.redeemPromo.run(request('guest-promo',{code:'MULTI7'},'anonymous')));
  await assert.rejects(()=>backend.redeemPromo.run({data:{code:'MULTI7'}}));
});
test('joining lobby is atomic, excludes host, and does not accept spoofed identity fields',async()=>{
  const room=await backend.liveBattle.run(request('live-host',{action:'create',targetDistanceMeters:1000,isPrivate:true}));
  await assert.rejects(()=>backend.liveBattle.run(request('live-host',{action:'join',code:room.code})));
  const results=await Promise.allSettled(['live-a','live-b'].map(uid=>backend.liveBattle.run(request(uid,{action:'join',code:room.code,opponent:{userId:'spoof'}}))));
  assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
  const session=(await db.doc(`live_battles/${room.id}`).get()).data();
  assert.ok(['live-a','live-b'].includes(session.opponent.userId));
  assert.equal(session.isPrivate,true);
  await assert.rejects(()=>backend.liveBattle.run(request('outsider',{action:'cancel',battleId:room.id})));
});
test('driver challenge uses server summaries instead of caller-supplied scores',async()=>{
  const t={status:'completed',startTime:Date.now(),durationSeconds:60,distanceMeters:1000,topSpeedKmh:60,averageSpeedKmh:60,score:80,smoothness:85,harshBrakingCount:0,harshAccelCount:0};
  await db.doc('premium_grants/challenge-a').set({expiresAt:Timestamp.fromMillis(Date.now()+86400000)});
  await db.doc('verified_trips/challenge-a/trips/a').set(t);
  await db.doc('verified_trips/challenge-b/trips/b').set({...t,score:90});
  const battle=await backend.driverBattle.run(request('challenge-a',{action:'create',creator:{driverScore:100}}));
  assert.equal(battle.creator.driverScore,80);
  const result=await backend.driverBattle.run(request('challenge-b',{action:'join',code:battle.code,winnerId:'challenge-a',opponent:{driverScore:0}}));
  assert.equal(result.winnerId,'challenge-b');
  await assert.rejects(()=>backend.driverBattle.run(request('challenge-c',{action:'join',code:battle.code})));
});
test('legacy client premium flags never create a server-owned grant',async()=>{
  await db.doc('users/legacy-premium').set({isPremium:true,subscriptionExpiresAt:Timestamp.fromMillis(Date.now()+86400000)});
  assert.equal((await db.doc('premium_grants/legacy-premium').get()).exists,false);
});

test('friends search exposes only public profile fields and hides blocked drivers', async()=> {
  await db.doc('users/friend-a').set({displayName:'Road Alpha',displayNameLower:'road alpha',avatarId:'img2',email:'private@example.com'});
  await db.doc('users/friend-b').set({displayName:'Road Beta',displayNameLower:'road beta',avatarId:'img3',email:'secret@example.com'});
  const found=await backend.friends.run(request('friend-a',{action:'search',query:'road b'}));
  assert.deepEqual(found.users,[{uid:'friend-b',displayName:'Road Beta',displayNameLower:'road beta',avatarId:'img3'}]);
  await backend.friends.run(request('friend-b',{action:'block',targetUid:'friend-a'}));
  const hidden=await backend.friends.run(request('friend-a',{action:'search',query:'road b'}));
  assert.deepEqual(hidden.users,[]);
});

test('friend requests require the receiver and create a symmetric friendship', async()=> {
  await db.doc('users/request-a').set({displayName:'Request Alpha',displayNameLower:'request alpha',avatarId:'img1'});
  await db.doc('users/request-b').set({displayName:'Request Beta',displayNameLower:'request beta',avatarId:'img2'});
  await backend.friends.run(request('request-a',{action:'send',targetUid:'request-b'}));
  const id='request-a_request-b';
  const pending=(await db.doc(`friend_requests/${id}`).get()).data();
  assert.equal(pending.fromUid,'request-a');
  assert.equal(pending.toUid,'request-b');
  await assert.rejects(()=>backend.friends.run(request('outsider',{action:'respond',requestId:id,accept:true})));
  await assert.rejects(()=>backend.friends.run(request('request-a',{action:'send',targetUid:'request-b'})));
  await backend.friends.run(request('request-b',{action:'respond',requestId:id,accept:true}));
  assert.equal((await db.doc('users/request-a/friends/request-b').get()).exists,true);
  assert.equal((await db.doc('users/request-b/friends/request-a').get()).exists,true);
  assert.equal((await db.doc(`friend_requests/${id}`).get()).exists,false);
  await backend.friends.run(request('request-a',{action:'remove',targetUid:'request-b'}));
  assert.equal((await db.doc('users/request-a/friends/request-b').get()).exists,false);
  assert.equal((await db.doc('users/request-b/friends/request-a').get()).exists,false);
});

test('free and expired grant accounts cannot create a Pro driver battle', async()=> {
  const original = global.fetch;
  global.fetch = async () => ({ok:true,json:async()=>({request_date_ms:Date.now(),subscriber:{entitlements:{}}})});
  try {
    await db.doc('users/free-battle').set({isPremium:true});
    await db.doc('premium_grants/free-battle').set({expiresAt:Timestamp.fromMillis(1)});
    await assert.rejects(()=>backend.driverBattle.run(request('free-battle',{action:'create'})), /Pro is required/);
    assert.equal((await db.doc('store_access/free-battle').get()).data().active,false);
  } finally { global.fetch=original; }
});

async function seedDriveUsers(prefix, suffixes) {
  for (const suffix of suffixes) {
    const uid=`${prefix}-${suffix}`;
    await db.doc(`users/${uid}`).set({displayName:uid,displayNameLower:uid,avatarId:'img1'});
  }
}
async function seedDriveFriend(first, second) {
  const id=[first,second].sort().join('_');
  await db.doc(`friendships/${id}`).set({fromUid:first,toUid:second,
    participants:[first,second],status:'accepted',
    fromProfile:{uid:first,displayName:first,avatarId:'img1'},
    toProfile:{uid:second,displayName:second,avatarId:'img1'}});
}
const driveCall=(uid, action, extra={}) => backend.driveTogether.run(request(uid,{action,...extra}));

test('Drive Together creation validates friends, deduplicates, and creates independent participants', async()=> {
  await seedDriveUsers('dt-create',['host','b','c','outsider','blocked','limit']);
  await seedDriveFriend('dt-create-host','dt-create-b');
  await seedDriveFriend('dt-create-host','dt-create-c');
  await seedDriveFriend('dt-create-host','dt-create-blocked');
  await db.doc('users/dt-create-blocked/blocks/dt-create-host').set({uid:'dt-create-host'});
  const session=await driveCall('dt-create-host','create',{friendIds:['dt-create-b','dt-create-b','dt-create-c']});
  assert.equal(session.status,'lobby');
  assert.deepEqual(session.participantIds,['dt-create-host','dt-create-b','dt-create-c']);
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}/participants/dt-create-host`).get()).data().state,'ready');
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}/participants/dt-create-b`).get()).data().state,'invited');
  await assert.rejects(()=>driveCall('dt-create-outsider','create',{friendIds:['dt-create-b']}),/accepted friend/);
  await assert.rejects(()=>driveCall('dt-create-blocked','create',{friendIds:['dt-create-host']}),/accepted friend/);
  const tooMany=Array.from({length:10},(_,i)=>`limit-friend-${i}`);
  await assert.rejects(()=>driveCall('dt-create-limit','create',{friendIds:tooMany}),/up to 10/);
});

test('Drive Together invite lifecycle is idempotent and cancelled invites cannot join', async()=> {
  await seedDriveUsers('dt-invite',['host','b','c']);
  await seedDriveFriend('dt-invite-host','dt-invite-b');
  await seedDriveFriend('dt-invite-host','dt-invite-c');
  const session=await driveCall('dt-invite-host','create',{friendIds:['dt-invite-b','dt-invite-c']});
  await driveCall('dt-invite-b','accept',{sessionId:session.id});
  await driveCall('dt-invite-b','accept',{sessionId:session.id});
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}/participants/dt-invite-b`).get()).data().state,'joined');
  await driveCall('dt-invite-c','decline',{sessionId:session.id});
  await driveCall('dt-invite-c','decline',{sessionId:session.id});
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}/participants/dt-invite-c`).get()).data().state,'declined');

  await seedDriveUsers('dt-cancel',['host','b']);
  await seedDriveFriend('dt-cancel-host','dt-cancel-b');
  const cancelled=await driveCall('dt-cancel-host','create',{friendIds:['dt-cancel-b']});
  await driveCall('dt-cancel-host','cancel',{sessionId:cancelled.id});
  await assert.rejects(()=>driveCall('dt-cancel-b','accept',{sessionId:cancelled.id}),/no longer accepting/);
});

test('Drive Together host start, personal trips, independent finish, leave, and completion', async()=> {
  await seedDriveUsers('dt-flow',['a','b','c','outsider']);
  await seedDriveFriend('dt-flow-a','dt-flow-b');
  await seedDriveFriend('dt-flow-a','dt-flow-c');
  const session=await driveCall('dt-flow-a','create',{friendIds:['dt-flow-b','dt-flow-c']});
  await driveCall('dt-flow-b','accept',{sessionId:session.id});
  await driveCall('dt-flow-c','accept',{sessionId:session.id});
  await driveCall('dt-flow-b','ready',{sessionId:session.id,ready:true});
  await driveCall('dt-flow-b','ready',{sessionId:session.id,ready:true});
  await driveCall('dt-flow-c','ready',{sessionId:session.id,ready:true});
  await assert.rejects(()=>driveCall('dt-flow-b','start',{sessionId:session.id}),/Only the host/);
  await driveCall('dt-flow-a','start',{sessionId:session.id});
  await driveCall('dt-flow-a','start',{sessionId:session.id});
  await driveCall('dt-flow-a','driving',{sessionId:session.id,tripId:'trip-a'});
  await driveCall('dt-flow-b','driving',{sessionId:session.id,tripId:'trip-b'});
  await driveCall('dt-flow-c','driving',{sessionId:session.id,tripId:'trip-c'});
  await driveCall('dt-flow-b','finish',{sessionId:session.id,tripId:'trip-b'});
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}`).get()).data().status,'active');
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}/participants/dt-flow-a`).get()).data().state,'driving');
  await driveCall('dt-flow-c','leave',{sessionId:session.id});
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}`).get()).data().status,'active');
  await driveCall('dt-flow-a','finish',{sessionId:session.id,tripId:'trip-a'});
  await driveCall('dt-flow-a','finish',{sessionId:session.id,tripId:'trip-a'});
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}`).get()).data().status,'completed');
  await assert.rejects(()=>driveCall('dt-flow-a','start',{sessionId:session.id}),/cannot be started/);
  await assert.rejects(()=>driveCall('dt-flow-outsider','leave',{sessionId:session.id}),/not part/);
});

test('Drive Together late join follows allowLateJoin and does not restart others', async()=> {
  for (const prefix of ['dt-late-yes','dt-late-no']) {
    await seedDriveUsers(prefix,['a','b','c']);
    await seedDriveFriend(`${prefix}-a`,`${prefix}-b`);
    await seedDriveFriend(`${prefix}-a`,`${prefix}-c`);
  }
  const yes=await driveCall('dt-late-yes-a','create',{friendIds:['dt-late-yes-b','dt-late-yes-c'],allowLateJoin:true});
  await driveCall('dt-late-yes-b','accept',{sessionId:yes.id});
  await driveCall('dt-late-yes-a','start',{sessionId:yes.id});
  await driveCall('dt-late-yes-c','accept',{sessionId:yes.id});
  assert.equal((await db.doc(`driveTogetherSessions/${yes.id}/participants/dt-late-yes-c`).get()).data().state,'joined');

  const no=await driveCall('dt-late-no-a','create',{friendIds:['dt-late-no-b','dt-late-no-c'],allowLateJoin:false});
  await driveCall('dt-late-no-b','accept',{sessionId:no.id});
  await driveCall('dt-late-no-a','start',{sessionId:no.id});
  await assert.rejects(()=>driveCall('dt-late-no-c','accept',{sessionId:no.id}),/no longer accepting/);
});

test('Drive Together respects friendship removal and block before lifecycle mutations', async()=> {
  await seedDriveUsers('dt-privacy',['a','b','c']);
  await seedDriveFriend('dt-privacy-a','dt-privacy-b');
  await seedDriveFriend('dt-privacy-a','dt-privacy-c');
  const session=await driveCall('dt-privacy-a','create',{friendIds:['dt-privacy-b','dt-privacy-c']});
  await db.doc('friendships/dt-privacy-a_dt-privacy-b').delete();
  await assert.rejects(()=>driveCall('dt-privacy-b','accept',{sessionId:session.id}),/no longer available/);
  await driveCall('dt-privacy-c','accept',{sessionId:session.id});
  await db.doc('users/dt-privacy-c/blocks/dt-privacy-a').set({uid:'dt-privacy-a'});
  await assert.rejects(()=>driveCall('dt-privacy-c','ready',{sessionId:session.id,ready:true}),/Friendship/);
});

test('Drive Together shared destination validation, host authority, arrival flow, and completion', async()=> {
  await seedDriveUsers('dt-dest',['host','b','c','outsider']);
  await seedDriveFriend('dt-dest-host','dt-dest-b');
  await seedDriveFriend('dt-dest-host','dt-dest-c');

  // 1. Invalid coordinates rejected
  await assert.rejects(
    () => driveCall('dt-dest-host','create',{
      friendIds:['dt-dest-b'],
      destination: {name:'Invalid Lat', latitude: 95.0, longitude: 74.0},
    }),
    /Invalid destination coordinates/
  );
  await assert.rejects(
    () => driveCall('dt-dest-host','create',{
      friendIds:['dt-dest-b'],
      destination: {name:'Invalid Lon', latitude: 31.5, longitude: 185.0},
    }),
    /Invalid destination coordinates/
  );

  // 2. Host creates session with valid destination
  const session = await driveCall('dt-dest-host','create',{
    friendIds:['dt-dest-b', 'dt-dest-c'],
    destination: {name:'Packages Mall', latitude: 31.47, longitude: 74.35, placeId:'mall_1'},
  });
  assert.equal(session.destination.name, 'Packages Mall');
  assert.equal(session.destination.latitude, 31.47);
  assert.equal(session.destination.longitude, 74.35);

  // 3. Participant cannot change destination; only host can change in lobby
  await driveCall('dt-dest-b','accept',{sessionId:session.id});
  await assert.rejects(
    () => driveCall('dt-dest-b','setDestination',{
      sessionId:session.id,
      destination: {name:'Mall of Lahore', latitude: 31.52, longitude: 74.36},
    }),
    /Only the host/
  );

  // 4. Host updates destination during lobby
  await driveCall('dt-dest-host','setDestination',{
    sessionId:session.id,
    destination: {name:'Emporium Mall', latitude: 31.46, longitude: 74.26},
  });
  const updatedDoc = (await db.doc(`driveTogetherSessions/${session.id}`).get()).data();
  assert.equal(updatedDoc.destination.name, 'Emporium Mall');

  // 5. Start session
  await driveCall('dt-dest-b','ready',{sessionId:session.id, ready:true});
  await driveCall('dt-dest-host','start',{sessionId:session.id});

  // 6. Cannot change destination once ACTIVE
  await assert.rejects(
    () => driveCall('dt-dest-host','setDestination',{
      sessionId:session.id,
      destination: {name:'New Destination', latitude: 31.5, longitude: 74.3},
    }),
    /during the lobby/
  );

  // 7. Driving transition
  await driveCall('dt-dest-host','driving',{sessionId:session.id, tripId:'trip-host'});
  await driveCall('dt-dest-b','driving',{sessionId:session.id, tripId:'trip-b'});

  // 8. Outsider cannot mark arrived
  await assert.rejects(
    () => driveCall('dt-dest-outsider','arrived',{sessionId:session.id}),
    /not part/
  );

  // 9. Participant marks self arrived (idempotent)
  await driveCall('dt-dest-b','arrived',{sessionId:session.id});
  await driveCall('dt-dest-b','arrived',{sessionId:session.id});
  assert.equal(
    (await db.doc(`driveTogetherSessions/${session.id}/participants/dt-dest-b`).get()).data().state,
    'arrived'
  );

  // Session remains active because host is still driving
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}`).get()).data().status, 'active');

  // 10. Arrived participant finishes their personal trip with summary
  const summaryB = {
    distanceKm: 12.4,
    durationSeconds: 1320,
    driverIndex: 91,
    smoothnessScore: 94,
    averageSpeedKmh: 33.8,
    hardBrakingCount: 0,
    hardAccelerationCount: 1,
    hardCornerCount: 0,
  };
  await driveCall('dt-dest-b','finish',{sessionId:session.id, tripId:'trip-b', summary: summaryB});
  const docB = (await db.doc(`driveTogetherSessions/${session.id}/participants/dt-dest-b`).get()).data();
  assert.equal(docB.state, 'finished');
  assert.equal(docB.summary.driverIndex, 91);
  assert.equal(docB.summary.distanceKm, 12.4);
  assert.equal((await db.doc(`driveTogetherSessions/${session.id}`).get()).data().status, 'active');

  // Test post-finish submitSummary update
  await driveCall('dt-dest-b','submitSummary',{
    sessionId:session.id,
    tripId:'trip-b',
    summary: {...summaryB, driverIndex: 92},
  });
  const docBUpdated = (await db.doc(`driveTogetherSessions/${session.id}/participants/dt-dest-b`).get()).data();
  assert.equal(docBUpdated.summary.driverIndex, 92);

  // 11. Host marks arrived and finishes personal trip with summary -> session completes
  const summaryHost = {
    distanceKm: 11.9,
    durationSeconds: 1260,
    driverIndex: 88,
    smoothnessScore: 90,
    averageSpeedKmh: 34.0,
    hardBrakingCount: 1,
    hardAccelerationCount: 1,
    hardCornerCount: 1,
  };
  await driveCall('dt-dest-host','arrived',{sessionId:session.id});
  await driveCall('dt-dest-host','finish',{sessionId:session.id, tripId:'trip-host', summary: summaryHost});
  const sessionCompleted = (await db.doc(`driveTogetherSessions/${session.id}`).get()).data();
  assert.equal(sessionCompleted.status, 'completed');
  const docHost = (await db.doc(`driveTogetherSessions/${session.id}/participants/dt-dest-host`).get()).data();
  assert.equal(docHost.summary.driverIndex, 88);
});


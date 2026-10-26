'use strict';
const {before,after,test} = require('node:test');
const {readFileSync} = require('node:fs');
const {initializeTestEnvironment,assertFails,assertSucceeds} = require('@firebase/rules-unit-testing');
const {doc,setDoc,updateDoc,deleteDoc,getDoc,collection,query,where,getDocs,writeBatch,serverTimestamp,limit,orderBy,startAt,endAt,documentId} = require('firebase/firestore');
let env;
before(async () => {
  env = await initializeTestEnvironment({projectId:'demo-triprank-security',firestore:{rules:readFileSync('../firestore.rules','utf8')}});
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db=ctx.firestore();
    await setDoc(doc(db,'users/alice'),{displayName:'Alice',displayNameLower:'alice',avatarId:'img1',isPremium:true});
    await setDoc(doc(db,'usernames/alice'),{userId:'alice'});
    await setDoc(doc(db,'config/username_registry'),{ready:true});
    await setDoc(doc(db,'leaderboard/alice'),{userId:'alice',driverScore:90,isPro:true});
    await setDoc(doc(db,'promo_codes/SECRET'),{active:true,durationDays:7});
    await setDoc(doc(db,'premium_grants/alice'),{source:'promo'});
    await setDoc(doc(db,'users/alice/blocks/mallory'),{uid:'mallory'});
    await setDoc(doc(db,'friendships/alice_bob'),{
      fromUid:'bob',toUid:'alice',participants:['alice','bob'],status:'pending',
      fromProfile:{uid:'bob',displayName:'Bob',avatarId:'img1'},
      toProfile:{uid:'alice',displayName:'Alice',avatarId:'img1'}
    });
  });
});
after(async () => {if(env) await env.cleanup();});
test('user can edit profile but cannot forge premium even in own doc', async () => {
  const db=env.authenticatedContext('alice').firestore();
  await assertSucceeds(updateDoc(doc(db,'users/alice'),{avatarId:'avatar'}));
  await assertFails(updateDoc(doc(db,'users/alice'),{displayName:'New Alice'}));
  for (const fields of [{isPremium:false},{subscriptionExpiresAt:999999},{productId:'fake'},{premiumSource:'promo'}])
    await assertFails(updateDoc(doc(db,'users/alice'),fields));
  await assertFails(setDoc(doc(db,'users/new-user'),{isPremium:true}));
});
test('premium grant collections are server-only writes and owner-only reads', async () => {
  const alice=env.authenticatedContext('alice').firestore(), bob=env.authenticatedContext('bob').firestore();
  await assertSucceeds(getDoc(doc(alice,'premium_grants/alice')));
  await assertFails(getDoc(doc(bob,'premium_grants/alice')));
  await assertFails(setDoc(doc(alice,'premium_grants/alice'),{expiresAt:999999999}));
  await assertFails(setDoc(doc(alice,'users/alice/premium_grants/fake'),{expiresAt:999999999}));
});
test('no authenticated client can edit or inspect promo inventory', async () => {
  const db=env.authenticatedContext('mallory').firestore();
  await assertFails(getDoc(doc(db,'promo_codes/SECRET')));
  await assertFails(updateDoc(doc(db,'promo_codes/SECRET'),{active:true,durationDays:365}));
});
test('leaderboard stats protected while name/avatar edits work', async () => {
  const db=env.authenticatedContext('alice').firestore();
  await assertSucceeds(updateDoc(doc(db,'leaderboard/alice'),{displayName:'Alice'}));
  for (const fields of [{driverScore:100},{xp:9999},{isPro:false},{userId:'bob'}])
    await assertFails(updateDoc(doc(db,'leaderboard/alice'),fields));
});
test('trip storage belongs to owner and metadata identity cannot be forged', async () => {
  const alice=env.authenticatedContext('alice').firestore(), bob=env.authenticatedContext('bob').firestore();
  await assertSucceeds(setDoc(doc(alice,'users/alice/trips/trip'),{id:'trip',userId:'alice'}));
  await assertFails(getDoc(doc(bob,'users/alice/trips/trip')));
  await assertFails(setDoc(doc(alice,'users/alice/trips/trip'),{id:'trip',userId:'bob'}));
});
test('anonymous authenticated clients cannot bypass grant protection', async () => {
  const db=env.authenticatedContext('guest',{firebase:{sign_in_provider:'anonymous'}}).firestore();
  await assertFails(setDoc(doc(db,'users/guest'),{isPremium:true}));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),'leaderboard/alice')));
});

test('social graph permits only secure request transitions and participant reads', async () => {
  const alice=env.authenticatedContext('alice').firestore();
  const bob=env.authenticatedContext('bob').firestore();
  const mallory=env.authenticatedContext('mallory').firestore();
  await assertSucceeds(getDoc(doc(alice,'users/alice/blocks/mallory')));
  await assertFails(getDoc(doc(mallory,'users/alice/blocks/mallory')));
  await assertSucceeds(getDoc(doc(alice,'friendships/alice_bob')));
  await assertSucceeds(getDoc(doc(bob,'friendships/alice_bob')));
  await assertFails(getDoc(doc(mallory,'friendships/alice_bob')));
  await assertFails(updateDoc(doc(bob,'friendships/alice_bob'),{status:'accepted'}));
  await assertSucceeds(updateDoc(doc(alice,'friendships/alice_bob'),{
    status:'accepted',toProfile:{uid:'alice',displayName:'Alice',avatarId:'avatar'}
  }));
  await assertFails(updateDoc(doc(alice,'friendships/alice_bob'),{fromUid:'alice'}));
  await assertSucceeds(deleteDoc(doc(bob,'friendships/alice_bob')));
});

test('sender can create a request but cannot spoof identity, self-add, or bypass a block', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    const db=ctx.firestore();
    await setDoc(doc(db,'users/social-sender'),{displayName:'Social Sender',displayNameLower:'social sender',avatarId:'img1'});
    await setDoc(doc(db,'users/mallory/blocks/social-sender'),{uid:'social-sender'});
  });
  const sender=env.authenticatedContext('social-sender').firestore();
  const valid={
    fromUid:'social-sender',toUid:'alice',participants:['social-sender','alice'],status:'pending',
    fromProfile:{uid:'social-sender',displayName:'Social Sender',avatarId:'img1'},
    toProfile:{uid:'alice',displayName:'Alice',avatarId:'img1'},
    createdAt:new Date(),updatedAt:new Date()
  };
  await assertSucceeds(setDoc(doc(sender,'friendships/alice_social-sender'),valid));
  await assertFails(setDoc(doc(sender,'friendships/spoof'),{
    ...valid,fromProfile:{uid:'social-sender',displayName:'Alice',avatarId:'img1'}
  }));
  await assertFails(setDoc(doc(sender,'friendships/self'),{
    ...valid,toUid:'social-sender',participants:['social-sender','social-sender'],toProfile:{uid:'social-sender',displayName:'Social Sender',avatarId:'img1'}
  }));
  await assertFails(setDoc(doc(sender,'friendships/mallory_social-sender'),{
    ...valid,toUid:'mallory',participants:['social-sender','mallory'],toProfile:{uid:'mallory',displayName:'Mallory',avatarId:'img1'}
  }));
});

test('names require atomic claims, cannot be stolen, and release only on rename', async () => {
  const alice=env.authenticatedContext('alice').firestore();
  const bob=env.authenticatedContext('bob').firestore();
  await assertSucceeds(getDoc(doc(bob,'usernames/alice')));
  // Live friend-search prefix query: bounded (<=20) and signed-in is allowed.
  await assertSucceeds(getDocs(query(collection(bob,'usernames'),orderBy(documentId()),startAt('al'),endAt('al'),limit(20))));
  // The cap is enforced server-side, not just trusted from the client.
  await assertFails(getDocs(query(collection(bob,'usernames'),limit(21))));
  // Signed-out listing is still blocked outright.
  const anon=env.unauthenticatedContext().firestore();
  await assertFails(getDocs(query(collection(anon,'usernames'),limit(20))));
  await assertFails(setDoc(doc(bob,'usernames/alice'),{userId:'bob'}));
  await assertFails(deleteDoc(doc(alice,'usernames/alice')));
  const invalid=writeBatch(bob);
  invalid.set(doc(bob,'usernames/bob'),{userId:'bob'});
  invalid.set(doc(bob,'users/bob'),{displayName:'Bob',displayNameLower:'bob'});
  await assertFails(invalid.commit());
  const rename=writeBatch(alice);
  rename.delete(doc(alice,'usernames/alice'));
  rename.set(doc(alice,'usernames/alice new'),{userId:'alice'});
  rename.update(doc(alice,'users/alice'),{displayName:'Alice New',displayNameLower:'alice new'});
  await assertSucceeds(rename.commit());
  const takeReleased=writeBatch(bob);
  takeReleased.set(doc(bob,'usernames/alice'),{userId:'bob'});
  takeReleased.set(doc(bob,'users/bob'),{displayName:'Alice',displayNameLower:'alice'});
  await assertSucceeds(takeReleased.commit());
  const steal=writeBatch(bob);
  steal.set(doc(bob,'usernames/alice new'),{userId:'bob'});
  steal.update(doc(bob,'users/bob'),{displayName:'Alice New',displayNameLower:'alice new'});
  await assertFails(steal.commit());
});
test('grandfathered duplicates remain reserved until the last owner renames', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    const db=ctx.firestore();
    await setDoc(doc(db,'users/legacy1'),{displayName:'Shared'});
    await setDoc(doc(db,'users/legacy2'),{displayName:'Shared'});
    await setDoc(doc(db,'usernames/shared'),{legacyOwners:['legacy1','legacy2']});
  });
  const one=env.authenticatedContext('legacy1').firestore();
  const two=env.authenticatedContext('legacy2').firestore();
  const newUser=env.authenticatedContext('fresh').firestore();
  await assertSucceeds(updateDoc(doc(one,'users/legacy1'),{avatarId:'new-avatar'}));
  await assertFails(updateDoc(doc(one,'usernames/shared'),{legacyOwners:['legacy1']}));
  await assertFails(setDoc(doc(newUser,'usernames/shared'),{userId:'fresh'}));
  const first=writeBatch(one);
  first.update(doc(one,'usernames/shared'),{legacyOwners:['legacy2']});
  first.set(doc(one,'usernames/new first'),{userId:'legacy1'});
  first.update(doc(one,'users/legacy1'),{displayName:'New First',displayNameLower:'new first'});
  await assertSucceeds(first.commit());
  await assertFails(setDoc(doc(newUser,'usernames/shared'),{userId:'fresh'}));
  const last=writeBatch(two);
  last.delete(doc(two,'usernames/shared'));
  last.set(doc(two,'usernames/new second'),{userId:'legacy2'});
  last.update(doc(two,'users/legacy2'),{displayName:'New Second',displayNameLower:'new second'});
  await assertSucceeds(last.commit());
  const fresh=writeBatch(newUser);
  fresh.set(doc(newUser,'usernames/shared'),{userId:'fresh'});
  fresh.set(doc(newUser,'users/fresh'),{displayName:'Shared',displayNameLower:'shared'});
  await assertSucceeds(fresh.commit());
});

async function seedPresenceRelationship(ownerUid, friendUid) {
  await env.withSecurityRulesDisabled(async ctx => {
    const db=ctx.firestore();
    await setDoc(doc(db,`users/${ownerUid}`),{displayName:'Owner',displayNameLower:ownerUid,avatarId:'img1'});
    await setDoc(doc(db,`users/${friendUid}`),{displayName:'Friend',displayNameLower:friendUid,avatarId:'img1'});
    const pair=[ownerUid,friendUid].sort().join('_');
    await setDoc(doc(db,`friendships/${pair}`),{
      fromUid:ownerUid,toUid:friendUid,participants:[ownerUid,friendUid],status:'accepted',
      fromProfile:{uid:ownerUid,displayName:'Owner',avatarId:'img1'},
      toProfile:{uid:friendUid,displayName:'Friend',avatarId:'img1'}
    });
  });
}

function validPresence(uid, visibleTo=[]) {
  return {
    uid,latitude:31.5204,longitude:74.3587,heading:90,speedKmh:45,
    visibleTo,updatedAt:serverTimestamp()
  };
}

test('presence owner can write valid data and another user cannot write it', async () => {
  await seedPresenceRelationship('presence-owner','presence-friend');
  const owner=env.authenticatedContext('presence-owner').firestore();
  const friend=env.authenticatedContext('presence-friend').firestore();
  await assertSucceeds(setDoc(doc(owner,'live_presence/presence-owner'),validPresence('presence-owner',['presence-friend'])));
  await assertFails(setDoc(doc(friend,'live_presence/presence-owner'),validPresence('presence-owner',['presence-friend'])));
});

test('presence rejects invalid coordinates, speed, timestamp, and oversized visibility', async () => {
  const owner=env.authenticatedContext('presence-owner').firestore();
  const ref=doc(owner,'live_presence/presence-owner');
  await assertFails(setDoc(ref,{...validPresence('presence-owner'),latitude:90.1}));
  await assertFails(setDoc(ref,{...validPresence('presence-owner'),longitude:-180.1}));
  await assertFails(setDoc(ref,{...validPresence('presence-owner'),speedKmh:-1}));
  await assertFails(setDoc(ref,{...validPresence('presence-owner'),speedKmh:501}));
  await assertFails(setDoc(ref,{...validPresence('presence-owner'),updatedAt:new Date()}));
  await assertFails(setDoc(ref,{...validPresence('presence-owner'),visibleTo:Array.from({length:101},(_,i)=>`user-${i}`)}));
});

test('accepted friend can read presence but arbitrary visibleTo cannot grant access', async () => {
  const owner=env.authenticatedContext('presence-owner').firestore();
  const friend=env.authenticatedContext('presence-friend').firestore();
  const outsider=env.authenticatedContext('presence-outsider').firestore();
  await assertSucceeds(setDoc(doc(owner,'live_presence/presence-owner'),validPresence('presence-owner',['presence-friend','presence-outsider'])));
  await assertSucceeds(getDoc(doc(friend,'live_presence/presence-owner')));
  await assertFails(getDocs(query(collection(friend,'live_presence'),where('visibleTo','array-contains','presence-friend'))));
  await assertFails(getDoc(doc(outsider,'live_presence/presence-owner')));
});

test('removed friend cannot read stale presence even if visibleTo still contains them', async () => {
  const owner=env.authenticatedContext('presence-owner').firestore();
  const friend=env.authenticatedContext('presence-friend').firestore();
  const pair='presence-friend_presence-owner';
  await assertSucceeds(setDoc(doc(owner,'live_presence/presence-owner'),validPresence('presence-owner',['presence-friend'])));
  await assertSucceeds(getDoc(doc(friend,'live_presence/presence-owner')));
  await assertSucceeds(deleteDoc(doc(owner,`friendships/${pair}`)));
  await assertFails(getDoc(doc(friend,'live_presence/presence-owner')));
});

test('a block immediately revokes presence access', async () => {
  await seedPresenceRelationship('blocked-owner','blocking-friend');
  const owner=env.authenticatedContext('blocked-owner').firestore();
  const friend=env.authenticatedContext('blocking-friend').firestore();
  await assertSucceeds(setDoc(doc(owner,'live_presence/blocked-owner'),validPresence('blocked-owner',['blocking-friend'])));
  await assertSucceeds(getDoc(doc(friend,'live_presence/blocked-owner')));
  await assertSucceeds(setDoc(doc(friend,'users/blocking-friend/blocks/blocked-owner'),{uid:'blocked-owner',createdAt:serverTimestamp()}));
  await assertFails(getDoc(doc(friend,'live_presence/blocked-owner')));
});

test('Drive Together reads are participant-only and all client writes are rejected', async () => {
  await env.withSecurityRulesDisabled(async ctx => {
    const db=ctx.firestore();
    await setDoc(doc(db,'driveTogetherSessions/rule-session'),{
      id:'rule-session',hostUserId:'drive-rule-a',status:'lobby',
      participantIds:['drive-rule-a','drive-rule-b'],allowLateJoin:true,
      createdAt:new Date(),startedAt:null,endedAt:null,
    });
    await setDoc(doc(db,'driveTogetherSessions/rule-session/participants/drive-rule-a'),{
      userId:'drive-rule-a',state:'ready',tripId:null,
    });
    await setDoc(doc(db,'driveTogetherSessions/rule-session/participants/drive-rule-b'),{
      userId:'drive-rule-b',state:'invited',tripId:null,
    });
  });
  const member=env.authenticatedContext('drive-rule-a').firestore();
  const otherMember=env.authenticatedContext('drive-rule-b').firestore();
  const outsider=env.authenticatedContext('drive-rule-outsider').firestore();
  await assertSucceeds(getDoc(doc(member,'driveTogetherSessions/rule-session')));
  await assertSucceeds(getDoc(doc(otherMember,'driveTogetherSessions/rule-session')));
  await assertFails(getDoc(doc(outsider,'driveTogetherSessions/rule-session')));
  await assertSucceeds(getDocs(query(collection(member,'driveTogetherSessions'),where('participantIds','array-contains','drive-rule-a'))));
  await assertFails(getDocs(collection(outsider,'driveTogetherSessions')));
  await assertSucceeds(getDocs(collection(member,'driveTogetherSessions/rule-session/participants')));
  await assertFails(getDocs(collection(outsider,'driveTogetherSessions/rule-session/participants')));
  await assertFails(updateDoc(doc(member,'driveTogetherSessions/rule-session'),{status:'active'}));
  await assertFails(updateDoc(doc(member,'driveTogetherSessions/rule-session/participants/drive-rule-b'),{state:'ready'}));
  await assertFails(updateDoc(doc(member,'driveTogetherSessions/rule-session/participants/drive-rule-a'),{state:'driving'}));
  await assertFails(setDoc(doc(outsider,'driveTogetherSessions/forged'),{participantIds:['drive-rule-outsider']}));
});
test('reports are write-only: a reporter can file one but nobody can read, edit, or delete it', async () => {
  const reporter=env.authenticatedContext('alice').firestore();
  const outsider=env.authenticatedContext('mallory').firestore();
  const validReport={reporterUid:'alice',targetUid:'bob',reason:'Spam',createdAt:serverTimestamp()};
  await assertSucceeds(setDoc(doc(collection(reporter,'reports')),validReport));
  await assertSucceeds(setDoc(doc(collection(reporter,'reports')),{...validReport,details:'Extra context'}));
  // Cannot forge the reporter identity, report yourself, omit a reason, or exceed the length caps.
  await assertFails(setDoc(doc(collection(reporter,'reports')),{...validReport,reporterUid:'mallory'}));
  await assertFails(setDoc(doc(collection(reporter,'reports')),{...validReport,targetUid:'alice'}));
  await assertFails(setDoc(doc(collection(reporter,'reports')),{...validReport,reason:''}));
  await assertFails(setDoc(doc(collection(reporter,'reports')),{...validReport,reason:'x'.repeat(41)}));
  await assertFails(setDoc(doc(collection(reporter,'reports')),{...validReport,details:'x'.repeat(501)}));
  await assertFails(setDoc(doc(collection(reporter,'reports')),{...validReport,extra:'field'}));
  await assertFails(setDoc(doc(outsider,'reports/forged'),{...validReport,reporterUid:'alice'}));
  // Nobody — not even the reporter — can read, list, update, or delete a report back.
  const existing=doc(reporter,'reports/existing');
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(),'reports/existing'),{reporterUid:'alice',targetUid:'bob',reason:'Spam',createdAt:serverTimestamp()});
  });
  await assertFails(getDoc(existing));
  await assertFails(getDocs(collection(reporter,'reports')));
  await assertFails(updateDoc(existing,{reason:'Other'}));
  await assertFails(deleteDoc(existing));
});

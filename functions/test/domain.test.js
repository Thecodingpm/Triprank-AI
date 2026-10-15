'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {validTrip, winner, liveUpdate} = require('../domain');
const start = Date.parse('2026-10-05T10:00:00Z');
const room = () => ({host: {userId:'alice', distanceMeters:100, isReady:false},
  opponent:{userId:'bob', distanceMeters:90, isReady:false}, targetDistanceMeters:1000,
  status:'active', countdownStartTime:new Date(start).toISOString(), winnerId:null});
test('outsider cannot change any room operation', () => {
  for (const action of ['ready','telemetry','finish','forfeit','rematch','cancel'])
    assert.throws(() => liveUpdate(room(), 'mallory', action, {}, start+10000));
});
test('caller can update only their own telemetry, ignoring spoofed isHost', () => {
  const update = liveUpdate(room(),'bob','telemetry',{isHost:true, speed:60,distance:120,score:90},start+10000);
  assert.equal(update.host,undefined); assert.equal(update.opponent.userId,'bob');
});
test('rejects impossible distance, invalid speed and early finish', () => {
  assert.throws(() => liveUpdate(room(),'alice','telemetry',{speed:60,distance:10000,score:90},start+10000));
  assert.throws(() => liveUpdate(room(),'alice','telemetry',{speed:Infinity,distance:120,score:90},start+10000));
  assert.throws(() => liveUpdate(room(),'alice','finish',{},start+10000));
});
test('winner and finish time are derived by server, not caller input', () => {
  const s=room(); s.host.distanceMeters=1000;
  const update=liveUpdate(s,'alice','finish',{winnerId:'bob',finishTimeMs:1},start+60000);
  assert.equal(update.winnerId,'alice'); assert.equal(update.host.finishTimeMs,60000);
});
test('opponent cannot cancel lobby or force rematch', () => {
  const s=room(); s.status='waiting';
  assert.throws(() => liveUpdate(s,'bob','cancel',{},start));
  s.status='completed'; assert.throws(() => liveUpdate(s,'bob','rematch',{},start));
});
test('rematch resets state and requires both real drivers to ready again', () => {
  const s=room(); s.status='completed';
  const update=liveUpdate(s,'alice','rematch',{},start);
  assert.equal(update.status,'bothReady'); assert.equal(update.host.isReady,false);
  assert.equal(update.opponent.isReady,false); assert.equal(update.countdownStartTime,null);
});
test('host cannot submit bot identity telemetry; ghost moves by server clock', () => {
  const s=room(); s.opponent.userId='ai_bot_123';
  const update=liveUpdate(s,'alice','telemetry',{speed:60,distance:120,score:90},start+10000);
  assert.equal(update.host.userId,'alice'); assert.equal(update.opponent.distanceMeters,10*55/3.6);
});
test('invalid trip stats cannot enter rankings', () => {
  const t={status:'completed',score:90,durationSeconds:60,distanceMeters:1000,topSpeedKmh:70,averageSpeedKmh:60};
  assert.equal(validTrip(t),true);
  for (const bad of [{score:1000},{distanceMeters:2000000},{durationSeconds:0},{score:NaN},{status:'recording'}])
    assert.equal(validTrip({...t,...bad}),false);
});
test('battle scores and ties resolve deterministically', () => {
  const a={userId:'alice',driverScore:90,smoothness:92}, b={userId:'bob',driverScore:80,smoothness:98};
  assert.equal(winner(a,b),'alice'); b.driverScore=90; assert.equal(winner(a,b),'bob');
  b.smoothness=92; assert.equal(winner(a,b),null);
});
test('server route summary ignores client-supplied ranking numbers', () => {
  const {summarizeRoute}=require('../domain');
  const t=summarizeRoute(JSON.stringify({v:2,poly:'??gE?gE?',ts:[Date.UTC(2026,0,1),10000,10000],spd:[11.1,11.1,11.1],score:999,distanceMeters:999999}));
  assert.ok(t.distanceMeters>220 && t.distanceMeters<224);
  assert.equal(t.durationSeconds,20); assert.equal(t.score,100);
  assert.equal(validTrip(t),true);
});
test('invalid route sample jumps and duplicate/nonpositive timestamps are rejected', () => {
  const {summarizeRoute}=require('../domain');
  const t={v:2,poly:'??gE?gE?',ts:[Date.UTC(2026,0,1),10000,10000],spd:[11,11,11]};
  assert.throws(() => summarizeRoute(JSON.stringify({...t,ts:[t.ts[0],1,1]})));
  assert.throws(() => summarizeRoute(JSON.stringify({...t,ts:[t.ts[0],0,10000]})));
  assert.throws(() => summarizeRoute(JSON.stringify({...t,spd:[11,1000,11]})));
});
test('store mirror accepts only canonical Pro and respects expiry/grace', () => {
  const {storeAccess}=require('../domain');
  assert.equal(storeAccess({entitlements:{other:{expires_date:null}}},start).active,false);
  const pro={product_identifier:'monthly',purchase_date:'2026-01-01',expires_date:new Date(start-1).toISOString()};
  assert.equal(storeAccess({entitlements:{pro}},start).active,false);
  assert.equal(storeAccess({entitlements:{pro:{...pro,grace_period_expires_date:new Date(start+1000).toISOString()}}},start).active,true);
  assert.equal(storeAccess({entitlements:{pro:{...pro,expires_date:null}}},start).lifetime,true);
});

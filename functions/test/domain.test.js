'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {validTrip} = require('../domain');
const start = Date.parse('2026-10-05T10:00:00Z');
test('invalid trip stats cannot enter rankings', () => {
  const t={status:'completed',score:90,durationSeconds:60,distanceMeters:1000,topSpeedKmh:70,averageSpeedKmh:60};
  assert.equal(validTrip(t),true);
  for (const bad of [{score:1000},{distanceMeters:2000000},{durationSeconds:0},{score:NaN},{status:'recording'}])
    assert.equal(validTrip({...t,...bad}),false);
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
test('Play subscription state maps to access/billing-issue per Google\'s subscriptionsv2 lifecycle', () => {
  const {playSubscriptionAccess} = require('../domain');
  const now = Date.parse('2026-10-05T10:00:00Z');
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_ACTIVE', null, now), {hasAccess: true, billingIssue: false});
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_IN_GRACE_PERIOD', now - 1000, now), {hasAccess: true, billingIssue: true});
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_ON_HOLD', null, now), {hasAccess: false, billingIssue: true});
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_CANCELED', now + 1000, now), {hasAccess: true, billingIssue: false});
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_CANCELED', now - 1000, now), {hasAccess: false, billingIssue: false});
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_PAUSED', null, now), {hasAccess: false, billingIssue: false});
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_PENDING', null, now), {hasAccess: false, billingIssue: false});
  assert.deepEqual(playSubscriptionAccess('SUBSCRIPTION_STATE_EXPIRED', null, now), {hasAccess: false, billingIssue: false});
  assert.deepEqual(playSubscriptionAccess('SOMETHING_UNKNOWN', null, now), {hasAccess: false, billingIssue: false});
});
test('extractPlaySubscription reads the first line item and never trusts a missing expiry as active', () => {
  const {extractPlaySubscription} = require('../domain');
  const active = extractPlaySubscription({
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE', latestOrderId: 'GPA.1-2-3',
    lineItems: [{productId: 'trippulse_premium_monthly', expiryTime: '2027-01-01T00:00:00Z',
      autoRenewingPlan: {autoRenewEnabled: true}}],
  });
  assert.equal(active.hasAccess, true);
  assert.equal(active.productId, 'trippulse_premium_monthly');
  assert.equal(active.orderId, 'GPA.1-2-3');
  assert.equal(active.autoRenewing, true);
  assert.equal(active.expiryTimeMillis, Date.parse('2027-01-01T00:00:00Z'));

  const noLineItems = extractPlaySubscription({subscriptionState: 'SUBSCRIPTION_STATE_CANCELED', lineItems: []});
  assert.equal(noLineItems.productId, null);
  assert.equal(noLineItems.expiryTimeMillis, null);
  // CANCELED with no readable expiry must never be treated as still active.
  assert.equal(noLineItems.hasAccess, false);

  const linked = extractPlaySubscription({
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE', linkedPurchaseToken: 'old-token',
    lineItems: [{productId: 'trippulse_premium_yearly', expiryTime: '2027-01-01T00:00:00Z'}],
  });
  assert.equal(linked.linkedPurchaseToken, 'old-token');
});
test('parsePlayRtdn only recognizes subscription notifications', () => {
  const {parsePlayRtdn} = require('../domain');
  assert.deepEqual(parsePlayRtdn({packageName: 'x', subscriptionNotification: {notificationType: 6, purchaseToken: 'tok'}}),
    {purchaseToken: 'tok', notificationType: 6});
  assert.equal(parsePlayRtdn({testNotification: {version: '1.0'}}), null);
  assert.equal(parsePlayRtdn({oneTimeProductNotification: {purchaseToken: 'tok'}}), null);
  assert.equal(parsePlayRtdn({subscriptionNotification: {notificationType: 4}}), null);
  assert.equal(parsePlayRtdn(null), null);
});
test('creator codes accept 4-15 alphanumeric chars, normalized uppercase', () => {
  const {creatorCode}=require('../domain');
  assert.equal(creatorCode('james10'),'JAMES10');
  assert.equal(creatorCode(' Abc1 '),'ABC1');
  for (const bad of ['abc','a'.repeat(16),'has-dash','has space',42,null,undefined])
    assert.throws(() => creatorCode(bad));
});
test('only a non-trial, priced, pro-entitlement purchase/renewal counts as a paid event', () => {
  const {isPaidEntitlementEvent}=require('../domain');
  const base={entitlement_ids:['pro'],type:'INITIAL_PURCHASE',period_type:'NORMAL',price:9.99};
  assert.equal(isPaidEntitlementEvent(base),true);
  assert.equal(isPaidEntitlementEvent({...base,period_type:'TRIAL'}),false);
  assert.equal(isPaidEntitlementEvent({...base,price:0}),false);
  assert.equal(isPaidEntitlementEvent({...base,entitlement_ids:['other']}),false);
  assert.equal(isPaidEntitlementEvent({...base,type:'CANCELLATION'}),false);
  assert.equal(isPaidEntitlementEvent({...base,type:'RENEWAL'}),true);
});
test('refund events are identified only for the pro entitlement', () => {
  const {isRefundEvent}=require('../domain');
  assert.equal(isRefundEvent({type:'REFUND',entitlement_ids:['pro']}),true);
  assert.equal(isRefundEvent({type:'REFUND',entitlement_ids:['other']}),false);
  assert.equal(isRefundEvent({type:'CANCELLATION',entitlement_ids:['pro']}),false);
});
test('commission is 25% of the paid price, rounded to the cent', () => {
  const {referralCommissionUsd}=require('../domain');
  assert.equal(referralCommissionUsd(9.99),2.5);
  assert.equal(referralCommissionUsd(49.99),12.5);
  assert.throws(() => referralCommissionUsd(0));
  assert.throws(() => referralCommissionUsd(-5));
});
test('the $25 bonus fires only on the exact 20th paid user, not before or after', () => {
  const {crossedPaidUserBonusThreshold}=require('../domain');
  assert.equal(crossedPaidUserBonusThreshold(19),false);
  assert.equal(crossedPaidUserBonusThreshold(20),true);
  assert.equal(crossedPaidUserBonusThreshold(21),false);
});

'use strict';
const {test, before, beforeEach} = require('node:test');
const assert = require('node:assert/strict');
const {createHash} = require('node:crypto');
const backend = require('../index');
const {getFirestore} = require('firebase-admin/firestore');
const db = getFirestore();
const request = (uid, data) => ({auth: {uid, token: {firebase: {sign_in_provider: 'google.com'}}}, data});
const hash = (value) => createHash('sha256').update(value).digest('hex');

// Fakes purchases.subscriptionsv2.get: tests seed `responses` by token
// instead of ever calling the real Google Play Developer API.
const responses = new Map();
before(() => {
  backend.__setAndroidPublisherClientForTesting({
    purchases: {
      subscriptionsv2: {
        get: async ({packageName, token}) => {
          assert.equal(packageName, 'com.trippulse.triprank');
          const data = responses.get(token);
          if (!data) { const e = new Error('Purchase token not found'); e.code = 404; throw e; }
          return {data};
        },
      },
    },
  });
});
beforeEach(() => responses.clear());

function activeSubscription(productId, expiryIso) {
  return {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE', latestOrderId: 'GPA.active',
    lineItems: [{productId, expiryTime: expiryIso, autoRenewingPlan: {autoRenewEnabled: true}}],
  };
}

test('trial expiration while Play retries payment keeps access (grace period)', async () => {
  const uid = 'play-trial-grace';
  const token = 'tok-trial-grace';
  responses.set(token, {
    subscriptionState: 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD', latestOrderId: 'GPA.grace',
    lineItems: [{productId: 'trippulse_premium_monthly',
      expiryTime: new Date(Date.now() + 3 * 86400000).toISOString(),
      autoRenewingPlan: {autoRenewEnabled: true}}],
  });
  const result = await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));
  assert.equal(result.state, 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD');
  assert.equal(result.hasAccess, true);
  assert.equal(result.billingIssue, true);
  const doc = (await db.doc(`play_subscriptions/${uid}`).get()).data();
  assert.equal(doc.hasAccess, true);
  assert.equal(doc.billingIssue, true);
  assert.equal((await db.doc(`play_purchase_tokens/${hash(token)}`).get()).data().uid, uid);
});

test('account hold removes access and flags a billing issue', async () => {
  const uid = 'play-on-hold';
  const token = 'tok-on-hold';
  responses.set(token, {subscriptionState: 'SUBSCRIPTION_STATE_ON_HOLD', latestOrderId: 'GPA.hold', lineItems: []});
  const result = await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));
  assert.equal(result.hasAccess, false);
  assert.equal(result.billingIssue, true);
});

test('successful renewal restores active access', async () => {
  const uid = 'play-renewed';
  const token = 'tok-renewed';
  responses.set(token, activeSubscription('trippulse_premium_yearly', new Date(Date.now() + 365 * 86400000).toISOString()));
  const result = await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));
  assert.equal(result.state, 'SUBSCRIPTION_STATE_ACTIVE');
  assert.equal(result.hasAccess, true);
  assert.equal(result.billingIssue, false);
});

test('cancellation keeps access until expiry, then a later check removes it', async () => {
  const uid = 'play-canceled';
  const token = 'tok-canceled';
  responses.set(token, {
    subscriptionState: 'SUBSCRIPTION_STATE_CANCELED', latestOrderId: 'GPA.canceled',
    lineItems: [{productId: 'trippulse_premium_monthly', expiryTime: new Date(Date.now() + 2000).toISOString()}],
  });
  const stillActive = await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));
  assert.equal(stillActive.hasAccess, true);

  responses.set(token, {
    subscriptionState: 'SUBSCRIPTION_STATE_CANCELED', latestOrderId: 'GPA.canceled',
    lineItems: [{productId: 'trippulse_premium_monthly', expiryTime: new Date(Date.now() - 2000).toISOString()}],
  });
  const expired = await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));
  assert.equal(expired.hasAccess, false);
});

test('expiration removes access', async () => {
  const uid = 'play-expired';
  const token = 'tok-expired';
  responses.set(token, {subscriptionState: 'SUBSCRIPTION_STATE_EXPIRED', latestOrderId: 'GPA.expired', lineItems: []});
  const result = await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));
  assert.equal(result.hasAccess, false);
  assert.equal(result.billingIssue, false);
});

test('rejects a missing or malformed purchase token without calling Google', async () => {
  await assert.rejects(() => backend.verifyPlaySubscription.run(request('play-bad', {purchaseToken: 'short'})));
  await assert.rejects(() => backend.verifyPlaySubscription.run(request('play-bad', {})));
  await assert.rejects(() => backend.verifyPlaySubscription.run({data: {purchaseToken: 'tok-renewed'}}));
});

test('RTDN handler re-fetches real state instead of trusting the notification, and is idempotent', async () => {
  const uid = 'play-rtdn-uid';
  const token = 'tok-rtdn-0001';
  // Seed the token->uid mapping the way a prior verifyPlaySubscription call would.
  responses.set(token, activeSubscription('trippulse_premium_monthly', new Date(Date.now() + 86400000).toISOString()));
  await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));

  // Google now reports the subscription went on hold. The notification
  // itself never carries that state — only that *something* changed.
  responses.set(token, {subscriptionState: 'SUBSCRIPTION_STATE_ON_HOLD', latestOrderId: 'GPA.hold2', lineItems: []});
  const payload = {packageName: 'com.trippulse.triprank', subscriptionNotification: {notificationType: 5, purchaseToken: token}};
  await backend.handlePlayRtdnPayload(payload);
  let doc = (await db.doc(`play_subscriptions/${uid}`).get()).data();
  assert.equal(doc.state, 'SUBSCRIPTION_STATE_ON_HOLD');
  assert.equal(doc.hasAccess, false);

  // Redelivery of the exact same notification is a safe no-op.
  await backend.handlePlayRtdnPayload(payload);
  doc = (await db.doc(`play_subscriptions/${uid}`).get()).data();
  assert.equal(doc.state, 'SUBSCRIPTION_STATE_ON_HOLD');
});

test('RTDN for an unknown purchase token is ignored, not crashed on', async () => {
  await backend.handlePlayRtdnPayload({
    packageName: 'com.trippulse.triprank',
    subscriptionNotification: {notificationType: 2, purchaseToken: 'never-seen-before'},
  });
  assert.equal((await db.doc(`play_purchase_tokens/${hash('never-seen-before')}`).get()).exists, false);
});

test('a test-ping and non-subscription notifications are acknowledged without side effects', async () => {
  await backend.handlePlayRtdnPayload({testNotification: {version: '1.0'}});
  await backend.handlePlayRtdnPayload({oneTimeProductNotification: {purchaseToken: 'irrelevant'}});
  // No assertion needed beyond "did not throw" — these must be safe no-ops.
});

test('linkedPurchaseToken (resubscribe/upgrade) registers the old token to the same uid', async () => {
  const uid = 'play-linked';
  const newToken = 'tok-new-0001';
  const oldToken = 'tok-old-0001';
  responses.set(newToken, {
    subscriptionState: 'SUBSCRIPTION_STATE_ACTIVE', latestOrderId: 'GPA.new', linkedPurchaseToken: oldToken,
    lineItems: [{productId: 'trippulse_premium_monthly', expiryTime: new Date(Date.now() + 86400000).toISOString()}],
  });
  await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: newToken}));
  assert.equal((await db.doc(`play_purchase_tokens/${hash(oldToken)}`).get()).data().uid, uid);
});

test('a transient Google API failure never revokes a previously-verified record', async () => {
  const uid = 'play-transient-failure';
  const token = 'tok-transient';
  responses.set(token, activeSubscription('trippulse_premium_monthly', new Date(Date.now() + 86400000).toISOString()));
  await backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token}));
  responses.delete(token); // simulates the next call failing (e.g. transient 5xx)
  await assert.rejects(() => backend.verifyPlaySubscription.run(request(uid, {purchaseToken: token})));
  const doc = (await db.doc(`play_subscriptions/${uid}`).get()).data();
  assert.equal(doc.hasAccess, true); // untouched by the failed re-check
});

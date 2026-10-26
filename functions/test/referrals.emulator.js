'use strict';
const {test, before} = require('node:test');
const assert = require('node:assert/strict');
const backend = require('../index');
const {getFirestore, Timestamp} = require('firebase-admin/firestore');
const db = getFirestore();
const request = (uid, data) => ({auth: {uid, token: {firebase: {sign_in_provider: 'google.com'}}}, data});

// Creator docs are seeded directly (not via exports.addCreator), the same
// way backend.emulator.js seeds promo_codes directly — addCreator calls the
// real Google Sheets API to provision a spreadsheet, which has no place in
// an offline emulator test. Omitting sheetId makes syncCreatorSheet() a
// graceful no-op (see its early `if (!creator.sheetId) return;`), so
// exercising the referral pipeline here never touches Google APIs.
before(async () => {
  await db.doc('creators/JAMES10').set({code: 'JAMES10', name: 'James', payoutEmail: 'james@example.com',
    status: 'active', ownerUid: 'creator-james', signupCount: 0, paidUserCount: 0});
  await db.doc('creators/PAUSED1').set({code: 'PAUSED1', name: 'Paused Creator', payoutEmail: 'paused@example.com',
    status: 'paused', ownerUid: null, signupCount: 0, paidUserCount: 0});
});

test('a valid code applies once and bumps the creator signup count', async () => {
  const result = await backend.applyCreatorCode.run(request('ref-user-a', {code: 'james10'}));
  assert.equal(result.applied, true);
  const referral = (await db.doc('user_referrals/ref-user-a').get()).data();
  assert.equal(referral.creatorId, 'JAMES10');
  assert.equal(referral.firstPaymentRecorded, false);
  assert.equal((await db.doc('creators/JAMES10').get()).data().signupCount, 1);
});

test('a second code application by the same user is rejected', async () => {
  await assert.rejects(() => backend.applyCreatorCode.run(request('ref-user-a', {code: 'james10'})));
});

test('unknown and paused codes are rejected', async () => {
  await assert.rejects(() => backend.applyCreatorCode.run(request('ref-user-b', {code: 'NOPE123'})));
  await assert.rejects(() => backend.applyCreatorCode.run(request('ref-user-b', {code: 'PAUSED1'})));
});

test('a creator cannot apply their own code', async () => {
  await assert.rejects(() => backend.applyCreatorCode.run(request('creator-james', {code: 'JAMES10'})));
});

test('a code cannot be applied once the account already shows active store access', async () => {
  await db.doc('store_access/ref-user-c').set({active: true});
  await assert.rejects(() => backend.applyCreatorCode.run(request('ref-user-c', {code: 'james10'})));
});

test('a trial-start webhook event creates no commission', async () => {
  await backend.applyCreatorCode.run(request('ref-user-trial', {code: 'james10'}));
  await backend.handleReferralEvent({id: 'evt-trial-1', app_user_id: 'ref-user-trial', type: 'INITIAL_PURCHASE',
    period_type: 'TRIAL', entitlement_ids: ['pro'], price: 0});
  const referral = (await db.doc('user_referrals/ref-user-trial').get()).data();
  assert.equal(referral.firstPaymentRecorded, false);
});

test('a real purchase creates a pending 25% commission and increments paidUserCount, exactly once even if redelivered', async () => {
  await backend.applyCreatorCode.run(request('ref-user-paid', {code: 'james10'}));
  const before = (await db.doc('creators/JAMES10').get()).data().paidUserCount;
  const event = {id: 'evt-paid-1', app_user_id: 'ref-user-paid', type: 'INITIAL_PURCHASE',
    period_type: 'NORMAL', entitlement_ids: ['pro'], price: 9.99, transaction_id: 'txn-1'};
  await backend.handleReferralEvent(event);
  await backend.handleReferralEvent(event); // redelivery — must be a no-op

  const commission = (await db.doc('commissions/evt-paid-1').get()).data();
  assert.equal(commission.amountUsd, 2.5);
  assert.equal(commission.status, 'pending');
  assert.equal(commission.creatorId, 'JAMES10');
  const referral = (await db.doc('user_referrals/ref-user-paid').get()).data();
  assert.equal(referral.firstPaymentRecorded, true);
  const creator = (await db.doc('creators/JAMES10').get()).data();
  assert.equal(creator.paidUserCount, before + 1);
});

test('a refund inside the 7-day hold cancels the commission; the renewal event itself never creates a second one', async () => {
  await backend.applyCreatorCode.run(request('ref-user-refund', {code: 'james10'}));
  await backend.handleReferralEvent({id: 'evt-refund-purchase', app_user_id: 'ref-user-refund',
    type: 'INITIAL_PURCHASE', period_type: 'NORMAL', entitlement_ids: ['pro'], price: 9.99, transaction_id: 'txn-2'});
  await backend.handleReferralEvent({id: 'evt-refund-renewal', app_user_id: 'ref-user-refund',
    type: 'RENEWAL', period_type: 'NORMAL', entitlement_ids: ['pro'], price: 9.99, transaction_id: 'txn-2b'});
  assert.equal((await db.doc('commissions/evt-refund-renewal').get()).exists, false);

  await backend.handleReferralEvent({id: 'evt-refund-1', app_user_id: 'ref-user-refund',
    type: 'REFUND', entitlement_ids: ['pro']});
  const commission = (await db.doc('commissions/evt-refund-purchase').get()).data();
  assert.equal(commission.status, 'cancelled');
});

test('the 20th paid referred user triggers a one-time $25 bonus commission', async () => {
  await db.doc('creators/BONUS20').set({code: 'BONUS20', name: 'Bonus Creator', payoutEmail: 'bonus@example.com',
    status: 'active', ownerUid: null, signupCount: 0, paidUserCount: 19});
  await backend.applyCreatorCode.run(request('ref-user-20th', {code: 'BONUS20'}));
  await backend.handleReferralEvent({id: 'evt-bonus-1', app_user_id: 'ref-user-20th', type: 'INITIAL_PURCHASE',
    period_type: 'NORMAL', entitlement_ids: ['pro'], price: 9.99, transaction_id: 'txn-bonus'});
  const bonus = (await db.doc('commissions/BONUS20_bonus20').get()).data();
  assert.equal(bonus.amountUsd, 25);
  assert.equal(bonus.status, 'pending');
  assert.equal((await db.doc('creators/BONUS20').get()).data().paidUserCount, 20);
});

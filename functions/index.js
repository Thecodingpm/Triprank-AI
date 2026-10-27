'use strict';
const {initializeApp} = require('firebase-admin/app');
const {getFirestore, Timestamp, FieldValue} = require('firebase-admin/firestore');
const {getMessaging} = require('firebase-admin/messaging');
const {onCall, onRequest, HttpsError} = require('firebase-functions/v2/https');
const {onSchedule} = require('firebase-functions/v2/scheduler');
const {getStorage} = require('firebase-admin/storage');
const {onDocumentWritten, onDocumentCreated} = require('firebase-functions/v2/firestore');
const {onMessagePublished} = require('firebase-functions/v2/pubsub');
const {defineString, defineSecret} = require('firebase-functions/params');
const {createHash} = require('node:crypto');
const {number, validTrip, summarizeRoute, storeAccess,
  creatorCode, isPaidEntitlementEvent, isRefundEvent, referralCommissionUsd,
  crossedPaidUserBonusThreshold, extractPlaySubscription, parsePlayRtdn} = require('./domain');
initializeApp();
const db = getFirestore();
const revenueCatPublicKey = defineString('REVENUECAT_PUBLIC_API_KEY', {default: 'goog_wuyvwymEOhOTFONyunBgBVKZacq'});
const revenueCatWebhookToken = defineSecret('REVENUECAT_WEBHOOK_TOKEN');
const playServiceAccountKey = defineSecret('PLAY_SERVICE_ACCOUNT_KEY');
const PLAY_PACKAGE_NAME = 'com.trippulse.triprank';
const oauthClientId = defineSecret('OAUTH_CLIENT_ID');
const oauthClientSecret = defineSecret('OAUTH_CLIENT_SECRET');
const oauthRefreshToken = defineSecret('OAUTH_REFRESH_TOKEN');
const sheetsSecrets = [oauthClientId, oauthClientSecret, oauthRefreshToken];
const referralAdminEmail = defineString('REFERRAL_ADMIN_EMAIL', {default: ''});
const options = {region: 'us-central1', maxInstances: 10};
const callable = (handler, extraOptions) => onCall({...options, ...extraOptions}, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in first.');
  try { return await handler(request.auth.uid, request.data || {}, request.auth.token); }
  catch (e) {
    if (e instanceof HttpsError) throw e;
    throw new HttpsError('failed-precondition', e.message || 'Request failed.');
  }
});
function requireAdmin(token) {
  const admin = referralAdminEmail.value();
  if (!admin || token.email !== admin) throw new HttpsError('permission-denied', 'Admin only.');
}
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

// ── Google Play subscription verification (server is the source of truth) ─
// RevenueCat's SDK brokers every purchase (unchanged, see revenue_cat_service
// .dart) but never exposes the raw Google Play purchase token to the app —
// checked directly against its public API/webhook docs and the installed
// purchases_flutter source, neither has one. The app reads the token
// straight from Android's Play Billing Library via a small read-only native
// bridge (PlayPurchaseTokenBridge) and sends it here so the backend, not the
// phone, can ask Google directly what state the subscription is actually in.

let _androidPublisher = null;
function androidPublisherApi() {
  if (!_androidPublisher) {
    const {google} = require('googleapis');
    const auth = new google.auth.GoogleAuth({
      credentials: JSON.parse(playServiceAccountKey.value()),
      scopes: ['https://www.googleapis.com/auth/androidpublisher'],
    });
    _androidPublisher = google.androidpublisher({version: 'v3', auth});
  }
  return _androidPublisher;
}
// Tests inject a fake androidpublisher client here instead of calling Google.
exports.__setAndroidPublisherClientForTesting = (client) => { _androidPublisher = client; };

// Fetches the current Google Play state for a purchase token and makes it
// this user's server-verified record (play_subscriptions/{uid}, mirrored by
// PremiumService — see premium_service.dart). Called by both the
// verifyPlaySubscription callable and the RTDN handler below, so a client
// check and a Play push notification go through the exact same path. Never
// throws on a Play API failure: logging and returning keeps a transient
// Google outage, or a redelivered notification for an already-expired test
// token, from ever revoking access that was fine a moment ago.
async function verifyAndPersistPlaySubscription(uid, purchaseToken, notificationType) {
  const tokenHash = hash(purchaseToken);
  let response;
  try {
    const result = await androidPublisherApi().purchases.subscriptionsv2.get({
      packageName: PLAY_PACKAGE_NAME, token: purchaseToken,
    });
    response = result.data;
  } catch (e) {
    console.error('[playSubscriptions] subscriptionsv2.get failed', {
      uid, tokenHash: tokenHash.slice(0, 16), notificationType: notificationType ?? null, error: e.message,
    });
    return null;
  }
  const record = extractPlaySubscription(response);
  console.log('[playSubscriptions] verified', {
    uid, tokenHash: tokenHash.slice(0, 16), state: record.state, orderId: record.orderId,
    expiryTimeMillis: record.expiryTimeMillis, notificationType: notificationType ?? null,
  });
  const updatedAt = FieldValue.serverTimestamp();
  const batch = db.batch();
  batch.set(db.doc(`play_purchase_tokens/${tokenHash}`), {uid, updatedAt});
  if (record.linkedPurchaseToken) {
    // Registers the superseded token too, so a stale/redelivered notification
    // for it still resolves to this uid instead of being silently dropped.
    batch.set(db.doc(`play_purchase_tokens/${hash(record.linkedPurchaseToken)}`), {uid, updatedAt});
  }
  batch.set(db.doc(`play_subscriptions_private/${uid}`), {
    purchaseToken, linkedPurchaseToken: record.linkedPurchaseToken, orderId: record.orderId,
    packageName: PLAY_PACKAGE_NAME, lastNotificationType: notificationType ?? null, updatedAt,
  });
  batch.set(db.doc(`play_subscriptions/${uid}`), {
    state: record.state, hasAccess: record.hasAccess, billingIssue: record.billingIssue,
    productId: record.productId, expiryTimeMillis: record.expiryTimeMillis,
    autoRenewing: record.autoRenewing, updatedAt,
  });
  await batch.commit();
  return record;
}
exports.verifyAndPersistPlaySubscription = verifyAndPersistPlaySubscription;

// The client calls this right after a purchase/restore and again on every
// app resume (see PremiumService._verifyPlaySubscriptionIfNeeded). Read-only
// from the caller's point of view: the token only lets us ask Google for
// *that* subscription's current state — the client cannot supply an access
// flag, a uid, or an expiry directly.
exports.verifyPlaySubscription = callable(async (uid, input) => {
  const token = input.purchaseToken;
  if (typeof token !== 'string' || token.length < 10 || token.length > 4096) {
    throw new HttpsError('invalid-argument', 'A valid purchase token is required.');
  }
  const record = await verifyAndPersistPlaySubscription(uid, token, null);
  if (!record) throw new HttpsError('unavailable', 'Could not verify this subscription right now.');
  return {state: record.state, hasAccess: record.hasAccess, billingIssue: record.billingIssue};
}, {secrets: [playServiceAccountKey]});

// Core RTDN handling, exposed separately so tests can drive it directly
// instead of simulating a raw Pub/Sub CloudEvent (same pattern as
// handleReferralEvent/revenueCatWebhook below). Always re-fetches the real
// state with subscriptionsv2.get — a notification only means "something
// changed," never what it changed to. Idempotent: redelivery just re-fetches
// and re-writes the same current state, never double-applies anything.
async function handlePlayRtdnPayload(payload) {
  if (payload && payload.testNotification) {
    console.log('[playSubscriptions] test notification received', payload.testNotification);
    return;
  }
  const notification = parsePlayRtdn(payload);
  if (!notification) {
    console.log('[playSubscriptions] ignoring non-subscription RTDN payload');
    return;
  }
  const tokenHash = hash(notification.purchaseToken);
  const mapping = await db.doc(`play_purchase_tokens/${tokenHash}`).get();
  const uid = mapping.data()?.uid;
  if (!uid) {
    // Only tokens the app has already submitted via verifyPlaySubscription
    // are known here. An RTDN for a token we've never seen can't be
    // attributed to anyone — log it and stop; there's nothing to revoke.
    console.warn('[playSubscriptions] unknown purchase token, no uid on file', {
      tokenHash: tokenHash.slice(0, 16), notificationType: notification.notificationType,
    });
    return;
  }
  await verifyAndPersistPlaySubscription(uid, notification.purchaseToken, notification.notificationType);
}
exports.handlePlayRtdnPayload = handlePlayRtdnPayload;

// Google Play Real-time Developer Notifications. The Pub/Sub topic is
// configured once in Play Console (Monetization setup → Real-time developer
// notifications) — see docs/google-play-subscriptions.md. RevenueCat may
// already have its own push subscription on that same topic; a Pub/Sub topic
// fans out to any number of subscriptions, and this trigger creates its own,
// so neither consumer interferes with the other.
exports.playSubscriptionNotifications = onMessagePublished({
  topic: 'play-store-subscriptions', region: 'us-central1', maxInstances: 10,
  secrets: [playServiceAccountKey],
}, async (event) => {
  let payload;
  try { payload = event.data.message.json; }
  catch (e) { console.error('[playSubscriptions] could not decode RTDN payload', e.message); return; }
  await handlePlayRtdnPayload(payload);
});

// ── Creator referral codes, commissions and creator Google Sheets ──────────
// Subscriptions go entirely through RevenueCat (see RealLocationPlatform/
// revenue_cat_service.dart client-side), whose appUserID is already the
// Firebase uid (Purchases.logIn(uid)). Purchase/renewal/refund events arrive
// here via a RevenueCat webhook, not raw Google Play RTDN — RevenueCat is
// already the subscription source of truth, so this avoids a second,
// potentially conflicting pipeline.

let _sheetsClient = null;
let _driveClient = null;
// Sheets/Drive access runs as the admin's own Google account (OAuth2 with
// a long-lived refresh token obtained once via a manual consent flow), not
// a service account. Service accounts get zero personal Drive storage on a
// non-Workspace project — any file they try to create or own fails with
// storageQuotaExceeded, even inside a folder they don't own. Running as a
// real account with normal storage sidesteps that entirely.
function sheetsApi() {
  if (!_sheetsClient) {
    const {google} = require('googleapis');
    const auth = new google.auth.OAuth2(
      oauthClientId.value(),
      oauthClientSecret.value(),
    );
    auth.setCredentials({refresh_token: oauthRefreshToken.value()});
    _sheetsClient = google.sheets({version: 'v4', auth});
    _driveClient = google.drive({version: 'v3', auth});
  }
  return {sheets: _sheetsClient, drive: _driveClient};
}

// A single Drive folder (created by the admin, in their own Drive) holding
// every creator's sheet, so there's one place to browse all of them instead
// of hunting through individually-created files. Its id is set once in
// Firestore and just read here.
async function creatorsFolderId() {
  const configDoc = await db.doc('app_config/referral_program').get();
  const folderId = configDoc.data()?.driveFolderId;
  if (!folderId) {
    throw new Error(
      'No Drive folder configured for creator sheets — set its id at ' +
      'app_config/referral_program.driveFolderId.',
    );
  }
  return folderId;
}

async function createCreatorSpreadsheet(creatorName, creatorCodeValue, payoutEmail) {
  const {sheets, drive} = sheetsApi();
  const folderId = await creatorsFolderId();

  // Created via the Drive API (not Sheets API's spreadsheets.create) so the
  // parent folder can be set in the same call — see creatorsFolderId above
  // for why that matters.
  const created = await drive.files.create({
    requestBody: {
      name: `${creatorName} (${creatorCodeValue}) — TripRank Creator`,
      mimeType: 'application/vnd.google-apps.spreadsheet',
      parents: [folderId],
    },
    fields: 'id',
  });
  const sheetId = created.data.id;

  // Drive API creation yields a blank spreadsheet with a default "Sheet1" —
  // rename it and set the frozen header rows syncCreatorSheet relies on.
  const sheetMeta = await sheets.spreadsheets.get({spreadsheetId: sheetId, fields: 'sheets.properties'});
  const firstSheetId = sheetMeta.data.sheets[0].properties.sheetId;
  await sheets.spreadsheets.batchUpdate({
    spreadsheetId: sheetId,
    requestBody: {requests: [{updateSheetProperties: {
      properties: {sheetId: firstSheetId, title: 'Summary', gridProperties: {frozenRowCount: 12}},
      fields: 'title,gridProperties.frozenRowCount',
    }}]},
  });

  await drive.permissions.create({
    fileId: sheetId,
    requestBody: {type: 'user', role: 'reader', emailAddress: payoutEmail},
    sendNotificationEmail: true,
  });
  return sheetId;
}

// Pushes a creator's summary + anonymized per-user rows + payout history
// into their Google Sheet. Called after every referral event and once a day
// by dailyReferralMaintenance. Never throws into the caller's transaction —
// callers wrap this in .catch() since a Sheet-sync hiccup must never lose
// or corrupt the underlying Firestore state.
async function syncCreatorSheet(creatorId) {
  const creatorSnap = await db.doc(`creators/${creatorId}`).get();
  if (!creatorSnap.exists) return;
  const creator = creatorSnap.data();
  if (!creator.sheetId) return;

  const [referralsSnap, commissionsSnap, payoutsSnap] = await Promise.all([
    db.collection('user_referrals').where('creatorId', '==', creatorId).get(),
    db.collection('commissions').where('creatorId', '==', creatorId).get(),
    db.collection('payouts').where('creatorId', '==', creatorId).orderBy('paidAt', 'desc').get(),
  ]);

  const commissionsByUid = new Map();
  let bonusDoc = null;
  let totalEarned = 0;
  for (const doc of commissionsSnap.docs) {
    const c = doc.data();
    if (c.type === 'bonus') { bonusDoc = c; continue; }
    if (c.uid) commissionsByUid.set(c.uid, c);
    if (c.status === 'payable' || c.status === 'paid') totalEarned += c.amountUsd;
  }
  if (bonusDoc && (bonusDoc.status === 'payable' || bonusDoc.status === 'paid')) totalEarned += bonusDoc.amountUsd;

  let totalPaid = 0;
  const payoutRows = payoutsSnap.docs.map((doc) => {
    const p = doc.data();
    totalPaid += p.amountUsd;
    const date = p.paidAt ? new Date(p.paidAt.toMillis()).toISOString().slice(0, 10) : '';
    return [date, `$${p.amountUsd.toFixed(2)}`, p.method || '', p.reference || ''];
  });
  const balance = totalEarned - totalPaid;

  const referrals = referralsSnap.docs
    .map((d) => d.data())
    .sort((a, b) => (a.appliedAt?.toMillis() || 0) - (b.appliedAt?.toMillis() || 0));
  let paidUserCount = 0;
  const userRows = referrals.map((r, i) => {
    const c = commissionsByUid.get(r.uid);
    let statusLabel = 'Free trial';
    let earned = 0;
    let orderRef = '';
    if (c) {
      orderRef = String(c.orderId || '').slice(-4);
      if (c.status === 'cancelled') statusLabel = 'Refunded';
      else { statusLabel = 'Paid'; earned = c.amountUsd; paidUserCount++; }
    }
    const date = r.appliedAt ? new Date(r.appliedAt.toMillis()).toISOString().slice(0, 10) : '';
    return [`User #${1000 + i + 1}`, statusLabel, date, `$${earned.toFixed(2)}`, orderRef];
  });

  const bonusLine = bonusDoc
    ? `$25 bonus: ${bonusDoc.status === 'paid' ? 'paid' : bonusDoc.status === 'payable' ? 'ready to pay' : 'pending (7-day hold)'}`
    : `Bonus progress: ${paidUserCount} / 20 paid users`;

  const summary = [
    ['TripRank Creator Dashboard', ''],
    ['Creator', creator.name],
    ['Code', creatorId],
    ['Total sign-ups', String(referrals.length)],
    ['Paid users', String(paidUserCount)],
    ['Total earned', `$${totalEarned.toFixed(2)}`],
    ['Paid out', `$${totalPaid.toFixed(2)}`],
    ['Current balance', `$${balance.toFixed(2)}`],
    ['Bonus', bonusLine],
    ['Last updated', new Date().toISOString()],
    [],
    ['User', 'Status', 'Date joined', 'Earned', 'Order ref'],
  ];
  const payoutHeader = [[], ['PAYOUT HISTORY'], ['Date', 'Amount', 'Method', 'Reference']];

  const {sheets} = sheetsApi();
  await sheets.spreadsheets.values.clear({spreadsheetId: creator.sheetId, range: 'Summary'});
  await sheets.spreadsheets.values.update({
    spreadsheetId: creator.sheetId, range: 'Summary!A1', valueInputOption: 'RAW',
    requestBody: {values: [...summary, ...userRows, ...payoutHeader, ...payoutRows]},
  });
}

// Idempotent per RevenueCat event id — a redelivered webhook is always a
// guaranteed no-op, never a double-count.
async function handleReferralEvent(event) {
  const eventRef = db.doc(`referral_events/${event.id}`);
  const uid = event.app_user_id;
  const referralRef = db.doc(`user_referrals/${uid}`);
  let creatorIdForSync = null;

  await db.runTransaction(async (tx) => {
    const seen = await tx.get(eventRef);
    if (seen.exists) return;
    const referral = await tx.get(referralRef);
    if (!referral.exists) {
      // Not a referred user — record the event id so redelivery is still a
      // guaranteed no-op, nothing else to do.
      tx.create(eventRef, {uid, type: event.type, periodType: event.period_type || null,
        creatorId: null, processedAt: FieldValue.serverTimestamp()});
      return;
    }
    const referralData = referral.data();
    const creatorId = referralData.creatorId;
    const creatorRef = db.doc(`creators/${creatorId}`);
    creatorIdForSync = creatorId;

    const paid = isPaidEntitlementEvent(event) && !referralData.firstPaymentRecorded;
    const refund = !paid && isRefundEvent(event) && Boolean(referralData.firstPaymentEventId);

    // All reads for either branch, gathered before any writes (Firestore
    // transactions require every read to happen before the first write).
    const creatorSnap = paid ? await tx.get(creatorRef) : null;
    const existingCommissionSnap = refund
      ? await tx.get(db.doc(`commissions/${referralData.firstPaymentEventId}`))
      : null;

    if (paid) {
      const priceUsd = Number(event.price);
      const commissionUsd = referralCommissionUsd(priceUsd);
      const payableAfter = Timestamp.fromMillis(Date.now() + 7 * 86400000);
      tx.set(db.doc(`commissions/${event.id}`), {
        creatorId, uid, orderId: event.transaction_id || event.id, type: 'referral',
        amountUsd: commissionUsd, status: 'pending', payableAfter,
        createdAt: FieldValue.serverTimestamp(),
      });
      tx.update(referralRef, {firstPaymentRecorded: true, firstPaymentEventId: event.id});
      const paidUserCount = (creatorSnap?.data()?.paidUserCount || 0) + 1;
      tx.update(creatorRef, {paidUserCount: FieldValue.increment(1)});
      if (crossedPaidUserBonusThreshold(paidUserCount)) {
        tx.set(db.doc(`commissions/${creatorId}_bonus20`), {
          creatorId, uid: null, orderId: 'bonus_20_paid_users', type: 'bonus',
          amountUsd: 25, status: 'pending', payableAfter, createdAt: FieldValue.serverTimestamp(),
        }, {merge: true});
      }
    } else if (refund && existingCommissionSnap?.exists) {
      const c = existingCommissionSnap.data();
      if (c.status === 'pending' && c.payableAfter.toMillis() > Date.now()) {
        tx.update(existingCommissionSnap.ref, {status: 'cancelled',
          cancelledAt: FieldValue.serverTimestamp(), cancelReason: 'refund'});
      }
    }
    tx.create(eventRef, {uid, creatorId, type: event.type, periodType: event.period_type || null,
      processedAt: FieldValue.serverTimestamp()});
  });

  if (creatorIdForSync) {
    await syncCreatorSheet(creatorIdForSync).catch((e) => console.error('[syncCreatorSheet]', creatorIdForSync, e));
  }
}
// Exposed so emulator tests can drive the webhook's core logic directly
// instead of simulating a raw HTTP request to exports.revenueCatWebhook.
exports.handleReferralEvent = handleReferralEvent;

// RevenueCat posts here directly (configured in the RevenueCat dashboard —
// not a Google Play / Pub/Sub endpoint). Verify the exact webhook payload
// field names (event.id, app_user_id, type, period_type, price,
// entitlement_ids, transaction_id) against RevenueCat's current webhook
// reference when wiring up the dashboard — these are stable, well-
// documented fields, but confirm before relying on them in production.
exports.revenueCatWebhook = onRequest({region: 'us-central1', maxInstances: 10,
  secrets: [revenueCatWebhookToken, ...sheetsSecrets]}, async (req, res) => {
  if (req.get('Authorization') !== `Bearer ${revenueCatWebhookToken.value()}`) {
    res.status(401).send('Unauthorized');
    return;
  }
  const event = req.body?.event;
  if (!event?.id || !event?.app_user_id) {
    res.status(400).send('Bad payload');
    return;
  }
  try {
    await handleReferralEvent(event);
    res.status(200).send('ok');
  } catch (e) {
    console.error('[revenueCatWebhook] processing error, RevenueCat will retry:', e);
    res.status(500).send('retry');
  }
});

exports.applyCreatorCode = callable(async (uid, input) => {
  const normalized = creatorCode(input.code);
  const referralRef = db.doc(`user_referrals/${uid}`);
  return db.runTransaction(async (tx) => {
    const [existing, creatorSnap, access] = await Promise.all([
      tx.get(referralRef),
      tx.get(db.doc(`creators/${normalized}`)),
      tx.get(db.doc(`store_access/${uid}`)),
    ]);
    if (existing.exists) throw new Error('You already have a referral code applied.');
    if (!creatorSnap.exists || creatorSnap.data().status !== 'active') throw new Error('That code is invalid.');
    if (creatorSnap.data().ownerUid === uid) throw new Error('You cannot use your own code.');
    // Reasonable proxy for "hasn't purchased yet": current active entitlement.
    if (access.exists && access.data().active) {
      throw new Error('Referral codes must be applied before your first purchase.');
    }
    tx.set(referralRef, {
      uid, creatorId: normalized, appliedAt: FieldValue.serverTimestamp(),
      firstPaymentRecorded: false,
    });
    tx.update(creatorSnap.ref, {signupCount: FieldValue.increment(1)});
    return {applied: true};
  });
});

exports.addCreator = callable(async (uid, input, token) => {
  requireAdmin(token);
  const normalized = creatorCode(input.code);
  const name = String(input.name || '').trim().slice(0, 80);
  const payoutEmail = String(input.payoutEmail || '').trim();
  if (!name) throw new Error('Name is required.');
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(payoutEmail)) throw new Error('Valid payout email is required.');
  const creatorRef = db.doc(`creators/${normalized}`);
  if ((await creatorRef.get()).exists) throw new Error('That code is already in use.');
  const sheetId = await createCreatorSpreadsheet(name, normalized, payoutEmail);
  await creatorRef.set({
    code: normalized, name, payoutEmail, status: 'active',
    ownerUid: input.ownerUid || null, sheetId,
    signupCount: 0, paidUserCount: 0, createdAt: FieldValue.serverTimestamp(),
  });
  await syncCreatorSheet(normalized);
  return {code: normalized, sheetId, sheetUrl: `https://docs.google.com/spreadsheets/d/${sheetId}`};
}, {secrets: sheetsSecrets});

exports.pauseCreator = callable(async (uid, input, token) => {
  requireAdmin(token);
  const normalized = creatorCode(input.code);
  const status = input.resume ? 'active' : 'paused';
  await db.doc(`creators/${normalized}`).update({status});
  return {status};
});

exports.markPayoutPaid = callable(async (uid, input, token) => {
  requireAdmin(token);
  const normalized = creatorCode(input.code);
  const amount = number(input.amountUsd, 0.01, 100000);
  const method = String(input.method || '').trim().slice(0, 40);
  const reference = String(input.reference || '').trim().slice(0, 120);
  if (!method) throw new Error('Payout method is required.');
  if (!(await db.doc(`creators/${normalized}`).get()).exists) throw new Error('Unknown creator code.');
  await db.collection('payouts').add({
    creatorId: normalized, amountUsd: amount, method, reference,
    paidAt: FieldValue.serverTimestamp(),
  });
  await syncCreatorSheet(normalized);
  return {ok: true};
}, {secrets: sheetsSecrets});

// First scheduled function in this codebase. Matures commissions past their
// 7-day hold, then refreshes every active creator's Sheet (so trial
// days-remaining — not tracked by any webhook event — stays current even
// with zero purchase activity that day).
exports.dailyReferralMaintenance = onSchedule({schedule: 'every day 09:00', timeZone: 'UTC',
  region: 'us-central1', secrets: sheetsSecrets}, async () => {
  const maturing = await db.collection('commissions')
    .where('status', '==', 'pending')
    .where('payableAfter', '<=', Timestamp.fromMillis(Date.now()))
    .get();
  const touched = new Set();
  await Promise.all(maturing.docs.map((doc) => {
    touched.add(doc.data().creatorId);
    return doc.ref.update({status: 'payable', maturedAt: FieldValue.serverTimestamp()});
  }));
  for (const creatorId of touched) {
    await syncCreatorSheet(creatorId).catch((e) => console.error('[dailyReferralMaintenance] sheet', creatorId, e));
  }
  const activeCreators = await db.collection('creators').where('status', '==', 'active').get();
  for (const doc of activeCreators.docs) {
    if (touched.has(doc.id)) continue;
    await syncCreatorSheet(doc.id).catch((e) => console.error('[dailyReferralMaintenance] daily refresh', doc.id, e));
  }
});
function publicFriendProfile(uid, profile) {
  return {uid, displayName: profile.displayName || 'Driver',
    displayNameLower: (profile.displayNameLower || profile.displayName || 'driver').toLowerCase(),
    avatarId: profile.avatarId || 'img1'};
}
function friendshipId(a, b) { return [identifier(a), identifier(b)].sort().join('_'); }

// All social graph mutations are server-controlled so clients cannot forge a
// friendship, accept somebody else's request, or read private profile fields.
exports.friends = callable(async (uid, input) => {
  const action = input.action;
  if (action === 'search') {
    const query = String(input.query || '').trim().toLowerCase();
    if (query.length < 3 || query.length > 20 || !/^[a-z0-9_. -]+$/.test(query)) {
      throw new Error('Enter at least 3 valid username characters.');
    }
    const [matches, ownFriends, ownBlocks] = await Promise.all([
      db.collection('users').orderBy('displayNameLower').startAt(query).endAt(`${query}\uf8ff`).limit(12).get(),
      db.collection(`users/${uid}/friends`).get(),
      db.collection(`users/${uid}/blocks`).get(),
    ]);
    const excluded = new Set([uid, ...ownFriends.docs.map((d) => d.id), ...ownBlocks.docs.map((d) => d.id)]);
    const candidates = matches.docs.filter((doc) => !excluded.has(doc.id));
    if (!candidates.length) return {users: []};
    const [reverseBlocks, pendingRequests] = await Promise.all([
      db.getAll(...candidates.map((doc) => db.doc(`users/${doc.id}/blocks/${uid}`))),
      db.getAll(...candidates.map((doc) => db.doc(`friend_requests/${friendshipId(uid, doc.id)}`))),
    ]);
    const blockedBy = new Set(reverseBlocks.filter((doc) => doc.exists).map((doc) => doc.ref.parent.parent.id));
    const requested = new Set(pendingRequests.filter((doc) => doc.exists).map((doc) => doc.id));
    return {users: candidates.filter((doc) => !blockedBy.has(doc.id) && !requested.has(friendshipId(uid, doc.id)))
      .map((doc) => publicFriendProfile(doc.id, doc.data()))};
  }

  if (action === 'respond') {
    const requestId = identifier(input.requestId);
    const requestRef = db.doc(`friend_requests/${requestId}`);
    const result = await db.runTransaction(async (tx) => {
      const request = await tx.get(requestRef);
      const data = request.data();
      if (!data || data.status !== 'pending' || data.toUid !== uid) throw new Error('This request is no longer available.');
      if (input.accept !== true) { tx.delete(requestRef); return {accepted: false}; }
      const [from, to, blockA, blockB] = await Promise.all([
        tx.get(db.doc(`users/${data.fromUid}`)), tx.get(db.doc(`users/${uid}`)),
        tx.get(db.doc(`users/${data.fromUid}/blocks/${uid}`)), tx.get(db.doc(`users/${uid}/blocks/${data.fromUid}`)),
      ]);
      if (!from.exists || !to.exists || blockA.exists || blockB.exists) throw new Error('This request cannot be accepted.');
      tx.set(db.doc(`users/${uid}/friends/${data.fromUid}`), {...publicFriendProfile(data.fromUid, from.data()), createdAt: FieldValue.serverTimestamp()});
      tx.set(db.doc(`users/${data.fromUid}/friends/${uid}`), {...publicFriendProfile(uid, to.data()), createdAt: FieldValue.serverTimestamp()});
      tx.delete(requestRef);
      return {accepted: true, fromUid: data.fromUid, myName: publicFriendProfile(uid, to.data()).displayName};
    });
    if (result.accepted) {
      await sendUserNotification([result.fromUid], 'Friend request accepted',
        `${result.myName} accepted your friend request`, {type: 'friend_accepted', route: '/friends'});
    }
    return {accepted: result.accepted};
  }

  const targetUid = identifier(input.targetUid);
  if (targetUid === uid) throw new Error('You cannot add yourself.');
  const pairId = friendshipId(uid, targetUid);
  if (action === 'send') {
    const result = await db.runTransaction(async (tx) => {
      const refs = {
        me: db.doc(`users/${uid}`), them: db.doc(`users/${targetUid}`), request: db.doc(`friend_requests/${pairId}`),
        mine: db.doc(`users/${uid}/friends/${targetUid}`), blockA: db.doc(`users/${uid}/blocks/${targetUid}`), blockB: db.doc(`users/${targetUid}/blocks/${uid}`),
      };
      const [me, them, existing, friend, blockA, blockB] = await Promise.all(Object.values(refs).map((ref) => tx.get(ref)));
      if (!them.exists) throw new Error('Driver not found.');
      if (friend.exists) throw new Error('You are already friends.');
      if (blockA.exists || blockB.exists) throw new Error('This driver is unavailable.');
      if (existing.exists) throw new Error('A request already exists.');
      const fromProfile = publicFriendProfile(uid, me.data() || {});
      tx.create(refs.request, {id: pairId, fromUid: uid, toUid: targetUid,
        fromProfile, toProfile: publicFriendProfile(targetUid, them.data()),
        participants: [uid, targetUid], status: 'pending', createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
      return {sent: true, fromName: fromProfile.displayName};
    });
    await sendUserNotification([targetUid], 'New friend request',
      `${result.fromName} wants to be friends`, {type: 'friend_request', route: '/friends'});
    return {sent: result.sent};
  }
  if (action === 'remove') {
    const batch = db.batch();
    batch.delete(db.doc(`users/${uid}/friends/${targetUid}`));
    batch.delete(db.doc(`users/${targetUid}/friends/${uid}`));
    batch.delete(db.doc(`friend_requests/${pairId}`));
    await batch.commit(); return {removed: true};
  }
  if (action === 'block') {
    const batch = db.batch();
    batch.set(db.doc(`users/${uid}/blocks/${targetUid}`), {uid: targetUid, createdAt: FieldValue.serverTimestamp()});
    batch.delete(db.doc(`users/${uid}/friends/${targetUid}`));
    batch.delete(db.doc(`users/${targetUid}/friends/${uid}`));
    batch.delete(db.doc(`friend_requests/${pairId}`));
    await batch.commit(); return {blocked: true};
  }
  throw new Error('Unknown friends action.');
});


const DRIVE_TOGETHER_MAX_PARTICIPANTS = 10;
const DRIVE_TOGETHER_OPEN = new Set(['lobby', 'active']);
const DRIVE_TOGETHER_CONTINUING = new Set(['joined', 'ready', 'driving', 'arrived']);

function validateDestination(dest) {
  if (!dest || typeof dest !== 'object') return null;
  const name = typeof dest.name === 'string' ? dest.name.trim() : '';
  const lat = typeof dest.latitude === 'number' ? dest.latitude : NaN;
  const lon = typeof dest.longitude === 'number' ? dest.longitude : NaN;
  if (!name || isNaN(lat) || isNaN(lon) || lat < -90 || lat > 90 || lon < -180 || lon > 180) {
    throw new Error('Invalid destination coordinates or name.');
  }
  return {
    name: name.slice(0, 120),
    latitude: lat,
    longitude: lon,
    ...(typeof dest.placeId === 'string' && dest.placeId.trim()
      ? {placeId: dest.placeId.trim().slice(0, 120)}
      : {}),
  };
}

function driveSessionRef(value) {
  return db.doc(`driveTogetherSessions/${identifier(value)}`);
}
function acceptedFriendshipRef(firstUid, secondUid) {
  return db.doc(`friendships/${friendshipId(firstUid, secondUid)}`);
}
async function acceptedFriendInTransaction(tx, firstUid, secondUid) {
  const [friendship, firstBlock, secondBlock] = await Promise.all([
    tx.get(acceptedFriendshipRef(firstUid, secondUid)),
    tx.get(db.doc(`users/${firstUid}/blocks/${secondUid}`)),
    tx.get(db.doc(`users/${secondUid}/blocks/${firstUid}`)),
  ]);
  const relation = friendship.data();
  return relation?.status === 'accepted'
    && Array.isArray(relation.participants)
    && relation.participants.includes(firstUid)
    && relation.participants.includes(secondUid)
    && !firstBlock.exists && !secondBlock.exists;
}
function serializeDriveSession(id, data) {
  const millis = (value) => value?.toMillis ? value.toMillis() : value || null;
  return {...data, id, createdAt: millis(data.createdAt),
    startedAt: millis(data.startedAt), endedAt: millis(data.endedAt)};
}
async function openDriveSessionsFor(tx, uid) {
  const snapshot = await tx.get(
    db.collection('driveTogetherSessions').where('participantIds', 'array-contains', uid),
  );
  return snapshot.docs.filter((document) => DRIVE_TOGETHER_OPEN.has(document.data().status));
}
async function hasOtherJoinedDriveSession(tx, uid, excludedSessionId) {
  const sessions = await openDriveSessionsFor(tx, uid);
  for (const session of sessions) {
    if (session.id === excludedSessionId) continue;
    const membership = await tx.get(session.ref.collection('participants').doc(uid));
    if (membership.exists && DRIVE_TOGETHER_CONTINUING.has(membership.data().state)) return true;
  }
  return false;
}
async function sendDriveTogetherNotification(userIds, title, body, sessionId, type) {
  await sendUserNotification(userIds, title, body, {type, sessionId, route: '/friends'});
}
async function sendUserNotification(userIds, title, body, data) {
  if (!userIds.length) return;
  const profiles = await db.getAll(...userIds.map((uid) => db.doc(`users/${uid}`)));
  const tokens = [...new Set(profiles.map((doc) => doc.data()?.fcmToken)
    .filter((token) => typeof token === 'string' && token.length > 20))];
  if (!tokens.length) return;
  await getMessaging().sendEachForMulticast({tokens, notification: {title, body},
    data: data || {}, android: {priority: 'high'},
    apns: {payload: {aps: {sound: 'default'}}}});
}

function sanitizeTripSummary(raw) {
  if (!raw || typeof raw !== 'object') return null;
  return {
    distanceKm: Math.max(0, Number(raw.distanceKm) || 0),
    durationSeconds: Math.max(0, Math.round(Number(raw.durationSeconds) || 0)),
    driverIndex: Math.min(100, Math.max(0, Number(raw.driverIndex) || 0)),
    smoothnessScore: Math.min(100, Math.max(0, Number(raw.smoothnessScore) || 0)),
    averageSpeedKmh: Math.max(0, Number(raw.averageSpeedKmh) || 0),
    hardBrakingCount: Math.max(0, Math.round(Number(raw.hardBrakingCount) || 0)),
    hardAccelerationCount: Math.max(0, Math.round(Number(raw.hardAccelerationCount) || 0)),
    hardCornerCount: Math.max(0, Math.round(Number(raw.hardCornerCount) || 0)),
  };
}

// Drive Together uses the existing friendship graph, personal trip recorder,
// and live_presence coordinates. This callable owns session mutations so no
// client can spoof another participant or race a lifecycle transition.
exports.driveTogether = callable(async (uid, input) => {
  const action = input.action;
  if (action === 'create') {
    const requested = Array.isArray(input.friendIds) ? input.friendIds : [];
    const friendIds = [...new Set(requested.map(identifier).filter((id) => id !== uid))];
    if (!friendIds.length) throw new Error('Select at least one friend.');
    if (friendIds.length + 1 > DRIVE_TOGETHER_MAX_PARTICIPANTS) {
      throw new Error(`Drive Together supports up to ${DRIVE_TOGETHER_MAX_PARTICIPANTS} people.`);
    }
    const destination = validateDestination(input.destination);
    const ref = db.collection('driveTogetherSessions').doc();
    const result = await db.runTransaction(async (tx) => {
      if (await hasOtherJoinedDriveSession(tx, uid, null)) {
        throw new Error('You already have an open Drive Together session.');
      }
      for (const friendUid of friendIds) {
        if (!await acceptedFriendInTransaction(tx, uid, friendUid)) {
          throw new Error('Every invited driver must be an accepted friend.');
        }
      }
      const participantIds = [uid, ...friendIds];
      const session = {id: ref.id, hostUserId: uid, status: 'lobby', participantIds,
        destination, allowLateJoin: input.allowLateJoin !== false, createdAt: FieldValue.serverTimestamp(),
        startedAt: null, endedAt: null};
      tx.create(ref, session);
      tx.create(ref.collection('participants').doc(uid), {userId: uid, state: 'ready',
        invitedAt: FieldValue.serverTimestamp(), joinedAt: FieldValue.serverTimestamp(),
        startedAt: null, finishedAt: null, leftAt: null, arrivedAt: null, tripId: null});
      for (const friendUid of friendIds) {
        tx.create(ref.collection('participants').doc(friendUid), {userId: friendUid,
          state: 'invited', invitedAt: FieldValue.serverTimestamp(), joinedAt: null,
          startedAt: null, finishedAt: null, leftAt: null, arrivedAt: null, tripId: null});
      }
      return {...session, createdAt: Date.now()};
    });
    try {
      const host = (await db.doc(`users/${uid}`).get()).data()?.displayName || 'A friend';
      const inviteMsg = destination
        ? `${host} invited you to Drive Together to ${destination.name}`
        : `${host} invited you to Drive Together`;
      await sendDriveTogetherNotification(friendIds, inviteMsg,
        'Open TripRank to join the drive.', ref.id, 'drive_together_invite');
    } catch (error) { console.error('Drive Together invite notification failed', error); }
    return serializeDriveSession(ref.id, result);
  }

  const ref = driveSessionRef(input.sessionId);
  let participantStateBefore = null;
  const response = await db.runTransaction(async (tx) => {
    const sessionDoc = await tx.get(ref);
    if (!sessionDoc.exists) throw new Error('Drive Together session is unavailable.');
    const session = sessionDoc.data();
    if (!session.participantIds?.includes(uid)) throw new Error('You are not part of this session.');
    const participantRef = ref.collection('participants').doc(uid);
    const participantDoc = await tx.get(participantRef);
    if (!participantDoc.exists) throw new Error('Session membership is unavailable.');
    const participant = participantDoc.data();
    participantStateBefore = participant.state;
    const now = FieldValue.serverTimestamp();

    if (action === 'accept') {
      if (participant.state === 'joined' || participant.state === 'ready' ||
          participant.state === 'driving' || participant.state === 'arrived') {
        return session;
      }
      if (participant.state !== 'invited') throw new Error('This invite is no longer available.');
      if (session.status !== 'lobby' && !(session.status === 'active' && session.allowLateJoin === true)) {
        throw new Error('This session is no longer accepting drivers.');
      }
      if (!await acceptedFriendInTransaction(tx, uid, session.hostUserId)) {
        throw new Error('This invite is no longer available.');
      }
      if (await hasOtherJoinedDriveSession(tx, uid, ref.id)) {
        throw new Error('Leave your other Drive Together session first.');
      }
      tx.update(participantRef, {state: 'joined', joinedAt: now});
    } else if (action === 'decline') {
      if (participant.state === 'declined') return session;
      if (participant.state !== 'invited' || session.status !== 'lobby') {
        throw new Error('This invite can no longer be declined.');
      }
      tx.update(participantRef, {state: 'declined'});
    } else if (action === 'ready') {
      if (session.status !== 'lobby') throw new Error('The lobby has already ended.');
      if (uid !== session.hostUserId &&
          !await acceptedFriendInTransaction(tx, uid, session.hostUserId)) {
        throw new Error('Friendship is no longer active.');
      }
      const next = input.ready === true ? 'ready' : 'joined';
      if (participant.state === next) return session;
      if (!['joined', 'ready'].includes(participant.state)) throw new Error('Join the lobby first.');

      // Auto-start the instant everyone currently in the lobby is ready —
      // no separate host "Start" tap needed, same as a standard ready-up
      // lobby. Read participants before any write in this transaction
      // (Firestore requires all reads before writes).
      let autoStart = false;
      if (next === 'ready') {
        const participantSnapshot = await tx.get(ref.collection('participants'));
        const continuing = participantSnapshot.docs.filter((document) =>
          DRIVE_TOGETHER_CONTINUING.has(document.data().state));
        autoStart = continuing.length >= 2 && continuing.every((document) =>
          document.id === uid ? true : document.data().state === 'ready');
      }

      tx.update(participantRef, {state: next});
      if (autoStart) {
        tx.update(ref, {status: 'active', startedAt: now});
      }
    } else if (action === 'setDestination') {
      if (session.hostUserId !== uid) throw new Error('Only the host can set the destination.');
      if (session.status !== 'lobby') throw new Error('Destination can only be changed during the lobby.');
      const nextDest = validateDestination(input.destination);
      tx.update(ref, {destination: nextDest});
      return {...session, destination: nextDest};
    } else if (action === 'start') {
      if (session.hostUserId !== uid) throw new Error('Only the host can start.');
      if (session.status === 'active') return session;
      if (session.status !== 'lobby') throw new Error('This session cannot be started.');
      const participantSnapshot = await tx.get(ref.collection('participants'));
      const continuing = participantSnapshot.docs.filter((document) =>
        DRIVE_TOGETHER_CONTINUING.has(document.data().state));
      const valid = [];
      const invalid = [];
      for (const document of continuing) {
        if (document.id === uid || await acceptedFriendInTransaction(tx, uid, document.id)) {
          valid.push(document.id);
        } else {
          invalid.push(document);
        }
      }
      if (valid.length < 2) throw new Error('At least one friend must join before starting.');
      for (const document of invalid) {
        tx.update(document.ref, {state: 'left', leftAt: now});
      }
      tx.update(ref, {status: 'active', startedAt: now});
    } else if (action === 'driving') {
      if (session.status !== 'active') throw new Error('The session has not started.');
      if (uid !== session.hostUserId &&
          !await acceptedFriendInTransaction(tx, uid, session.hostUserId)) {
        throw new Error('Friendship is no longer active.');
      }
      const tripId = identifier(input.tripId);
      if (participant.state === 'driving' && participant.tripId === tripId) return session;
      if (!['joined', 'ready'].includes(participant.state)) throw new Error('You cannot start from this state.');
      tx.update(participantRef, {state: 'driving', startedAt: now, tripId});
    } else if (action === 'arrived') {
      if (session.status !== 'active') throw new Error('The session is not active.');
      if (!session.destination) throw new Error('This session has no destination.');
      if (participant.state === 'arrived') return session; // Idempotent
      if (participant.state !== 'driving') throw new Error('Only driving participants can arrive.');
      tx.update(participantRef, {state: 'arrived', arrivedAt: now});
    } else if (action === 'finish' || action === 'leave') {
      if (participant.state === 'finished' && action === 'finish') {
        const summary = sanitizeTripSummary(input.summary);
        if (summary) tx.update(participantRef, {summary});
        return session;
      }
      if (['finished', 'left'].includes(participant.state)) return session;
      if (!DRIVE_TOGETHER_OPEN.has(session.status)) return session;
      const participantSnapshot = session.status === 'active'
        ? await tx.get(ref.collection('participants')) : null;
      if (action === 'finish') {
        const tripId = identifier(input.tripId);
        if (!['driving', 'arrived'].includes(participant.state) || participant.tripId !== tripId) {
          throw new Error('Trip does not match this participant.');
        }
        const summary = sanitizeTripSummary(input.summary);
        const updates = {state: 'finished', finishedAt: now};
        if (summary) updates.summary = summary;
        tx.update(participantRef, updates);
      } else {
        tx.update(participantRef, {state: 'left', leftAt: now});
      }
      if (session.status === 'lobby' && session.hostUserId === uid) {
        tx.update(ref, {status: 'cancelled', endedAt: now});
      } else if (session.status === 'active') {
        const anyoneContinuing = participantSnapshot.docs.some((document) => {
          if (document.id === uid) return false;
          return DRIVE_TOGETHER_CONTINUING.has(document.data().state);
        });
        if (!anyoneContinuing) tx.update(ref, {status: 'completed', endedAt: now});
      }
    } else if (action === 'submitSummary') {
      const tripId = identifier(input.tripId);
      if (participant.tripId !== tripId) {
        throw new Error('Trip does not match this participant.');
      }
      if (!['driving', 'arrived', 'finished'].includes(participant.state)) {
        throw new Error('Participant is not eligible for summary submission.');
      }
      const summary = sanitizeTripSummary(input.summary);
      if (summary) {
        tx.update(participantRef, {summary});
      }
    } else if (action === 'cancel') {
      if (session.hostUserId !== uid) throw new Error('Only the host can cancel.');
      if (session.status === 'cancelled') return session;
      if (session.status !== 'lobby') throw new Error('Only a lobby can be cancelled.');
      tx.update(ref, {status: 'cancelled', endedAt: now});
    } else {
      throw new Error('Unknown Drive Together action.');
    }
    return session;
  });

  const latest = (await ref.get()).data() || response;
  const justAutoStarted = action === 'ready' && latest.status === 'active';

  if ((action === 'start' && response.status === 'lobby') || justAutoStarted) {
    try {
      const participants = await ref.collection('participants').get();
      const recipients = participants.docs.filter((document) =>
        document.id !== uid && ['joined', 'ready'].includes(document.data().state)).map((document) => document.id);
      await sendDriveTogetherNotification(recipients, 'Your Drive Together session started',
        'Open TripRank when you are ready to record.', ref.id, 'drive_together_started');
    } catch (error) { console.error('Drive Together start notification failed', error); }
  } else if (action === 'ready' && input.ready === true && participantStateBefore !== 'ready') {
    // Everyone was already ready, or an invite is still pending — not
    // enough to auto-start yet. Let the others know this one person is
    // ready instead of leaving them to wonder, same reasoning as the
    // start/arrived notifications above.
    try {
      const userDoc = await db.doc(`users/${uid}`).get();
      const readyName = userDoc.data()?.displayName || 'A friend';
      const participants = await ref.collection('participants').get();
      const recipients = participants.docs.filter((document) =>
        document.id !== uid && ['joined', 'ready'].includes(document.data().state)).map((document) => document.id);
      await sendDriveTogetherNotification(recipients, `${readyName} is ready`,
        'Open TripRank and tap ready when you are too.', ref.id, 'drive_together_ready');
    } catch (error) { console.error('Drive Together ready notification failed', error); }
  } else if (action === 'accept' && participantStateBefore === 'invited') {
    try {
      const userDoc = await db.doc(`users/${uid}`).get();
      const joinedName = userDoc.data()?.displayName || 'A friend';
      const participants = await ref.collection('participants').get();
      const recipients = participants.docs.filter((document) =>
        document.id !== uid && ['joined', 'ready'].includes(document.data().state)).map((document) => document.id);
      await sendDriveTogetherNotification(recipients, `${joinedName} joined`,
        'They are in your Drive Together lobby now.', ref.id, 'drive_together_joined');
    } catch (error) { console.error('Drive Together joined notification failed', error); }
  } else if (action === 'arrived' && participantStateBefore !== 'arrived') {
    try {
      const userDoc = await db.doc(`users/${uid}`).get();
      const driverName = userDoc.data()?.displayName || 'A driver';
      const destName = latest.destination?.name || 'the destination';
      const participants = await ref.collection('participants').get();
      const recipients = participants.docs.filter((document) =>
        document.id !== uid && DRIVE_TOGETHER_CONTINUING.has(document.data().state)).map((document) => document.id);
      await sendDriveTogetherNotification(recipients, `${driverName} arrived`,
        `Arrived at ${destName}.`, ref.id, 'drive_together_arrived');
    } catch (error) { console.error('Drive Together arrival notification failed', error); }
  }
  return serializeDriveSession(ref.id, latest);
});

// Validate the owned route object and derive ranking inputs on the server.

// A presence document is created once per drive and updated while moving.
// Notify accepted friends only on creation so GPS updates never create spam.
exports.notifyFriendsDriveStarted = onDocumentCreated(
  {...options, document: 'live_presence/{uid}'},
  async (event) => {
    const presence = event.data?.data();
    const driverUid = event.params.uid;
    const visibleTo = Array.isArray(presence?.visibleTo)
      ? [...new Set(presence.visibleTo.filter((uid) => typeof uid === 'string' && uid !== driverUid))].slice(0, 100)
      : [];
    if (!visibleTo.length) return;

    const [driver, ...friends] = await db.getAll(
      db.doc(`users/${driverUid}`),
      ...visibleTo.map((uid) => db.doc(`users/${identifier(uid)}`)),
    );
    const driverName = driver.data()?.displayName || 'A friend';
    const tokens = [...new Set(friends.map((doc) => doc.data()?.fcmToken).filter((token) => typeof token === 'string' && token.length > 20))];
    if (!tokens.length) return;

    await getMessaging().sendEachForMulticast({
      tokens,
      notification: {
        title: `${driverName} started a drive`,
        body: 'Open TripRank to follow them live.',
      },
      data: {type: 'friend_drive_started', friendUid: driverUid, route: '/friends'},
      android: {priority: 'high'},
      apns: {payload: {aps: {sound: 'default'}}},
    });
  },
);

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

'use strict';
function number(value, min, max) {
  if (typeof value !== 'number' || !Number.isFinite(value) || value < min || value > max) {
    throw new Error('Invalid numeric value');
  }
  return value;
}
function validTrip(trip) {
  try {
    if (trip.status !== 'completed') return false;
    number(trip.score, 0, 100);
    number(trip.durationSeconds, 1, 86400);
    number(trip.distanceMeters, 0, 2000000);
    number(trip.topSpeedKmh, 0, 350);
    number(trip.averageSpeedKmh, 0, 350);
    return trip.distanceMeters / trip.durationSeconds * 3.6 <= 350;
  } catch (_) { return false; }
}
module.exports = {number, validTrip};

// Independent server summary of V2 route samples. Submitted score/totals are ignored.
function summarizeRoute(payload) {
  const data = JSON.parse(payload);
  if (data.v !== 2 || typeof data.poly !== 'string' || !Array.isArray(data.ts) || !Array.isArray(data.spd)) throw new Error('Unsupported route');
  const coords=[]; let index=0,lat=0,lng=0;
  function delta() {
    let result=0,shift=0,byte;
    do {
      if (index>=data.poly.length || shift>30) throw new Error('Invalid polyline');
      byte=data.poly.charCodeAt(index++)-63;
      if (byte<0 || byte>63) throw new Error('Invalid polyline');
      result |= (byte & 31) << shift; shift+=5;
    } while(byte>=32);
    return result & 1 ? ~(result>>1) : result>>1;
  }
  while(index<data.poly.length) {
    lat+=delta(); lng+=delta(); coords.push([number(lat/1e5,-90,90),number(lng/1e5,-180,180)]);
    if (coords.length>100000) throw new Error('Route exceeds size limit');
  }
  if (coords.length<2 || data.ts.length!==coords.length || data.spd.length!==coords.length) throw new Error('Incomplete route');
  number(data.ts[0],Date.UTC(2020,0,1),Date.now()+300000);
  let distance=0,duration=0,top=0,braking=0,acceleration=0;
  const radians=(v)=>v*Math.PI/180;
  for(let i=0;i<coords.length;i++) {
    const speed=number(data.spd[i],0,350/3.6); top=Math.max(top,speed*3.6);
    if(!i) continue;
    const seconds=number(data.ts[i],1,3600000)/1000;
    const [a,b]=[coords[i-1],coords[i]];
    const dlat=radians(b[0]-a[0]),dlng=radians(b[1]-a[1]);
    const h=Math.sin(dlat/2)**2 + Math.cos(radians(a[0]))*Math.cos(radians(b[0]))*Math.sin(dlng/2)**2;
    const segment=6371000*2*Math.atan2(Math.sqrt(h),Math.sqrt(Math.max(0,1-h)));
    if(segment/seconds*3.6>350) throw new Error('Impossible route jump');
    distance+=segment; duration+=seconds;
    const change=(speed-data.spd[i-1])/seconds;
    if(change < -3.5) braking++; if(change > 3.5) acceleration++;
  }
  number(duration,1,86400);
  return {status:'completed',startTime:data.ts[0],durationSeconds:duration,
    distanceMeters:distance,topSpeedKmh:top,averageSpeedKmh:distance/duration*3.6,
    score:Math.max(0,100-braking*4-acceleration*3),smoothness:Math.max(0,100-(braking+acceleration)*4),
    harshBrakingCount:braking,harshAccelCount:acceleration};
}
module.exports.summarizeRoute=summarizeRoute;
function storeAccess(subscriber, now) {
  const entitlement=subscriber?.entitlements?.pro;
  if (!entitlement?.product_identifier || !entitlement.purchase_date) return {active:false,lifetime:false,expiresAt:0};
  if (entitlement.expires_date === null) return {active:true,lifetime:true,expiresAt:0};
  const expiry=Math.max(Date.parse(entitlement.expires_date) || 0,Date.parse(entitlement.grace_period_expires_date) || 0);
  return {active:expiry>now,lifetime:false,expiresAt:expiry};
}
module.exports.storeAccess=storeAccess;

// ── Creator referral codes ──────────────────────────────────────────────
// Letters/numbers only (no dashes, unlike promo codes), case-insensitive on
// input, stored uppercase.
function creatorCode(value) {
  if (typeof value !== 'string') throw new Error('Invalid code');
  const normalized = value.trim().toUpperCase();
  if (!/^[A-Z0-9]{4,15}$/.test(normalized)) throw new Error('Invalid code');
  return normalized;
}
module.exports.creatorCode=creatorCode;

// Whether a RevenueCat webhook event represents a real (non-trial) payment
// against the 'pro' entitlement with a non-zero price — the only kind of
// event that can ever create a commission. Whether it's the user's FIRST
// such event is checked against Firestore state by the caller (a read this
// pure function can't do), not here.
function isPaidEntitlementEvent(event) {
  if (!event?.entitlement_ids?.includes('pro')) return false;
  if (event.period_type === 'TRIAL') return false;
  const price = Number(event.price);
  return ['INITIAL_PURCHASE', 'RENEWAL'].includes(event.type) && Number.isFinite(price) && price > 0;
}
module.exports.isPaidEntitlementEvent=isPaidEntitlementEvent;

function isRefundEvent(event) {
  return event?.type === 'REFUND' && Boolean(event?.entitlement_ids?.includes('pro'));
}
module.exports.isRefundEvent=isRefundEvent;

// 25% of the user's first paid payment, rounded to the cent.
function referralCommissionUsd(pricePaidUsd) {
  return Math.round(number(pricePaidUsd, 0.01, 100000) * 25) / 100;
}
module.exports.referralCommissionUsd=referralCommissionUsd;

// $25 one-time bonus the moment a creator's paidUserCount reaches 20 —
// callers pass the count *after* incrementing so this only fires once, on
// the exact transition from 19 to 20.
function crossedPaidUserBonusThreshold(paidUserCountAfter) {
  return paidUserCountAfter === 20;
}
module.exports.crossedPaidUserBonusThreshold=crossedPaidUserBonusThreshold;

// ── Google Play subscription verification (purchases.subscriptionsv2) ──────
// Maps a SubscriptionPurchaseV2.subscriptionState (from
// purchases.subscriptionsv2.get, androidpublisher v3) to whether the user
// should have Pro access right now. CANCELED keeps access until the
// subscription's own expiry — the user turned off auto-renew but already
// paid through the end of this period. IN_GRACE_PERIOD keeps access (Play is
// still retrying a failed renewal, including right after a free trial ends)
// but flags a billing issue so the UI can point the user at Google Play.
// ON_HOLD removes access with the same billing-issue flag. PAUSED/PENDING/
// EXPIRED/unrecognized remove access without implying a payment problem.
function playSubscriptionAccess(subscriptionState, expiryTimeMillis, now) {
  switch (subscriptionState) {
    case 'SUBSCRIPTION_STATE_ACTIVE':
      return {hasAccess: true, billingIssue: false};
    case 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD':
      return {hasAccess: true, billingIssue: true};
    case 'SUBSCRIPTION_STATE_ON_HOLD':
      return {hasAccess: false, billingIssue: true};
    case 'SUBSCRIPTION_STATE_CANCELED':
      return {
        hasAccess: typeof expiryTimeMillis === 'number' && expiryTimeMillis > now,
        billingIssue: false,
      };
    case 'SUBSCRIPTION_STATE_PAUSED':
    case 'SUBSCRIPTION_STATE_PENDING':
    case 'SUBSCRIPTION_STATE_EXPIRED':
    default:
      return {hasAccess: false, billingIssue: false};
  }
}
module.exports.playSubscriptionAccess=playSubscriptionAccess;

// Shapes the fields we persist out of a raw purchases.subscriptionsv2.get
// response body. Always reads the first line item — this app sells one base
// plan per subscription purchase, never a multi-line-item bundle.
function extractPlaySubscription(response) {
  const state = String(response && response.subscriptionState || '');
  const lineItem = Array.isArray(response && response.lineItems) ? response.lineItems[0] : null;
  const parsedExpiry = lineItem && lineItem.expiryTime ? Date.parse(lineItem.expiryTime) : NaN;
  const expiryTimeMillis = Number.isFinite(parsedExpiry) ? parsedExpiry : null;
  const access = playSubscriptionAccess(state, expiryTimeMillis, Date.now());
  return {
    state,
    productId: (lineItem && lineItem.productId) || null,
    expiryTimeMillis,
    autoRenewing: Boolean(lineItem && lineItem.autoRenewingPlan && lineItem.autoRenewingPlan.autoRenewEnabled),
    orderId: (response && response.latestOrderId) || null,
    linkedPurchaseToken: (response && response.linkedPurchaseToken) || null,
    hasAccess: access.hasAccess,
    billingIssue: access.billingIssue,
  };
}
module.exports.extractPlaySubscription=extractPlaySubscription;

// Parses a decoded Real-time Developer Notification payload into
// {purchaseToken, notificationType}, or null for anything that isn't a
// subscription event (test pings, one-time-product or voided-purchase
// notifications — this app sells subscriptions only).
function parsePlayRtdn(payload) {
  const notification = payload && payload.subscriptionNotification;
  if (!notification || typeof notification.purchaseToken !== 'string' || !notification.purchaseToken) {
    return null;
  }
  return {
    purchaseToken: notification.purchaseToken,
    notificationType: typeof notification.notificationType === 'number' ? notification.notificationType : null,
  };
}
module.exports.parsePlayRtdn=parsePlayRtdn;

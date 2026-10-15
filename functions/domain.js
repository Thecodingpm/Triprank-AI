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
function winner(a, b) {
  if (a.driverScore !== b.driverScore) return a.driverScore > b.driverScore ? a.userId : b.userId;
  if (a.smoothness !== b.smoothness) return a.smoothness > b.smoothness ? a.userId : b.userId;
  return null;
}
function participantKey(session, uid) {
  if (session.host.userId === uid) return 'host';
  if (session.opponent?.userId === uid) return 'opponent';
  throw new Error('You are not a participant in this room');
}
function driver(uid, profile) {
  return {userId: uid, displayName: profile.displayName || 'Driver', avatarId: profile.avatarId || null,
    isReady: false, currentSpeedKmh: 0, distanceMeters: 0, currentScore: 100,
    latitude: null, longitude: null, isFinished: false, finishTimeMs: null};
}
function liveUpdate(session, uid, action, input, now) {
  const key = participantKey(session, uid);
  const otherKey = key === 'host' ? 'opponent' : 'host';
  const updates = {};
  const own = {...session[key]};
  const other = session[otherKey];
  if (action === 'ready') {
    if (!['waiting', 'bothReady', 'countdown'].includes(session.status)) throw new Error('Room is not a lobby');
    own.isReady = input.isReady === true;
    updates[key] = own;
    if (own.isReady && other?.isReady) {
      updates.status = 'countdown'; updates.countdownStartTime = new Date(now + 4000).toISOString();
    } else {
      updates.status = other ? 'bothReady' : 'waiting'; updates.countdownStartTime = null;
    }
  } else if (action === 'telemetry') {
    const start = Date.parse(session.countdownStartTime);
    if (!['countdown', 'active'].includes(session.status) || !Number.isFinite(start) || now < start) throw new Error('Room is not active');
    const distance = number(input.distance, 0, 2000000);
    const elapsed = (now - start) / 1000;
    if (distance < own.distanceMeters || distance > elapsed * (350 / 3.6) + 50) throw new Error('Invalid distance');
    own.currentSpeedKmh = number(input.speed, 0, 350);
    own.distanceMeters = distance;
    own.currentScore = number(input.score, 0, 100);
    if (input.lat != null) own.latitude = number(input.lat, -90, 90);
    if (input.lng != null) own.longitude = number(input.lng, -180, 180);
    updates[key] = own; updates.status = 'active';
    // Bot progress comes from the server clock, never from a host-submitted opponent packet.
    if (key === 'host' && session.opponent?.userId.startsWith('ai_bot_')) {
      updates.opponent = {...session.opponent, currentSpeedKmh: 55, distanceMeters: elapsed * 55 / 3.6};
      if (session.targetDistanceMeters > 0 && updates.opponent.distanceMeters >= session.targetDistanceMeters) {
        updates.opponent.isFinished = true;
        updates.opponent.finishTimeMs = Math.round(session.targetDistanceMeters / (55 / 3.6) * 1000);
        updates.winnerId = session.opponent.userId;
        updates.status = 'completed'; updates.completedAt = new Date(now).toISOString();
      }
    }
  } else if (action === 'finish' || action === 'forfeit') {
    if (!['active', 'countdown'].includes(session.status)) throw new Error('Room is not active');
    if (action === 'finish' && (session.targetDistanceMeters <= 0 || own.distanceMeters < session.targetDistanceMeters)) {
      throw new Error('Target distance has not been reached');
    }
    const start = Date.parse(session.countdownStartTime);
    if (action === 'finish' && (!Number.isFinite(start) || now < start)) throw new Error('Race has not started');
    own.isFinished = true;
    own.finishTimeMs = Number.isFinite(start) ? Math.max(0, now - start) : null;
    updates[key] = own;
    updates.winnerId = action === 'finish' ? uid : other?.userId || null;
    updates.status = 'completed'; updates.completedAt = new Date(now).toISOString();
  } else if (action === 'cancel') {
    if (key !== 'host' || !['waiting', 'bothReady', 'countdown'].includes(session.status)) throw new Error('Only the host can cancel a lobby');
    updates.status = 'cancelled';
  } else if (action === 'rematch') {
    if (key !== 'host' || session.status !== 'completed') throw new Error('Only the host can restart a completed room');
    // Each real participant must consent to the new countdown.
    for (const name of ['host', 'opponent']) {
      if (session[name]) updates[name] = {...driver(session[name].userId, session[name]),
        isReady: name === 'opponent' && session[name].userId.startsWith('ai_bot_')};
    }
    updates.status = 'bothReady'; updates.winnerId = null; updates.completedAt = null; updates.countdownStartTime = null;
  } else { throw new Error('Unknown room action'); }
  return updates;
}
module.exports = {number, validTrip, winner, driver, participantKey, liveUpdate};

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

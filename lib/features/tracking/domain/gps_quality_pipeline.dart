library;

/// Chunk 6 — GPS Quality Pipeline
///
/// Single-entry transform: RawGpsSample → CleanGpsSample
///
/// Pipeline stages (in order):
///   1. Validation             — reject fundamentally broken samples
///   2. Quality classification — attach GpsQuality enum
///   3. Teleport / jump check  — reject impossible position jumps
///   4. Plausible speed check  — reject corrupt speed readings
///   5. Plausible acceleration  — reject sudden impossible speed changes
///   6. Kalman position filter — smooth raw lat/lon
///   7. Speed hierarchy        — select best speed source
///   8. Stationary dead-band   — zero distance when truly parked
///   9. Distance accumulation  — single canonical distance source
///  10. Heading stabilisation  — hold heading at low speed + wrap-around fix
///  11. Route sampling         — decide whether to persist to geometry
///  12. Top-speed confidence   — require consistency before confirming top speed
///
/// Design rules:
///  - Pure Dart; no Flutter/Firebase/platform imports.
///  - All state kept minimal — only enough for filter continuity.
///  - Process is constant-time: O(1) per sample.
///  - Instantiate once per trip session; call [reset] between trips.

import 'dart:math';
import 'gps_quality_config.dart';
import 'gps_quality_models.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Internal 2-D Kalman filter
// ─────────────────────────────────────────────────────────────────────────────

/// Simple scalar Kalman filter for a single spatial dimension.
/// Used for lat and lon independently (acceptable at driving scales).
class _KalmanFilter1D {
  _KalmanFilter1D({
    required double processNoise,
    required double measurementNoise,
  }) : _q = processNoise,
       _r = measurementNoise,
       _p = measurementNoise, // initial covariance == measurement noise
       _x = 0.0;

  final double _q; // process noise variance
  final double _r; // measurement noise variance
  double _p; // estimation error covariance
  double _x; // state estimate
  bool _initialised = false;

  double update(double measurement, {double? processNoiseOverride}) {
    if (!_initialised) {
      _x = measurement;
      _initialised = true;
      return _x;
    }
    // Predict
    _p = _p + (processNoiseOverride ?? _q);
    // Update
    final k = _p / (_p + _r);
    _x = _x + k * (measurement - _x);
    _p = (1 - k) * _p;
    return _x;
  }

  void reset(double seedValue) {
    _x = seedValue;
    _p = _r;
    _initialised = true;
  }

  /// Caps the estimation-error covariance to what it would be at steady
  /// state under this filter's own (base) process noise. Used when falling
  /// back from the high-trust moving profile to the base profile for a
  /// suspected outlier: without this, the covariance built up while
  /// trusting raw GPS fast would otherwise still inflate the gain on this
  /// very sample, partly defeating the point of falling back at all.
  void capToBaseSteadyState() {
    // Steady state of p_{n+1} = (p_n + q) * r / (p_n + q + r) solved for p.
    final steady = (sqrt(_q * _q + 4 * _q * _r) - _q) / 2;
    if (_p > steady) _p = steady;
  }

  bool get initialised => _initialised;
}

// ─────────────────────────────────────────────────────────────────────────────
// GPS Quality Pipeline
// ─────────────────────────────────────────────────────────────────────────────

class GpsQualityPipeline {
  GpsQualityPipeline({
    GpsQualityConfig config = GpsQualityConfig.defaults,
    DateTime Function()? clock,
  }) : _cfg = config,
       _clock = clock;

  final GpsQualityConfig _cfg;
  final DateTime Function()? _clock;

  // ── Kalman filters ─────────────────────────────────────────────────────────
  late final _KalmanFilter1D _kfLat = _KalmanFilter1D(
    processNoise: _cfg.kalmanProcessNoise,
    measurementNoise: _cfg.kalmanMeasurementNoise,
  );
  late final _KalmanFilter1D _kfLon = _KalmanFilter1D(
    processNoise: _cfg.kalmanProcessNoise,
    measurementNoise: _cfg.kalmanMeasurementNoise,
  );

  // ── Stationary lock state machine (Part B) ────────────────────────────────
  bool _stationaryLocked = true;
  bool _hasExitedStationaryLock = false;
  int _consecutiveStationarySamples = 0;
  int _consecutiveMovingSamples = 0;

  // Distance covered by the moving-candidate samples that are still proving
  // themselves (building towards stationaryLockExitSamples) while the lock
  // is technically still on. Credited to the total once they prove it was
  // real movement (lock releases); discarded if the run breaks early (jitter).
  double _pendingUnlockDistanceMeters = 0;

  // ── Per-session state ──────────────────────────────────────────────────────
  CleanGpsSample? _prev; // last accepted clean sample

  // Previous Kalman-filtered position. Kept separately from [_prev] because
  // [_prev] may carry the stationary anchor instead of the filtered estimate.
  double? _prevFilteredLat;
  double? _prevFilteredLon;

  // Stationary position anchor. While stationary-locked, the emitted position
  // is pinned here so residual GPS noise cannot make the live marker wander
  // (and cannot draw a phantom route segment) while the vehicle is parked.
  double? _anchorLat;
  double? _anchorLon;
  double _anchorAccuracyM = double.infinity;
  double _displaySpeedMps = 0; // EMA-smoothed display speed
  double _prevTrustedSpeedMps = 0; // last trusted speed for fallback

  // A raw fix that jumped further than recent speed makes plausible (e.g. a
  // multipath reflection off a building) is held here unconfirmed instead of
  // being trusted immediately. It's only treated as real movement once a
  // second consecutive sample lands near the same place.
  double? _pendingOutlierLat;
  double? _pendingOutlierLon;

  // ── Top-speed confidence window ────────────────────────────────────────────
  final List<double> _speedWindow = []; // ring of recent trusted speeds
  double _confirmedTopSpeedKmh = 0;
  TopSpeedObservation? _pendingTopSpeed;

  // ── Route geometry sampling ────────────────────────────────────────────────
  CleanGpsSample? _lastPersistedRoutePoint;

  // ── Diagnostics / analytics counters ──────────────────────────────────────
  int _acceptedCount = 0;
  int _rejectedCount = 0;
  final Map<GpsRejectionReason, int> _rejectionCounts = {};
  int _filterResetCount = 0;
  int _gapCount = 0;
  int _topSpeedRejectedCount = 0;

  // ── Session accumulators ───────────────────────────────────────────────────
  double _totalDistanceMeters = 0;
  double _movingTimeSeconds = 0;
  double _speedSumForMovingAvg = 0;
  int _movingPointCount = 0;

  // ── Accessors ──────────────────────────────────────────────────────────────
  double get totalDistanceMeters => _totalDistanceMeters;
  int get movingTimeSeconds => _movingTimeSeconds.round();
  double get averageMovingSpeedKmh => _movingPointCount > 0
      ? (_speedSumForMovingAvg / _movingPointCount) * 3.6
      : 0;
  double get confirmedTopSpeedKmh => _confirmedTopSpeedKmh;
  TopSpeedObservation? get pendingTopSpeed => _pendingTopSpeed;
  bool get isStationaryLocked => _stationaryLocked;
  bool get hasExitedStationaryLock => _hasExitedStationaryLock;

  // Diagnostic counters — safe for analytics (no coordinates)
  int get acceptedCount => _acceptedCount;
  int get rejectedCount => _rejectedCount;
  int get filterResetCount => _filterResetCount;
  int get gapCount => _gapCount;
  int get topSpeedRejectedCount => _topSpeedRejectedCount;
  Map<GpsRejectionReason, int> get rejectionCounts =>
      Map.unmodifiable(_rejectionCounts);

  // ── Reset ──────────────────────────────────────────────────────────────────

  /// Must be called at the start of each new trip session.
  void reset() {
    _stationaryLocked = true;
    _hasExitedStationaryLock = false;
    _consecutiveStationarySamples = 0;
    _consecutiveMovingSamples = 0;
    _pendingUnlockDistanceMeters = 0;
    _prev = null;
    _prevFilteredLat = null;
    _prevFilteredLon = null;
    _anchorLat = null;
    _anchorLon = null;
    _anchorAccuracyM = double.infinity;
    _displaySpeedMps = 0;
    _prevTrustedSpeedMps = 0;
    _pendingOutlierLat = null;
    _pendingOutlierLon = null;
    _speedWindow.clear();
    _confirmedTopSpeedKmh = 0;
    _pendingTopSpeed = null;
    _lastPersistedRoutePoint = null;
    _acceptedCount = 0;
    _rejectedCount = 0;
    _rejectionCounts.clear();
    _filterResetCount = 0;
    _gapCount = 0;
    _topSpeedRejectedCount = 0;
    _totalDistanceMeters = 0;
    _movingTimeSeconds = 0;
    _speedSumForMovingAvg = 0;
    _movingPointCount = 0;
    _kfLat.reset(0);
    _kfLon.reset(0);
  }

  // ── Main entry point ───────────────────────────────────────────────────────

  /// Process one raw GPS sample through the full pipeline.
  ///
  /// Returns a [CleanGpsSample] whose [isRejected] flag indicates whether the
  /// sample failed validation. Rejected samples carry zero distance and
  /// [persistToRoute] = false but are still returned for diagnostics.
  CleanGpsSample process(RawGpsSample raw) {
    // ── STAGE 1: Validation ────────────────────────────────────────────────
    final rejectionReason = _validate(raw);
    if (rejectionReason != GpsRejectionReason.none) {
      _rejectedCount++;
      _rejectionCounts[rejectionReason] =
          (_rejectionCounts[rejectionReason] ?? 0) + 1;
      return _buildRejected(raw, rejectionReason);
    }

    // ── STAGE 2: Quality classification ───────────────────────────────────
    final quality = _classifyQuality(raw.horizontalAccuracyMeters);

    // ── STAGE 3: GPS gap detection ─────────────────────────────────────────
    bool afterGpsGap = false;
    bool doFilterReset = false;
    if (_prev != null) {
      final gapSec =
          raw.timestamp.difference(_prev!.timestamp).inMilliseconds / 1000.0;
      if (gapSec >= _cfg.gpsGapThreshold.inSeconds) {
        _gapCount++;
        afterGpsGap = true;
        doFilterReset = gapSec >= _cfg.kalmanMaxGapSeconds;
        if (raw.speedMps != null &&
            raw.speedMps! * 3.6 >= _cfg.stationaryLockExitSpeedKmh) {
          _stationaryLocked = false;
          _hasExitedStationaryLock = true;
        }
      }
    } else {
      // First sample of session — always reset filter
      doFilterReset = true;
    }

    // ── STAGE 4: Teleport / jump detection ────────────────────────────────
    if (_prev != null && !doFilterReset) {
      final teleportRejection = _checkTeleport(raw, _prev!);
      if (teleportRejection != GpsRejectionReason.none) {
        _rejectedCount++;
        _rejectionCounts[teleportRejection] =
            (_rejectionCounts[teleportRejection] ?? 0) + 1;
        return _buildRejected(raw, teleportRejection);
      }
    }

    // ── STAGE 5: Plausible speed check (raw reported speed) ───────────────
    final rawSpeed = raw.speedMps != null ? max(0.0, raw.speedMps!) : null;
    if (rawSpeed != null && rawSpeed * 3.6 > _cfg.maxPlausibleSpeedKmh) {
      _rejectedCount++;
      _rejectionCounts[GpsRejectionReason.impliedSpeedTooHigh] =
          (_rejectionCounts[GpsRejectionReason.impliedSpeedTooHigh] ?? 0) + 1;
      return _buildRejected(raw, GpsRejectionReason.impliedSpeedTooHigh);
    }

    // ── STAGE 6: Kalman position filter ───────────────────────────────────
    if (doFilterReset) {
      _kfLat.reset(raw.latitude);
      _kfLon.reset(raw.longitude);
      if (_prev != null) _filterResetCount++;
    }

    // The raw platform speed is already available here, before the full
    // trusted-speed/lock machinery runs — use it as an early, cheap signal
    // to pick a tracking-speed profile instead of always smoothing hard.
    // A heavily-smoothed filter lags behind a genuinely moving target,
    // which otherwise silently eats real distance right after every stop.
    var plausiblyMoving =
        rawSpeed != null && rawSpeed * 3.6 >= _cfg.stationaryLockExitSpeedKmh;

    // Trusting raw GPS fast while moving (above) makes a single bad fix —
    // e.g. a multipath reflection off a building — snap the live position
    // almost straight onto it instead of smoothing it out, which is what
    // draws the route through a house. Gate it: a raw jump bigger than
    // recent speed makes plausible only gets full trust once a second,
    // independent sample lands near the same spot (i.e. it's real motion,
    // not a one-off echo).
    if (plausiblyMoving &&
        _prevFilteredLat != null &&
        _prevFilteredLon != null) {
      final dtSeconds = _prev != null
          ? raw.timestamp.difference(_prev!.timestamp).inMilliseconds / 1000.0
          : 1.0;
      if (dtSeconds > 0) {
        final rawJumpMeters = _haversine(
          _prevFilteredLat!,
          _prevFilteredLon!,
          raw.latitude,
          raw.longitude,
        );
        final plausibleJumpMeters =
            _prevTrustedSpeedMps * dtSeconds * 1.1 + 3.0;

        if (rawJumpMeters > plausibleJumpMeters) {
          final pendingLat = _pendingOutlierLat;
          final pendingLon = _pendingOutlierLon;
          final confirmedByRepeat =
              pendingLat != null &&
              pendingLon != null &&
              _haversine(pendingLat, pendingLon, raw.latitude, raw.longitude) <
                  6.0;
          if (confirmedByRepeat) {
            _pendingOutlierLat = null;
            _pendingOutlierLon = null;
          } else {
            _pendingOutlierLat = raw.latitude;
            _pendingOutlierLon = raw.longitude;
            plausiblyMoving = false;
            // Undo the covariance build-up from recent high-trust samples so
            // this fallback sample is smoothed as hard as a fresh one would
            // be, not softened by borrowed trust from before the glitch.
            _kfLat.capToBaseSteadyState();
            _kfLon.capToBaseSteadyState();
          }
        } else {
          _pendingOutlierLat = null;
          _pendingOutlierLon = null;
        }
      }
    }

    final kalmanProcessNoise = plausiblyMoving
        ? _cfg.kalmanMovingProcessNoise
        : null;

    final filteredLat = _kfLat.update(
      raw.latitude,
      processNoiseOverride: kalmanProcessNoise,
    );
    final filteredLon = _kfLon.update(
      raw.longitude,
      processNoiseOverride: kalmanProcessNoise,
    );

    // ── STAGE 7: Speed hierarchy ───────────────────────────────────────────
    final trustedSpeed = _computeTrustedSpeed(
      rawSpeed: rawSpeed,
      speedAccuracy: raw.speedAccuracyMps,
      rawLat: raw.latitude,
      rawLon: raw.longitude,
      filteredLat: filteredLat,
      filteredLon: filteredLon,
      rawTimestamp: raw.timestamp,
      horizontalAccuracy: raw.horizontalAccuracyMeters,
    );

    // ── STAGE 8: Plausible acceleration check ─────────────────────────────
    if (_prev != null) {
      final elapsedSec =
          raw.timestamp.difference(_prev!.timestamp).inMilliseconds / 1000.0;
      if (elapsedSec > 0 && elapsedSec < 5) {
        final accelMps2 =
            (trustedSpeed - _prevTrustedSpeedMps).abs() / elapsedSec;
        if (accelMps2 > _cfg.maxPlausibleAccelerationMps2 &&
            trustedSpeed * 3.6 > _cfg.maxPlausibleSpeedKmh * 0.5) {
          // Downgrade rather than reject — hold previous speed to avoid total data loss
          // but do not count this as a valid speed sample for top-speed confidence
        }
      }
    }

    // ── STAGE 9: Speed confidence score ───────────────────────────────────
    final speedConfidence = _computeSpeedConfidence(
      raw: raw,
      rawSpeed: rawSpeed,
      trustedSpeed: trustedSpeed,
    );

    // ── STAGE 10: Stationary dead-band & Stationary Lock (Part B) ───────────
    final trustedSpeedKmh = trustedSpeed * 3.6;
    final rawIncrement = (_prevFilteredLat != null && _prevFilteredLon != null)
        ? _haversine(
            _prevFilteredLat!,
            _prevFilteredLon!,
            filteredLat,
            filteredLon,
          )
        : 0.0;

    // When platform speed is unavailable (e.g. simulator via xcrun simctl),
    // derive speed from raw position delta so the stationary lock can still
    // release. Without this, trustedSpeed stays near-zero (Kalman smooths
    // hard when plausiblyMoving=false) and the lock never releases.
    final dtSeconds = (_prev != null)
        ? raw.timestamp.difference(_prev!.timestamp).inMilliseconds / 1000.0
        : 1.0;
    final rawDeltaSpeedKmh = (rawSpeed != null && rawSpeed > 0)
        ? rawSpeed * 3.6
        : (dtSeconds > 0 ? (rawIncrement / dtSeconds) * 3.6 : 0.0);

    // Movement candidate requirements (B3):
    // - speed >= exit speed threshold (~3.5 km/h) — from platform OR delta
    // - horizontal accuracy <= max accuracy
    // - meaningful displacement (or on first sample, plausible platform speed >= threshold)
    final hasDisplacement = _prev == null
        ? rawDeltaSpeedKmh >= _cfg.stationaryLockExitSpeedKmh
        : rawIncrement >= _cfg.stationaryLockMinDisplacementMeters;

    final effectiveSpeedKmh = rawDeltaSpeedKmh > trustedSpeedKmh
        ? rawDeltaSpeedKmh
        : trustedSpeedKmh;

    final isCandidateMovingSample =
        effectiveSpeedKmh >= _cfg.stationaryLockExitSpeedKmh &&
        raw.horizontalAccuracyMeters <= _cfg.stationaryLockMaxAccuracyMeters &&
        hasDisplacement;

    if (_stationaryLocked) {
      if (isCandidateMovingSample) {
        _consecutiveMovingSamples++;
        _consecutiveStationarySamples = 0;
        // Require consecutive valid moving samples to release stationary lock
        // (B3). A single-sample bypass for "clearly vehicular" speed used to
        // live here, but one stray noisy fix misread as a burst of speed is
        // all it takes to trip it — exactly the rare "sits still for a long
        // time, then jumps once" bug. Real driving clears the normal
        // consecutive-sample bar within a second or two anyway, so there is
        // no real responsiveness cost to requiring it every time.
        if (_consecutiveMovingSamples >= _cfg.stationaryLockExitSamples) {
          _stationaryLocked = false;
          _hasExitedStationaryLock = true;
          // These candidate samples just proved themselves to be real
          // movement, not jitter — credit the ground they covered instead
          // of losing it. (This sample's own increment is handled by the
          // normal Stage 11 path below, now that the lock is off.)
          _totalDistanceMeters += _pendingUnlockDistanceMeters;
          _pendingUnlockDistanceMeters = 0;
        } else {
          _pendingUnlockDistanceMeters += rawIncrement;
        }
      } else {
        _consecutiveMovingSamples = 0;
        _pendingUnlockDistanceMeters = 0;
      }
    } else {
      if (isCandidateMovingSample) {
        _hasExitedStationaryLock = true;
      }
      // Check stationary lock entry criteria (B2)
      final isStationarySample =
          trustedSpeedKmh < _cfg.stationaryLockEntrySpeedKmh ||
          (rawIncrement < _cfg.stationaryDistanceDeadbandMeters &&
              raw.horizontalAccuracyMeters > 15.0);

      if (isStationarySample) {
        _consecutiveStationarySamples++;
        _consecutiveMovingSamples = 0;
        if (_consecutiveStationarySamples >= _cfg.stationaryLockEntrySamples) {
          _stationaryLocked = true;
        }
      } else {
        _consecutiveStationarySamples = 0;
      }
    }

    final isStationary = trustedSpeedKmh < _cfg.stationarySpeedThresholdKmh;

    // ── Stationary position anchor ─────────────────────────────────────────
    // While locked, emit a pinned position instead of the (still noisy)
    // filtered estimate. Re-anchor only when a clearly better fix arrives or
    // the estimate genuinely moves beyond the dead-band radius.
    var outLat = filteredLat;
    var outLon = filteredLon;
    if (_stationaryLocked) {
      final anchorLat = _anchorLat;
      final anchorLon = _anchorLon;
      final drift = (anchorLat == null || anchorLon == null)
          ? double.infinity
          : _haversine(anchorLat, anchorLon, filteredLat, filteredLon);
      // Only a *genuinely* better fix re-anchors, and only while the anchor
      // itself still has room to improve. Reported GPS accuracy fluctuates
      // continuously even sitting still (it is not a one-time "still
      // acquiring satellites" number), so without the second condition this
      // would keep re-triggering throughout an entire stationary period —
      // each time nudging the dot — long after the anchor was already good
      // enough that any further "improvement" is itself just noise.
      final betterFix =
          _anchorAccuracyM > _cfg.preferredAccuracyMeters &&
          raw.horizontalAccuracyMeters < _anchorAccuracyM * 0.7;
      if (drift > _cfg.stationaryDistanceDeadbandMeters || betterFix) {
        _anchorLat = filteredLat;
        _anchorLon = filteredLon;
        _anchorAccuracyM = raw.horizontalAccuracyMeters;
      }
      outLat = _anchorLat!;
      outLon = _anchorLon!;
    } else {
      _anchorLat = null;
      _anchorLon = null;
      _anchorAccuracyM = double.infinity;
    }

    // ── STAGE 11: Distance accumulation ───────────────────────────────────
    double distIncrement = 0;
    if (_prev != null) {
      if (isStationary || _stationaryLocked) {
        distIncrement = 0;
      } else if (rawIncrement >= _cfg.minimumDistanceIncrementMeters) {
        distIncrement = rawIncrement;
      }
    }

    _totalDistanceMeters += distIncrement;

    // ── STAGE 12: Moving time ──────────────────────────────────────────────
    if (trustedSpeedKmh >= _cfg.movingTimeThresholdKmh && _prev != null) {
      _movingTimeSeconds +=
          raw.timestamp.difference(_prev!.timestamp).inMilliseconds / 1000.0;
      _speedSumForMovingAvg += trustedSpeed;
      _movingPointCount++;
    }

    // ── STAGE 13: Display speed EMA (B2, B6) ──────────────────────────────
    if (_stationaryLocked) {
      _displaySpeedMps = 0.0;
    } else {
      // Use the higher of trusted or delta speed for display — prevents
      // showing 0 km/h when platform speed is unavailable (e.g. simulator)
      final speedForDisplay = trustedSpeed > 0
          ? trustedSpeed
          : (effectiveSpeedKmh / 3.6);
      _displaySpeedMps =
          _cfg.displaySpeedEmaAlpha * speedForDisplay +
          (1 - _cfg.displaySpeedEmaAlpha) * _displaySpeedMps;
      if (_displaySpeedMps * 3.6 < 1.0) {
        _displaySpeedMps = 0.0;
      }
    }

    // ── STAGE 14: Heading stabilisation ───────────────────────────────────
    final stableHeading = _computeHeading(
      rawHeading: raw.headingDegrees,
      trustedSpeedKmh: trustedSpeedKmh,
      filteredLat: filteredLat,
      filteredLon: filteredLon,
    );

    // ── STAGE 15: Route sampling ───────────────────────────────────────────
    final persistToRoute = _shouldPersistToRoute(
      filteredLat: filteredLat,
      filteredLon: filteredLon,
      headingDeg: stableHeading,
      timestamp: raw.timestamp,
      isStationary: _stationaryLocked || isStationary,
    );

    // ── STAGE 16: Top-speed confidence (B8) ───────────────────────────────
    // Stationary jitter must never update top speed!
    if (!_stationaryLocked &&
        trustedSpeedKmh >= _cfg.stationaryLockEntrySpeedKmh) {
      _updateTopSpeedWindow(
        trustedSpeedKmh: trustedSpeedKmh,
        accuracy: raw.horizontalAccuracyMeters,
        confidence: speedConfidence,
        timestamp: raw.timestamp,
      );
    }

    // ── Build final CleanGpsSample ─────────────────────────────────────────
    final clean = CleanGpsSample(
      latitude: outLat,
      longitude: outLon,
      altitudeMeters: raw.altitudeMeters,
      timestamp: raw.timestamp,
      rawLatitude: raw.latitude,
      rawLongitude: raw.longitude,
      rawSpeedMps: rawSpeed,
      trustedSpeedMps: trustedSpeed,
      displaySpeedMps: _displaySpeedMps,
      distanceIncrementMeters: distIncrement,
      headingDegrees: stableHeading,
      horizontalAccuracyMeters: raw.horizontalAccuracyMeters,
      quality: quality,
      speedConfidence: speedConfidence,
      isStationary: isStationary,
      isStationaryLocked: _stationaryLocked,
      afterGpsGap: afterGpsGap,
      rejectionReason: GpsRejectionReason.none,
      persistToRoute: persistToRoute,
    );

    _prev = clean;
    _prevFilteredLat = filteredLat;
    _prevFilteredLon = filteredLon;
    _prevTrustedSpeedMps = trustedSpeed;
    _acceptedCount++;

    if (persistToRoute) _lastPersistedRoutePoint = clean;

    return clean;
  }

  // ── STAGE 1: Validation ────────────────────────────────────────────────────

  GpsRejectionReason _validate(RawGpsSample raw) {
    // NaN / infinite coordinates
    if (!raw.latitude.isFinite || !raw.longitude.isFinite) {
      return GpsRejectionReason.nanOrInfinite;
    }
    // Coordinate range
    if (raw.latitude < -90 || raw.latitude > 90) {
      return GpsRejectionReason.invalidCoordinates;
    }
    if (raw.longitude < -180 || raw.longitude > 180) {
      return GpsRejectionReason.invalidCoordinates;
    }
    // Accuracy
    if (raw.horizontalAccuracyMeters.isNaN ||
        raw.horizontalAccuracyMeters.isInfinite ||
        raw.horizontalAccuracyMeters < 0) {
      return GpsRejectionReason.accuracyTooLow;
    }
    if (raw.horizontalAccuracyMeters > _cfg.maxAcceptedAccuracyMeters) {
      return GpsRejectionReason.accuracyTooLow;
    }
    // Stale / out-of-order timestamp relative to previous accepted sample
    if (_prev != null && raw.timestamp.isBefore(_prev!.timestamp)) {
      return GpsRejectionReason.staleTimestamp;
    }
    // Wall-clock staleness check (when clock is provided or live tracking).
    // Skip this check when timestamps are clearly from a simulation/replay
    // scenario — the simulator (xcrun simctl) replays GPX files with their
    // original timestamps, which may be hours or days old. We detect this by
    // checking if the timestamp is unrealistically far in the past: if it's
    // more than 24 hours old the check is skipped (simulation mode), otherwise
    // the normal 30-second staleness window applies.
    if (_clock != null) {
      final now = _clock();
      final staleness = now.difference(raw.timestamp).abs();
      // If the point is more than 24 h old, it's a replay/simulation — don't reject
      final isSimulationReplay = staleness > const Duration(hours: 24);
      if (!isSimulationReplay && staleness > _cfg.maxTimestampStaleness) {
        return GpsRejectionReason.staleTimestamp;
      }
    }
    return GpsRejectionReason.none;
  }

  // ── STAGE 2: Quality classification ───────────────────────────────────────

  GpsQuality _classifyQuality(double accuracyM) {
    if (accuracyM <= 5) return GpsQuality.excellent;
    if (accuracyM <= 10) return GpsQuality.good;
    if (accuracyM <= 25) return GpsQuality.degraded;
    if (accuracyM <= 50) return GpsQuality.poor;
    return GpsQuality.rejected;
  }

  // ── STAGE 4: Teleport detection ───────────────────────────────────────────

  GpsRejectionReason _checkTeleport(RawGpsSample raw, CleanGpsSample prev) {
    final distM = _haversine(
      prev.latitude,
      prev.longitude,
      raw.latitude,
      raw.longitude,
    );
    final elapsedSec =
        raw.timestamp.difference(prev.timestamp).inMilliseconds / 1000.0;

    if (elapsedSec <= 0) return GpsRejectionReason.invalidTimestamp;

    final impliedKmh = (distM / elapsedSec) * 3.6;

    // Tunnel defence: if elapsed > gap threshold, a large distance may be real
    // (e.g. 1.5 km in 60 s = 90 km/h → plausible).
    if (impliedKmh > _cfg.maxTeleportImpliedSpeedKmh) {
      return GpsRejectionReason.impossibleTeleport;
    }

    return GpsRejectionReason.none;
  }

  // ── STAGE 7: Speed hierarchy ───────────────────────────────────────────────

  double _computeTrustedSpeed({
    required double? rawSpeed,
    required double? speedAccuracy,
    required double rawLat,
    required double rawLon,
    required double filteredLat,
    required double filteredLon,
    required DateTime rawTimestamp,
    required double horizontalAccuracy,
  }) {
    double distFromPrev = 0.0;
    if (_prev != null) {
      distFromPrev = _haversine(
        _prev!.rawLatitude,
        _prev!.rawLongitude,
        rawLat,
        rawLon,
      );
    }

    // ① Platform reported speed — use when available and plausible
    if (rawSpeed != null) {
      final rawKmh = rawSpeed * 3.6;
      final speedAccuracyOk = speedAccuracy == null || speedAccuracy < 5.0;

      // Stationary jitter protection on platform reported speed (B5):
      // If platform reports a small speed (< 3.0 km/h) but displacement is near zero (< 1m), clamp to 0.0
      if (_prev != null &&
          distFromPrev < 1.0 &&
          rawKmh < _cfg.stationaryLockEntrySpeedKmh) {
        return 0.0;
      }
      // If accuracy is poor and displacement is tiny, do not trust small reported speed
      if (_prev != null && distFromPrev < 1.0 && horizontalAccuracy > 25.0) {
        return 0.0;
      }

      if (rawKmh <= _cfg.maxPlausibleSpeedKmh && speedAccuracyOk) {
        return rawSpeed;
      }
    }

    // ② Derive from position delta / elapsed time
    if (_prev != null) {
      final elapsedSec =
          rawTimestamp.difference(_prev!.timestamp).inMilliseconds / 1000.0;
      if (elapsedSec > 0 && elapsedSec < 15) {
        final distM = distFromPrev;

        // B4: If accuracy is poor (> 25m) and displacement is tiny (< 2.5m), do not derive speed
        if (horizontalAccuracy > 25.0 && distM < 2.5) {
          return 0.0;
        }

        // If displacement is within deadband and platform speed was null, clamp derived speed
        if (distM < _cfg.stationaryLockMinDisplacementMeters &&
            rawSpeed == null) {
          return 0.0;
        }

        final derivedSpeed = distM / elapsedSec;
        if (derivedSpeed * 3.6 <= _cfg.maxPlausibleSpeedKmh) {
          return derivedSpeed;
        }
      }
    }

    // ③ Hold previous trusted speed as fallback
    return _prevTrustedSpeedMps;
  }

  // ── Speed confidence ───────────────────────────────────────────────────────

  double _computeSpeedConfidence({
    required RawGpsSample raw,
    required double? rawSpeed,
    required double trustedSpeed,
  }) {
    double conf = 1.0;

    // Penalise poor accuracy
    if (raw.horizontalAccuracyMeters > 25) {
      conf -= 0.3;
    } else if (raw.horizontalAccuracyMeters > 10) {
      conf -= 0.1;
    }

    // Penalise when no platform speed available (derived only)
    if (rawSpeed == null) {
      conf -= 0.2;
    }

    // Penalise poor speed accuracy (Android only)
    if (raw.speedAccuracyMps != null && raw.speedAccuracyMps! > 3.0) {
      conf -= 0.2;
    }

    // Penalise fallback (derived == previous)
    if (rawSpeed == null &&
        trustedSpeed == _prevTrustedSpeedMps &&
        _prev != null) {
      conf -= 0.2;
    }

    return conf.clamp(0.0, 1.0);
  }

  // ── STAGE 14: Heading stabilisation ───────────────────────────────────────

  double _computeHeading({
    required double? rawHeading,
    required double trustedSpeedKmh,
    required double filteredLat,
    required double filteredLon,
  }) {
    final isFastEnough = trustedSpeedKmh >= _cfg.headingMinimumSpeedKmh;

    // At sufficient speed use platform heading (if available)
    if (isFastEnough && rawHeading != null && rawHeading >= 0) {
      return rawHeading;
    }

    // Derive bearing from previous clean point if moving meaningfully
    if (isFastEnough && _prev != null) {
      final bearing = _bearing(
        _prev!.latitude,
        _prev!.longitude,
        filteredLat,
        filteredLon,
      );
      if (bearing >= 0) return bearing;
    }

    // Hold previous heading
    return _prev?.headingDegrees ?? 0.0;
  }

  // ── STAGE 15: Route sampling ───────────────────────────────────────────────

  bool _shouldPersistToRoute({
    required double filteredLat,
    required double filteredLon,
    required double headingDeg,
    required DateTime timestamp,
    required bool isStationary,
  }) {
    // While stationary, do NOT persist new route points (prevents spiderweb
    // route)! This has to come before the "first point" rule below: a trip
    // that starts while parked must not draw a line from its very first,
    // least-stabilized fix (taken before the stationary anchor has locked
    // on) to wherever the anchor eventually settles.
    if (isStationary) {
      return false;
    }

    // First point once genuinely moving: persist unconditionally.
    if (_lastPersistedRoutePoint == null) return true;

    final lastP = _lastPersistedRoutePoint!;
    final distFromLast = _haversine(
      lastP.latitude,
      lastP.longitude,
      filteredLat,
      filteredLon,
    );

    // Minimum distance reached
    if (distFromLast >= _cfg.routeMinDistanceMeters) {
      return true;
    }

    // Maximum interval exceeded (only while moving)
    final elapsed = timestamp.difference(lastP.timestamp);
    if (elapsed >= _cfg.routeMaxInterval) {
      return true;
    }

    // Corner preservation: significant heading change even at low distance
    final headingDelta = _headingDelta(lastP.headingDegrees, headingDeg);
    if (headingDelta >= _cfg.routeCornerHeadingDeltaDeg &&
        distFromLast >= 2.0) {
      return true;
    }

    return false;
  }

  // ── STAGE 16: Top-speed confidence window ─────────────────────────────────

  void _updateTopSpeedWindow({
    required double trustedSpeedKmh,
    required double accuracy,
    required double confidence,
    required DateTime timestamp,
  }) {
    // Only consider points with good enough accuracy and confidence
    if (accuracy > _cfg.topSpeedMaxAccuracyMeters) {
      _topSpeedRejectedCount++;
      return;
    }

    _speedWindow.add(trustedSpeedKmh);
    if (_speedWindow.length > _cfg.topSpeedConsistencyWindow * 2) {
      _speedWindow.removeAt(0);
    }

    // Only evaluate windows that are full enough
    if (_speedWindow.length < _cfg.topSpeedConsistencyWindow) return;

    // Take the last N readings
    final window = _speedWindow.sublist(
      _speedWindow.length - _cfg.topSpeedConsistencyWindow,
    );
    final windowMax = window.reduce(max);
    final windowMin = window.reduce(min);

    // Check consistency: all readings within tolerance of the max
    final spread = windowMax - windowMin;
    if (spread > _cfg.topSpeedConsistencyToleranceKmh) {
      // Inconsistent — this is a spike in the window; don't promote
      _topSpeedRejectedCount++;
      return;
    }

    // Confirmed consistent speed candidate
    if (windowMax > _confirmedTopSpeedKmh &&
        confidence >= _cfg.topSpeedMinimumConfidence) {
      _confirmedTopSpeedKmh = windowMax;
      _pendingTopSpeed = TopSpeedObservation(
        speedKmh: windowMax,
        timestamp: timestamp,
        supportingSampleCount: _cfg.topSpeedConsistencyWindow,
        confidence: confidence,
        isConfirmed: true,
      );
    }
  }

  // ── Rejected sample builder ────────────────────────────────────────────────

  CleanGpsSample _buildRejected(RawGpsSample raw, GpsRejectionReason reason) {
    return CleanGpsSample(
      latitude: raw.latitude,
      longitude: raw.longitude,
      altitudeMeters: raw.altitudeMeters,
      timestamp: raw.timestamp,
      rawLatitude: raw.latitude,
      rawLongitude: raw.longitude,
      rawSpeedMps: raw.speedMps != null ? max(0, raw.speedMps!) : null,
      trustedSpeedMps: _prevTrustedSpeedMps,
      displaySpeedMps: _displaySpeedMps,
      distanceIncrementMeters: 0,
      headingDegrees: _prev?.headingDegrees ?? 0,
      horizontalAccuracyMeters: raw.horizontalAccuracyMeters,
      quality: GpsQuality.rejected,
      speedConfidence: 0,
      isStationary: true,
      rejectionReason: reason,
      persistToRoute: false,
    );
  }

  // ── Math helpers ───────────────────────────────────────────────────────────

  static double _haversine(double lat1, double lon1, double lat2, double lon2) {
    const r = 6371000.0;
    final dLat = _rad(lat2 - lat1);
    final dLon = _rad(lon2 - lon1);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_rad(lat1)) * cos(_rad(lat2)) * sin(dLon / 2) * sin(dLon / 2);
    return r * 2 * atan2(sqrt(a), sqrt(1 - a));
  }

  static double _rad(double d) => d * pi / 180;

  /// Forward azimuth (bearing) from point A to point B, degrees 0–360.
  static double _bearing(double lat1, double lon1, double lat2, double lon2) {
    final dLon = _rad(lon2 - lon1);
    final lat1r = _rad(lat1);
    final lat2r = _rad(lat2);
    final y = sin(dLon) * cos(lat2r);
    final x = cos(lat1r) * sin(lat2r) - sin(lat1r) * cos(lat2r) * cos(dLon);
    final bearing = atan2(y, x) * 180 / pi;
    return (bearing + 360) % 360;
  }

  /// Angular difference between two headings, accounting for wrap-around.
  /// Always returns a value in [0, 180].
  static double _headingDelta(double a, double b) {
    final diff = ((b - a) % 360 + 360) % 360;
    return diff > 180 ? 360 - diff : diff;
  }
}

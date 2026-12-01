library;

/// Chunk 6 — GPS Quality Pipeline: Central Configuration
///
/// ALL thresholds used by [GpsQualityPipeline] live here.
/// Defaults work offline; Remote Config can override them at runtime.
///
/// Remote Config keys are defined in [GpsQualityRemoteConfigKeys].

// ─────────────────────────────────────────────────────────────────────────────
// Remote Config key constants
// ─────────────────────────────────────────────────────────────────────────────

abstract final class GpsQualityRemoteConfigKeys {
  /// Feature flag: enables V2 GPS quality pipeline. Default: false.
  static const String pipelineV2Enabled = 'gps_quality_pipeline_v2';

  /// Maximum accepted horizontal accuracy (metres).
  static const String maxAccuracyM = 'gps_max_accuracy_m';

  /// Maximum plausible vehicle speed (km/h) before a point is rejected.
  static const String maxPlausibleSpeedKmh = 'gps_max_plausible_speed_kmh';

  /// Stationary dead-band radius (metres). Movement inside this radius is
  /// treated as GPS noise when speed is also below the stationary threshold.
  static const String stationaryDeadbandM = 'gps_stationary_deadband_m';

  /// Minimum confidence [0–1] required before a speed reading becomes top speed.
  static const String topSpeedConfidenceMin = 'gps_top_speed_confidence_min';
}

// ─────────────────────────────────────────────────────────────────────────────
// GPS quality levels
// ─────────────────────────────────────────────────────────────────────────────

/// Quality classification assigned to each processed GPS sample.
enum GpsQuality {
  /// Horizontal accuracy ≤ 5 m — GPS lock is excellent.
  excellent,

  /// Accuracy ≤ 10 m — reliable for telemetry.
  good,

  /// Accuracy ≤ 25 m — usable but not ideal.
  degraded,

  /// Accuracy ≤ 50 m — usable for coarse tracking only.
  poor,

  /// Accuracy > configured max, or sample failed validation — not used.
  rejected,
}

// ─────────────────────────────────────────────────────────────────────────────
// Rejection reasons
// ─────────────────────────────────────────────────────────────────────────────

/// Human-readable reason a raw GPS sample was rejected by the pipeline.
enum GpsRejectionReason {
  none,
  invalidCoordinates,
  invalidTimestamp,
  nanOrInfinite,
  accuracyTooLow,
  staleTimestamp,
  impossibleTeleport,
  impliedSpeedTooHigh,
  plausibleAccelerationExceeded,
}

// ─────────────────────────────────────────────────────────────────────────────
// Configuration
// ─────────────────────────────────────────────────────────────────────────────

class GpsQualityConfig {
  // ── Accuracy thresholds ────────────────────────────────────────────────────
  /// Points with horizontal accuracy worse than this are rejected outright.
  final double maxAcceptedAccuracyMeters;

  /// Target accuracy for "preferred" quality (classifies as 'good').
  final double preferredAccuracyMeters;

  // ── Teleport / jump detection ──────────────────────────────────────────────
  /// A raw implied speed (distance/time) above this rejects the jump as
  /// a teleport. Separate from [maxPlausibleSpeedKmh] — this defends against
  /// extreme GPS jumps even if the reported speed field looks fine.
  final double maxTeleportImpliedSpeedKmh;

  // ── Plausible speed / acceleration ────────────────────────────────────────
  /// Maximum physically plausible vehicle speed (km/h).
  /// This is NOT a legal limit — only used to discard obviously corrupt samples.
  /// Default: 280 km/h (covers supercars, race track use).
  final double maxPlausibleSpeedKmh;

  /// Maximum plausible acceleration (m/s²). Used to reject samples that imply
  /// an unrealistic speed change between consecutive points.
  /// Default: 8 m/s² (≈ 0.8 g, aggressive but possible).
  final double maxPlausibleAccelerationMps2;

  // ── Stationary dead-band ───────────────────────────────────────────────────
  /// Speed below which the vehicle is considered stationary (km/h).
  final double stationarySpeedThresholdKmh;

  /// If speed is below [stationarySpeedThresholdKmh] AND position jitter is
  /// within this radius, distance increment is clamped to 0.
  final double stationaryDistanceDeadbandMeters;

  // ── Stationary lock state machine ─────────────────────────────────────────
  /// Speed below which stationary lock entry is triggered (km/h).
  final double stationaryLockEntrySpeedKmh;

  /// Speed above which stationary lock exit is permitted (km/h).
  final double stationaryLockExitSpeedKmh;

  /// Number of consecutive stationary samples required to engage stationary lock.
  final int stationaryLockEntrySamples;

  /// Number of consecutive valid moving samples required to release stationary lock.
  final int stationaryLockExitSamples;

  /// Maximum acceptable accuracy (metres) for a sample to count towards releasing stationary lock.
  final double stationaryLockMaxAccuracyMeters;

  /// Minimum displacement (metres) between consecutive samples to count
  /// towards releasing stationary lock, and (separately, in
  /// [GpsQualityPipeline._computeTrustedSpeed]) the radius within which a
  /// reported/derived speed is distrusted as GPS noise rather than real
  /// movement.
  ///
  /// Keep this small. It gates the stationary-lock exit, so raising it
  /// silently rejects slow traffic: at 7 km/h with 1 Hz fixes a car covers
  /// only ~2 m per sample, and a 3 m bar means the lock never releases and
  /// the trip records nothing. Drift protection comes from the speed gate
  /// (>= [stationaryLockExitSpeedKmh]) and [stationaryLockExitSamples]
  /// consecutive samples, not from this distance.
  final double stationaryLockMinDisplacementMeters;

  // ── Distance accumulation ──────────────────────────────────────────────────
  /// Minimum distance increment (metres) before it contributes to total distance.
  /// Prevents floating-point noise accumulation.
  final double minimumDistanceIncrementMeters;

  // ── Route point sampling ───────────────────────────────────────────────────
  /// Minimum distance (metres) moved before a new route point is persisted.
  final double routeMinDistanceMeters;

  /// Maximum time between persisted route points regardless of distance.
  final Duration routeMaxInterval;

  /// Heading change (degrees) above which a point is persisted even if the
  /// minimum distance was not reached — preserves sharp corners.
  final double routeCornerHeadingDeltaDeg;

  // ── Heading ────────────────────────────────────────────────────────────────
  /// Speed (km/h) below which GPS heading is unreliable and should be ignored
  /// or held from the last valid reading.
  final double headingMinimumSpeedKmh;

  // ── Top speed confidence ───────────────────────────────────────────────────
  /// Number of consecutive readings a speed must be present in (within tolerance)
  /// before it is promoted to confirmed top speed.
  final int topSpeedConsistencyWindow;

  /// Speed tolerance band for top-speed consistency check (km/h).
  final double topSpeedConsistencyToleranceKmh;

  /// Minimum confidence score [0–1] required to confirm top speed.
  final double topSpeedMinimumConfidence;

  /// Maximum accuracy (metres) for a point to contribute to top-speed evidence.
  final double topSpeedMaxAccuracyMeters;

  // ── Smoothing (2-D Kalman) ─────────────────────────────────────────────────
  /// Process noise while there's no plausible-movement signal yet (parked or
  /// ambiguous) — low, so GPS jitter gets smoothed out rather than tracked.
  final double kalmanProcessNoise;

  /// Process noise once the raw platform speed plausibly indicates real
  /// vehicle movement (>= stationaryLockExitSpeedKmh). Deliberately much
  /// higher than [kalmanProcessNoise]: once movement is plausible, jitter
  /// suppression is no longer the priority — tracking the true position
  /// with minimal lag is, since lag directly undercounts distance.
  final double kalmanMovingProcessNoise;

  /// Measurement noise — how much we distrust raw GPS positions.
  final double kalmanMeasurementNoise;

  /// Maximum time gap after which the Kalman filter is reset (seconds).
  final double kalmanMaxGapSeconds;

  // ── Speed smoothing (EMA for display) ─────────────────────────────────────
  /// EMA alpha [0–1] for display speed. Smaller = more smoothing.
  final double displaySpeedEmaAlpha;

  // ── GPS gap handling ───────────────────────────────────────────────────────
  /// A time gap longer than this is considered a "GPS gap" event.
  final Duration gpsGapThreshold;

  /// Stale point threshold — a sample older than this relative to device
  /// clock is rejected.
  final Duration maxTimestampStaleness;

  // ── Moving time threshold ──────────────────────────────────────────────────
  /// Speed (km/h) above which the vehicle is considered "moving" for
  /// moving-time accumulation.
  final double movingTimeThresholdKmh;

  const GpsQualityConfig({
    this.maxAcceptedAccuracyMeters = 65.0,
    this.preferredAccuracyMeters = 20.0,
    this.maxTeleportImpliedSpeedKmh = 500.0,
    this.maxPlausibleSpeedKmh = 280.0,
    this.maxPlausibleAccelerationMps2 = 8.0,
    this.stationarySpeedThresholdKmh = 2.5,
    this.stationaryDistanceDeadbandMeters = 15.0,
    this.stationaryLockEntrySpeedKmh = 3.0,
    this.stationaryLockExitSpeedKmh = 3.5,
    this.stationaryLockEntrySamples = 2,
    this.stationaryLockExitSamples = 3,
    this.stationaryLockMaxAccuracyMeters =
        65.0, // raised from 35m — iOS urban GPS commonly reports 40-65m in dense areas
    this.stationaryLockMinDisplacementMeters = 1.0,
    this.minimumDistanceIncrementMeters = 0.5,
    this.routeMinDistanceMeters = 25.0,
    this.routeMaxInterval = const Duration(seconds: 12),
    this.routeCornerHeadingDeltaDeg = 25.0,
    this.headingMinimumSpeedKmh = 5.0,
    this.topSpeedConsistencyWindow = 3,
    this.topSpeedConsistencyToleranceKmh = 8.0,
    this.topSpeedMinimumConfidence = 0.60,
    this.topSpeedMaxAccuracyMeters = 25.0,
    this.kalmanProcessNoise = 1.0,
    this.kalmanMovingProcessNoise = 60.0,
    this.kalmanMeasurementNoise = 9.0,
    this.kalmanMaxGapSeconds = 15.0,
    this.displaySpeedEmaAlpha = 0.3,
    this.gpsGapThreshold = const Duration(seconds: 15),
    this.maxTimestampStaleness = const Duration(seconds: 30),
    this.movingTimeThresholdKmh = 3.0,
  });

  /// Build an instance from Remote Config override values.
  /// Only overrides fields for which a non-zero/non-null RC value is present.
  GpsQualityConfig applyRemoteOverrides({
    double? maxAccuracyM,
    double? maxPlausibleSpeedKmh,
    double? stationaryDeadbandM,
    double? topSpeedConfidenceMin,
    double? stationaryLockMaxAccuracyM,
  }) {
    final currentMaxSpeed = this.maxPlausibleSpeedKmh;
    return GpsQualityConfig(
      maxAcceptedAccuracyMeters: (maxAccuracyM != null && maxAccuracyM > 0)
          ? maxAccuracyM
          : maxAcceptedAccuracyMeters,
      preferredAccuracyMeters: preferredAccuracyMeters,
      maxTeleportImpliedSpeedKmh: maxTeleportImpliedSpeedKmh,
      maxPlausibleSpeedKmh:
          (maxPlausibleSpeedKmh != null && maxPlausibleSpeedKmh > 0)
          ? maxPlausibleSpeedKmh
          : currentMaxSpeed,
      maxPlausibleAccelerationMps2: maxPlausibleAccelerationMps2,
      stationarySpeedThresholdKmh: stationarySpeedThresholdKmh,
      stationaryDistanceDeadbandMeters:
          (stationaryDeadbandM != null && stationaryDeadbandM > 0)
          ? stationaryDeadbandM
          : stationaryDistanceDeadbandMeters,
      stationaryLockEntrySpeedKmh: stationaryLockEntrySpeedKmh,
      stationaryLockExitSpeedKmh: stationaryLockExitSpeedKmh,
      stationaryLockEntrySamples: stationaryLockEntrySamples,
      stationaryLockExitSamples: stationaryLockExitSamples,
      stationaryLockMaxAccuracyMeters:
          (stationaryLockMaxAccuracyM != null && stationaryLockMaxAccuracyM > 0)
          ? stationaryLockMaxAccuracyM
          : stationaryLockMaxAccuracyMeters,
      stationaryLockMinDisplacementMeters: stationaryLockMinDisplacementMeters,
      minimumDistanceIncrementMeters: minimumDistanceIncrementMeters,
      routeMinDistanceMeters: routeMinDistanceMeters,
      routeMaxInterval: routeMaxInterval,
      routeCornerHeadingDeltaDeg: routeCornerHeadingDeltaDeg,
      headingMinimumSpeedKmh: headingMinimumSpeedKmh,
      topSpeedConsistencyWindow: topSpeedConsistencyWindow,
      topSpeedConsistencyToleranceKmh: topSpeedConsistencyToleranceKmh,
      topSpeedMinimumConfidence:
          (topSpeedConfidenceMin != null && topSpeedConfidenceMin > 0)
          ? topSpeedConfidenceMin
          : topSpeedMinimumConfidence,
      topSpeedMaxAccuracyMeters: topSpeedMaxAccuracyMeters,
      kalmanProcessNoise: kalmanProcessNoise,
      kalmanMovingProcessNoise: kalmanMovingProcessNoise,
      kalmanMeasurementNoise: kalmanMeasurementNoise,
      kalmanMaxGapSeconds: kalmanMaxGapSeconds,
      displaySpeedEmaAlpha: displaySpeedEmaAlpha,
      gpsGapThreshold: gpsGapThreshold,
      maxTimestampStaleness: maxTimestampStaleness,
      movingTimeThresholdKmh: movingTimeThresholdKmh,
    );
  }

  /// Default configuration — safe for offline use.
  static const GpsQualityConfig defaults = GpsQualityConfig();
}

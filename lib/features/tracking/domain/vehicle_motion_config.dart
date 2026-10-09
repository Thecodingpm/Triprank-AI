// ignore_for_file: constant_identifier_names

/// Configuration and Remote Config key constants for the
/// [VehicleMotionPipeline] (Chunk 7 — Sensor Orientation pipeline).
///
/// All thresholds are named after the physical measurement they govern.
/// Every field has a unit comment so future readers do not need to guess.
///
/// VEHICLE-RELATIVE AXIS CONVENTION (used throughout the pipeline):
///   +X_vehicle = rightward   (positive lateral = right turn)
///   +Y_vehicle = forward     (positive longitudinal = acceleration)
///   +Z_vehicle = upward      (positive vertical = upward / compression)
///
/// GRAVITY constant:
///   1 G  = 9.80665 m/s²  (standard gravity, ISO 80000-3)
class VehicleMotionConfig {
  // ── Physical constant ──────────────────────────────────────────────────────
  static const double kGravity = 9.80665; // m/s² per 1 G

  // ── Sampling ───────────────────────────────────────────────────────────────
  /// Requested sensor sample interval in milliseconds.
  /// 50 ms = 20 Hz — sufficient for driving events, battery-friendly.
  final int sensorSampleIntervalMs;

  // ── Rolling buffer ─────────────────────────────────────────────────────────
  /// How many seconds of sensor samples to retain in the rolling buffer.
  /// Used for event duration analysis and confidence calculations.
  /// Memory = windowSeconds × (sampleHz × bytesPerSample) ≈ bounded.
  final int rollingWindowSeconds;

  // ── Low-pass filter (noise removal) ───────────────────────────────────────
  /// Alpha for the complementary / low-pass filter on sensor values.
  ///   alpha close to 1.0 = trust raw sensor more (less smoothing).
  ///   alpha close to 0.0 = heavily smoothed (more lag).
  final double lowPassAlpha;

  // ── Orientation / calibration ─────────────────────────────────────────────
  /// Minimum vehicle speed in km/h before GPS heading is used to calibrate
  /// the vehicle-forward axis.
  final double calibrationMinSpeedKmh;

  /// Minimum seconds of continuous stable straight motion before a calibration
  /// is accepted and orientation confidence is upgraded.
  final double calibrationMinDurationSeconds;

  /// Maximum heading-change per second (deg/s) allowed during a straight-line
  /// calibration segment.
  final double calibrationMaxHeadingChangeDegPerSec;

  /// Maximum gyroscope magnitude (rad/s) that counts as "stable" for
  /// calibration and phone-reorientation detection.
  final double calibrationMaxGyroMagnitude;

  /// Maximum lateral G that counts as "straight line" during calibration.
  /// Prevents calibrating while turning.
  final double calibrationMaxLateralG;

  /// Gyroscope magnitude (rad/s) above which a phone-handling or reorientation
  /// event is suspected and calibration confidence is degraded.
  final double reorientationGyroThreshold;

  /// If orientation confidence drops below this value, harsh events are
  /// suppressed to avoid false positives.
  final double minConfidenceForHarshEvents;

  // ── Braking event ──────────────────────────────────────────────────────────
  /// Entry threshold: longitudinal G must be more negative than this (m/s²)
  /// for a braking event to start.  ≈ -0.35 G.
  final double brakeEntryThresholdMps2;

  /// Exit threshold: longitudinal G must recover above this (m/s²) for the
  /// braking event to be considered finished.  ≈ -0.20 G.
  final double brakeExitThresholdMps2;

  // ── Acceleration event ─────────────────────────────────────────────────────
  /// Entry threshold: longitudinal G must exceed this (m/s²) for an
  /// acceleration event.  ≈ +0.30 G.
  final double accelEntryThresholdMps2;

  /// Exit threshold for acceleration event.  ≈ +0.15 G.
  final double accelExitThresholdMps2;

  // ── Cornering event ────────────────────────────────────────────────────────
  /// Entry threshold: |lateral G| must exceed this (m/s²).  ≈ 0.35 G.
  final double cornerEntryThresholdMps2;

  /// Exit threshold for cornering event.  ≈ 0.18 G.
  final double cornerExitThresholdMps2;

  /// Minimum vehicle speed in km/h for a cornering event to be accepted.
  /// Prevents stationary-spin false positives.
  final double cornerMinSpeedKmh;

  // ── Event duration ─────────────────────────────────────────────────────────
  /// Minimum milliseconds a braking signal must persist before emitting
  /// a DrivingEvent.  Rejects single-sample spikes.
  final int brakeMinDurationMs;

  /// Minimum milliseconds for acceleration events.
  final int accelMinDurationMs;

  /// Minimum milliseconds for cornering events.
  final int cornerMinDurationMs;

  // ── Pothole / bump ─────────────────────────────────────────────────────────
  /// Minimum vertical G that triggers a bump candidate flag.
  final double bumpVerticalGThreshold;

  /// Maximum duration (ms) of a vertical spike to still count as a bump
  /// rather than sustained vibration.
  final int bumpMaxDurationMs;

  // ── Cooldown ───────────────────────────────────────────────────────────────
  /// Minimum milliseconds between two events of the same type.
  /// Prevents rapid repeated triggers during a single continuous manoeuvre.
  final int eventCooldownMs;

  // ── GPS cross-check ────────────────────────────────────────────────────────
  /// Minimum GPS speed change (km/h) to confirm a braking or acceleration
  /// event from the sensor side.  If GPS speed stays flat while a large
  /// sensor deceleration is detected, confidence is reduced.
  final double gpsSpeedChangeConfirmationKmh;

  const VehicleMotionConfig({
    required this.sensorSampleIntervalMs,
    required this.rollingWindowSeconds,
    required this.lowPassAlpha,
    required this.calibrationMinSpeedKmh,
    required this.calibrationMinDurationSeconds,
    required this.calibrationMaxHeadingChangeDegPerSec,
    required this.calibrationMaxGyroMagnitude,
    required this.calibrationMaxLateralG,
    required this.reorientationGyroThreshold,
    required this.minConfidenceForHarshEvents,
    required this.brakeEntryThresholdMps2,
    required this.brakeExitThresholdMps2,
    required this.accelEntryThresholdMps2,
    required this.accelExitThresholdMps2,
    required this.cornerEntryThresholdMps2,
    required this.cornerExitThresholdMps2,
    required this.cornerMinSpeedKmh,
    required this.brakeMinDurationMs,
    required this.accelMinDurationMs,
    required this.cornerMinDurationMs,
    required this.bumpVerticalGThreshold,
    required this.bumpMaxDurationMs,
    required this.eventCooldownMs,
    required this.gpsSpeedChangeConfirmationKmh,
  });

  /// Production defaults.  All thresholds work without any network access.
  static const VehicleMotionConfig defaults = VehicleMotionConfig(
    sensorSampleIntervalMs: 50, // 20 Hz
    rollingWindowSeconds: 5,

    lowPassAlpha: 0.85, // mild smoothing, preserves real events

    calibrationMinSpeedKmh: 15.0,
    calibrationMinDurationSeconds: 3.0,
    calibrationMaxHeadingChangeDegPerSec: 3.0,
    calibrationMaxGyroMagnitude: 0.20, // rad/s
    calibrationMaxLateralG: 0.15, // G (≈ 1.47 m/s²)
    reorientationGyroThreshold: 1.0, // rad/s — phone pick-up / rotation

    minConfidenceForHarshEvents: 0.40,

    // -0.35 G entry, -0.20 G exit
    brakeEntryThresholdMps2: -3.43,
    brakeExitThresholdMps2: -1.96,

    // +0.30 G entry, +0.15 G exit
    accelEntryThresholdMps2: 2.94,
    accelExitThresholdMps2: 1.47,

    // 0.35 G entry, 0.18 G exit
    cornerEntryThresholdMps2: 3.43,
    cornerExitThresholdMps2: 1.77,
    cornerMinSpeedKmh: 15.0,

    brakeMinDurationMs: 300,
    accelMinDurationMs: 300,
    cornerMinDurationMs: 400,

    bumpVerticalGThreshold: 0.80, // G (≈ 7.8 m/s²)
    bumpMaxDurationMs: 250,

    eventCooldownMs: 2500,

    gpsSpeedChangeConfirmationKmh: 4.0,
  );

  /// Apply Remote Config overrides.  A null value means "keep default".
  VehicleMotionConfig applyRemoteOverrides({
    double? brakeEntryG,
    double? accelEntryG,
    double? cornerEntryG,
    int? minEventMs,
    double? calibrationMinSpeedKmh,
  }) {
    final g = VehicleMotionConfig.kGravity;
    return VehicleMotionConfig(
      sensorSampleIntervalMs: sensorSampleIntervalMs,
      rollingWindowSeconds: rollingWindowSeconds,
      lowPassAlpha: lowPassAlpha,
      calibrationMinSpeedKmh:
          calibrationMinSpeedKmh ?? this.calibrationMinSpeedKmh,
      calibrationMinDurationSeconds: calibrationMinDurationSeconds,
      calibrationMaxHeadingChangeDegPerSec:
          calibrationMaxHeadingChangeDegPerSec,
      calibrationMaxGyroMagnitude: calibrationMaxGyroMagnitude,
      calibrationMaxLateralG: calibrationMaxLateralG,
      reorientationGyroThreshold: reorientationGyroThreshold,
      minConfidenceForHarshEvents: minConfidenceForHarshEvents,
      brakeEntryThresholdMps2: brakeEntryG != null
          ? -(brakeEntryG * g)
          : brakeEntryThresholdMps2,
      brakeExitThresholdMps2: brakeExitThresholdMps2,
      accelEntryThresholdMps2: accelEntryG != null
          ? accelEntryG * g
          : accelEntryThresholdMps2,
      accelExitThresholdMps2: accelExitThresholdMps2,
      cornerEntryThresholdMps2: cornerEntryG != null
          ? cornerEntryG * g
          : cornerEntryThresholdMps2,
      cornerExitThresholdMps2: cornerExitThresholdMps2,
      cornerMinSpeedKmh: cornerMinSpeedKmh,
      brakeMinDurationMs: minEventMs != null
          ? (minEventMs * 1.2).round()
          : brakeMinDurationMs,
      accelMinDurationMs: minEventMs ?? accelMinDurationMs,
      cornerMinDurationMs: minEventMs != null
          ? (minEventMs * 1.3).round()
          : cornerMinDurationMs,
      bumpVerticalGThreshold: bumpVerticalGThreshold,
      bumpMaxDurationMs: bumpMaxDurationMs,
      eventCooldownMs: eventCooldownMs,
      gpsSpeedChangeConfirmationKmh: gpsSpeedChangeConfirmationKmh,
    );
  }
}

/// Remote Config key names for VehicleMotionPipeline.
abstract final class VehicleMotionRemoteConfigKeys {
  /// bool — enables V2 motion pipeline (defaults to false = legacy)
  static const String pipelineV2Enabled = 'vehicle_motion_pipeline_v2';

  /// double — braking G threshold (positive number; negated internally)
  static const String brakeGThreshold = 'motion_brake_g_threshold';

  /// double — acceleration G threshold
  static const String accelGThreshold = 'motion_accel_g_threshold';

  /// double — cornering G threshold
  static const String cornerGThreshold = 'motion_corner_g_threshold';

  /// int — minimum event duration in milliseconds
  static const String minEventMs = 'motion_min_event_ms';

  /// double — minimum speed km/h for calibration
  static const String calibrationMinSpeedKmh =
      'motion_calibration_min_speed_kmh';
}

// ──────────────────────────────────────────────────────────────────────────────
// Enumerations
// ──────────────────────────────────────────────────────────────────────────────

/// Orientation calibration state of the pipeline.
enum CalibrationState {
  /// No calibration has been performed this trip.
  uncalibrated,

  /// Actively accumulating evidence for a new calibration.
  calibrating,

  /// A reliable device-to-vehicle rotation is established.
  calibrated,

  /// Calibration was valid but phone-handling / orientation change degraded it.
  degraded,
}

/// Overall sensor quality classification.
enum MotionSensorQuality { excellent, good, degraded, unreliable }

/// Type of vehicle motion event detected.
enum VehicleMotionEventType {
  hardBraking,
  strongAcceleration,
  hardCorneringLeft,
  hardCorneringRight,
  bump,
}

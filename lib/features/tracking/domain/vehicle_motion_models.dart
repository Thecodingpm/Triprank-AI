import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';

// ──────────────────────────────────────────────────────────────────────────────
// Input model
// ──────────────────────────────────────────────────────────────────────────────

/// A single fused sample delivered to the [VehicleMotionPipeline].
///
/// Fields are in raw phone/device coordinates.  The pipeline transforms them
/// into vehicle-relative axes.
///
/// Only [userAccelX/Y/Z] (gravity-removed) and [gyroX/Y/Z] are required.
/// [gravityX/Y/Z] improves orientation estimation; omit with 0.0 if the
/// platform does not expose a separate gravity stream.
///
/// Field-naming follows Flutter sensors_plus conventions:
///   X — device screen's rightward axis
///   Y — device screen's upward axis
///   Z — device screen's outward (toward viewer) axis
class RawMotionSample {
  final DateTime timestamp;

  // ── User-acceleration (gravity already removed by OS) ─────────────────────
  final double userAccelX; // m/s²
  final double userAccelY; // m/s²
  final double userAccelZ; // m/s²

  // ── Gyroscope ─────────────────────────────────────────────────────────────
  final double gyroX; // rad/s — pitch rate
  final double gyroY; // rad/s — roll rate
  final double gyroZ; // rad/s — yaw rate

  // ── Gravity vector (optional; zero if unavailable) ────────────────────────
  /// Low-frequency gravity direction in device coordinates.
  /// If provided (non-zero magnitude), orientation estimation is improved.
  final double gravityX; // m/s²
  final double gravityY; // m/s²
  final double gravityZ; // m/s²

  // ── GPS context (optional; 0 / null if unavailable) ───────────────────────
  final double? gpsSpeedKmh;
  final double? gpsTrustedHeadingDeg;
  final bool gpsHeadingTrusted;

  const RawMotionSample({
    required this.timestamp,
    required this.userAccelX,
    required this.userAccelY,
    required this.userAccelZ,
    required this.gyroX,
    required this.gyroY,
    required this.gyroZ,
    this.gravityX = 0.0,
    this.gravityY = 0.0,
    this.gravityZ = 0.0,
    this.gpsSpeedKmh,
    this.gpsTrustedHeadingDeg,
    this.gpsHeadingTrusted = false,
  });

  /// Magnitude of the gravity vector (should be ≈ 9.807 when valid).
  double get gravityMagnitude {
    final gx = gravityX, gy = gravityY, gz = gravityZ;
    return _magnitude3(gx, gy, gz);
  }

  /// Magnitude of the user acceleration vector.
  double get userAccelMagnitude =>
      _magnitude3(userAccelX, userAccelY, userAccelZ);

  /// Magnitude of the angular velocity vector.
  double get gyroMagnitude => _magnitude3(gyroX, gyroY, gyroZ);

  static double _magnitude3(double a, double b, double c) {
    final sq = a * a + b * b + c * c;
    if (sq <= 0) return 0;
    // Newton-Raphson fast sqrt — avoids dart:math import in model layer
    double x = sq;
    double y = 1.0;
    for (int i = 0; i < 8; i++) {
      x = (x + y) / 2;
      y = sq / x;
    }
    return x;
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// Output model
// ──────────────────────────────────────────────────────────────────────────────

/// The pipeline's per-sample output in vehicle-relative coordinates.
///
/// AXIS CONVENTION (matches [VehicleMotionConfig] documentation):
///   longitudinalAccelMps2 > 0  → forward acceleration
///   longitudinalAccelMps2 < 0  → braking / deceleration
///   lateralAccelMps2 > 0       → rightward (positive = right turn force)
///   lateralAccelMps2 < 0       → leftward
///   verticalAccelMps2 > 0      → upward (bump → compresses suspension → +Z)
///   verticalAccelMps2 < 0      → downward
class VehicleMotionSample {
  final DateTime timestamp;

  // ── Vehicle-relative acceleration (m/s²) ──────────────────────────────────
  final double longitudinalAccelMps2;
  final double lateralAccelMps2;
  final double verticalAccelMps2;

  // ── Converted to G ────────────────────────────────────────────────────────
  final double longitudinalG;
  final double lateralG;
  final double verticalG;

  /// sqrt(longitudinal² + lateral² + vertical²) in G, excluding gravity.
  final double resultantG;

  // ── Display speed (smoothed EMA for UI) ───────────────────────────────────
  /// Smoothed longitudinal G suitable for live G-meter display.
  final double displayLongitudinalG;

  /// Smoothed lateral G suitable for live cornering indicator.
  final double displayLateralG;

  // ── Orientation / quality ─────────────────────────────────────────────────
  final CalibrationState calibrationState;

  /// 0.0–1.0 confidence in the current device-to-vehicle rotation.
  final double orientationConfidence;

  final MotionSensorQuality quality;

  /// True when calibration is stable enough to trust vehicle-axis values.
  bool get isOrientationStable =>
      calibrationState == CalibrationState.calibrated &&
      orientationConfidence >= 0.60;

  const VehicleMotionSample({
    required this.timestamp,
    required this.longitudinalAccelMps2,
    required this.lateralAccelMps2,
    required this.verticalAccelMps2,
    required this.longitudinalG,
    required this.lateralG,
    required this.verticalG,
    required this.resultantG,
    required this.displayLongitudinalG,
    required this.displayLateralG,
    required this.calibrationState,
    required this.orientationConfidence,
    required this.quality,
  });

  /// Convenience factory for a zero/idle sample (stationary, uncalibrated).
  factory VehicleMotionSample.zero(DateTime timestamp) => VehicleMotionSample(
    timestamp: timestamp,
    longitudinalAccelMps2: 0,
    lateralAccelMps2: 0,
    verticalAccelMps2: 0,
    longitudinalG: 0,
    lateralG: 0,
    verticalG: 0,
    resultantG: 0,
    displayLongitudinalG: 0,
    displayLateralG: 0,
    calibrationState: CalibrationState.uncalibrated,
    orientationConfidence: 0,
    quality: MotionSensorQuality.unreliable,
  );
}

// ──────────────────────────────────────────────────────────────────────────────
// Clean driving event
// ──────────────────────────────────────────────────────────────────────────────

/// A driving event produced by the V2 [VehicleMotionPipeline].
///
/// This is the canonical output consumed by scoring and recap.
class VehicleDrivingEvent {
  final String id;
  final VehicleMotionEventType type;
  final DateTime timestamp;
  final double? latitude;
  final double? longitude;

  /// Peak magnitude of the relevant G axis during the event.
  final double peakG;

  /// Duration of the sustained force signal in milliseconds.
  final int durationMs;

  /// Composite confidence 0.0–1.0 factoring orientation, GPS, duration.
  final double confidence;

  /// Human-readable summary for debugging / recap display.
  final String evidence;

  const VehicleDrivingEvent({
    required this.id,
    required this.type,
    required this.timestamp,
    this.latitude,
    this.longitude,
    required this.peakG,
    required this.durationMs,
    required this.confidence,
    required this.evidence,
  });

  bool get isHarsh =>
      type == VehicleMotionEventType.hardBraking ||
      type == VehicleMotionEventType.hardCorneringLeft ||
      type == VehicleMotionEventType.hardCorneringRight ||
      type == VehicleMotionEventType.strongAcceleration;
}

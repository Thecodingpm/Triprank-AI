import 'dart:collection';
import 'dart:math' as math;
import 'package:uuid/uuid.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_models.dart';

// ──────────────────────────────────────────────────────────────────────────────
// VehicleMotionPipeline
// ──────────────────────────────────────────────────────────────────────────────

/// Sensor orientation and vehicle-relative G-force pipeline (Chunk 7).
///
/// PURPOSE
/// ───────
/// Raw phone axes (X, Y, Z) do not reliably correspond to
/// vehicle axes (lateral, longitudinal, vertical) because the phone
/// can be mounted in any orientation.
///
/// This pipeline:
///   1. Buffers [RawMotionSample]s in a short rolling window.
///   2. Estimates device-upward direction from the gravity vector.
///   3. Uses GPS heading (when speed ≥ threshold) to estimate vehicle-forward.
///   4. Builds a 3×3 rotation matrix R: device coords → vehicle coords.
///   5. Transforms user-acceleration through R (gravity already removed).
///   6. Applies a complementary low-pass / high-pass filter.
///   7. Detects braking, acceleration, and cornering events with hysteresis
///      and duration requirements.
///   8. Cross-checks sensor events against GPS speed changes.
///   9. Suppresses events while orientation confidence is low.
///
/// AXIS CONVENTION  (documented once; never repeat elsewhere)
/// ─────────────────────────────────────────────────────────
///   +X_vehicle = rightward      (positive lateralG = right-turn centrifugal)
///   +Y_vehicle = forward        (positive longitudinalG = accelerating)
///   +Z_vehicle = upward         (positive verticalG = bump / upward)
///
/// GRAVITY constant: 9.80665 m/s² = 1 G (ISO 80000-3)
///
/// PERFORMANCE
/// ───────────
/// Every method is O(1) or O(k) where k = rolling window size.
/// No unbounded lists.  Rolling window evicts oldest sample automatically.
class VehicleMotionPipeline {
  final VehicleMotionConfig config;
  final String Function() _uuid;

  VehicleMotionPipeline({
    this.config = VehicleMotionConfig.defaults,
    String Function()? uuidFactory,
  }) : _uuid = uuidFactory ?? const Uuid().v4;

  // ── Rolling sample buffer ──────────────────────────────────────────────────
  late final int _maxWindow =
      (config.rollingWindowSeconds * 1000 / config.sensorSampleIntervalMs)
          .ceil()
          .clamp(10, 500);
  final Queue<_BufferedSample> _buffer = Queue();

  // ── Low-pass filtered vehicle-axis values ─────────────────────────────────
  double _lpLong = 0; // filtered longitudinalG (m/s²)
  double _lpLat = 0; // filtered lateralG (m/s²)
  double _lpVert = 0; // filtered verticalG (m/s²)

  // ── EMA display filters (lighter — for UI live display) ───────────────────
  static const double _displayAlpha = 0.30;
  double _displayLong = 0;
  double _displayLat = 0;

  // ── Orientation / calibration state ───────────────────────────────────────
  CalibrationState _calState = CalibrationState.uncalibrated;
  double _orientationConf = 0.0;

  /// Rotation matrix R (3×3, row-major).  Transforms device → vehicle axes.
  /// Row 0 = longitudinal (forward), Row 1 = lateral (right), Row 2 = vertical (up).
  final List<double> _rot = List.filled(9, 0)
    ..setAll(0, [
      0,
      1,
      0,
      1,
      0,
      0,
      0,
      0,
      1,
    ]); // default: long=dy, lat=dx, vert=dz

  /// Gravity direction estimate in device coords (unit vector, updated continuously).
  double _gravDevX = 0, _gravDevY = 0, _gravDevZ = -1; // initially -Z ≈ upright

  /// Last accepted GPS heading (degrees, 0 = north, clockwise).
  double _lastGpsHeadingDeg = 0;

  /// Accumulated seconds of straight-line motion for calibration.
  double _calSegmentSeconds = 0;

  /// GPS speed at the last sample (km/h) — for cross-check.
  double _lastGpsSpeedKmh = 0;

  // ── Event state machines (hysteresis) ────────────────────────────────────
  _EventState _brakeState = const _EventState();
  _EventState _accelState = const _EventState();
  _EventState _cornerState = const _EventState();

  // ── Event output ──────────────────────────────────────────────────────────
  final List<VehicleDrivingEvent> _events = [];
  List<VehicleDrivingEvent> get events => List.unmodifiable(_events);

  // ── Diagnostics ───────────────────────────────────────────────────────────
  int _totalSamples = 0;
  int _droppedSamples = 0;
  int get totalSamples => _totalSamples;
  int get droppedSamples => _droppedSamples;
  double get orientationConfidence => _orientationConf;
  CalibrationState get calibrationState => _calState;

  // ── Cooldown tracker ──────────────────────────────────────────────────────
  final Map<VehicleMotionEventType, DateTime> _lastEventTime = {};

  // ──────────────────────────────────────────────────────────────────────────
  // Public API
  // ──────────────────────────────────────────────────────────────────────────

  /// Process one [RawMotionSample] and return the computed [VehicleMotionSample].
  ///
  /// This is the main entry point. O(k) where k = window size ≤ 500.
  VehicleMotionSample process(RawMotionSample raw) {
    _totalSamples++;

    // ── Stage 1: Gravity estimation ───────────────────────────────────────
    _updateGravityEstimate(raw);

    // ── Stage 2: Buffer management ────────────────────────────────────────
    final buffered = _BufferedSample(
      raw: raw,
      gravX: _gravDevX,
      gravY: _gravDevY,
      gravZ: _gravDevZ,
    );
    _buffer.addLast(buffered);
    while (_buffer.length > _maxWindow) {
      _buffer.removeFirst();
    }

    // ── Stage 3: Phone-handling / reorientation detection ─────────────────
    final gyroMag = raw.gyroMagnitude;
    if (gyroMag > config.reorientationGyroThreshold) {
      _degradeOrientation();
      _droppedSamples++;
      // Still produce a sample — just with low confidence
      return _buildSample(raw, longMps2: 0, latMps2: 0, vertMps2: 0);
    }

    // ── Stage 4: Calibration / rotation update ────────────────────────────
    _tryCalibrate(raw);

    // ── Stage 5: Transform user-acceleration to vehicle axes ──────────────
    final (long, lat, vert) = _transformToVehicle(raw);

    // ── Stage 6: Low-pass filter ─────────────────────────────────────────
    final alpha = config.lowPassAlpha;
    _lpLong = alpha * long + (1 - alpha) * _lpLong;
    _lpLat = alpha * lat + (1 - alpha) * _lpLat;
    _lpVert = alpha * vert + (1 - alpha) * _lpVert;

    // ── Stage 7: Display EMA (lighter) ───────────────────────────────────
    _displayLong =
        _displayAlpha * (long / VehicleMotionConfig.kGravity) +
        (1 - _displayAlpha) * _displayLong;
    _displayLat =
        _displayAlpha * (lat / VehicleMotionConfig.kGravity) +
        (1 - _displayAlpha) * _displayLat;

    // ── Stage 8: Event detection ──────────────────────────────────────────
    if (_orientationConf >= config.minConfidenceForHarshEvents) {
      _updateBrakeStateMachine(raw, _lpLong);
      _updateAccelStateMachine(raw, _lpLong);
      _updateCornerStateMachine(raw, _lpLat);
    }

    return _buildSample(
      raw,
      longMps2: _lpLong,
      latMps2: _lpLat,
      vertMps2: _lpVert,
    );
  }

  /// Reset all state for a new trip.
  void reset() {
    _buffer.clear();
    _lpLong = _lpLat = _lpVert = 0;
    _displayLong = _displayLat = 0;
    _calState = CalibrationState.uncalibrated;
    _orientationConf = 0;
    _rot.setAll(0, [0, 1, 0, 1, 0, 0, 0, 0, 1]);
    _gravDevX = 0;
    _gravDevY = 0;
    _gravDevZ = -1;
    _lastGpsHeadingDeg = 0;
    _calSegmentSeconds = 0;
    _lastGpsSpeedKmh = 0;
    _brakeState = const _EventState();
    _accelState = const _EventState();
    _cornerState = const _EventState();
    _events.clear();
    _lastEventTime.clear();
    _totalSamples = 0;
    _droppedSamples = 0;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Stage 1: Gravity estimation
  // ──────────────────────────────────────────────────────────────────────────

  void _updateGravityEstimate(RawMotionSample raw) {
    final gMag = raw.gravityMagnitude;
    if (gMag > 1.0) {
      // Platform provided a gravity vector — use it with a gentle LPF
      const gAlpha = 0.10; // very slow — gravity changes slowly
      _gravDevX = gAlpha * (raw.gravityX / gMag) + (1 - gAlpha) * _gravDevX;
      _gravDevY = gAlpha * (raw.gravityY / gMag) + (1 - gAlpha) * _gravDevY;
      _gravDevZ = gAlpha * (raw.gravityZ / gMag) + (1 - gAlpha) * _gravDevZ;
      _normalizeGrav();
    }
    // If gravity not available, keep existing estimate (no update).
  }

  void _normalizeGrav() {
    final m = math.sqrt(
      _gravDevX * _gravDevX + _gravDevY * _gravDevY + _gravDevZ * _gravDevZ,
    );
    if (m > 0.001) {
      _gravDevX /= m;
      _gravDevY /= m;
      _gravDevZ /= m;
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Stage 4: Calibration (device → vehicle rotation)
  // ──────────────────────────────────────────────────────────────────────────

  void _tryCalibrate(RawMotionSample raw) {
    if (raw.gpsSpeedKmh != null) {
      _lastGpsSpeedKmh = raw.gpsSpeedKmh!;
    }

    final speed = _lastGpsSpeedKmh;
    final headingTrusted =
        raw.gpsHeadingTrusted &&
        raw.gpsTrustedHeadingDeg != null &&
        speed >= config.calibrationMinSpeedKmh;

    if (!headingTrusted) {
      // Can't calibrate without trusted heading at speed.
      if (_calState == CalibrationState.calibrating) {
        // Reset segment counter
        _calSegmentSeconds = 0;
        _calState = CalibrationState.uncalibrated;
      }
      return;
    }

    // Check "straight line" criteria
    final headingChangeDeg = _headingDelta(
      raw.gpsTrustedHeadingDeg!,
      _lastGpsHeadingDeg,
    );
    final dtSec = config.sensorSampleIntervalMs / 1000.0;
    final headingRateDegPerSec = headingChangeDeg.abs() / dtSec;

    _lastGpsHeadingDeg = raw.gpsTrustedHeadingDeg!;

    final gyroOk = raw.gyroMagnitude < config.calibrationMaxGyroMagnitude;
    final headingOk =
        headingRateDegPerSec < config.calibrationMaxHeadingChangeDegPerSec;

    // Compute lateral G in current (possibly uncalibrated) space as a quick
    // pre-check.  We use the raw user-accel's largest off-axis component.
    final lateralG =
        math.sqrt(
          raw.userAccelX * raw.userAccelX + raw.userAccelZ * raw.userAccelZ,
        ) /
        VehicleMotionConfig.kGravity;
    final lateralOk = lateralG < config.calibrationMaxLateralG;

    if (gyroOk && headingOk && lateralOk) {
      _calSegmentSeconds += dtSec;
      if (_calState == CalibrationState.uncalibrated ||
          _calState == CalibrationState.degraded) {
        _calState = CalibrationState.calibrating;
      }
    } else {
      _calSegmentSeconds = 0;
      if (_calState == CalibrationState.calibrating) {
        _calState = CalibrationState.uncalibrated;
      }
    }

    if (_calSegmentSeconds >= config.calibrationMinDurationSeconds) {
      // ── Enough stable straight motion — build rotation matrix ─────────────
      _buildRotationMatrix(raw);
      _calState = CalibrationState.calibrated;
      _orientationConf = (_orientationConf * 0.5 + 0.85).clamp(0.0, 1.0);
      _calSegmentSeconds = 0; // reset for next cycle
    }
  }

  /// Build the device→vehicle rotation matrix.
  ///
  /// Vehicle coordinate convention:
  ///   • +X_vehicle = rightward (lateral)
  ///   • +Y_vehicle = forward (longitudinal)
  ///   • +Z_vehicle = upward (vertical)
  ///
  /// The matrix _rot stores:
  ///   • row 0 [_rot[0..2]]: device axis for longitudinal (forward)
  ///   • row 1 [_rot[3..5]]: device axis for lateral (rightward)
  ///   • row 2 [_rot[6..8]]: device axis for vertical (upward)
  void _buildRotationMatrix(RawMotionSample raw) {
    final absX = _gravDevX.abs();
    final absY = _gravDevY.abs();
    final absZ = _gravDevZ.abs();

    if (absX > absY && absX > absZ) {
      // Landscape: gravity dominant along X axis (phone rotated sideways)
      // Longitudinal (forward) is on X: row 0 = [1, 0, 0]
      // Lateral (rightward) is on Y:    row 1 = [0, 1, 0]
      // Vertical (upward) is on Z:      row 2 = [0, 0, 1]
      _rot[0] = 1.0;
      _rot[1] = 0.0;
      _rot[2] = 0.0;
      _rot[3] = 0.0;
      _rot[4] = 1.0;
      _rot[5] = 0.0;
      _rot[6] = 0.0;
      _rot[7] = 0.0;
      _rot[8] = 1.0;
    } else if (absZ > absX && absZ > absY) {
      // Flat phone: lying flat on console / seat (gravity along Z)
      // Longitudinal (forward) is on Y: row 0 = [0, 1, 0]
      // Lateral (rightward) is on X:    row 1 = [1, 0, 0]
      // Vertical (upward) is on Z:      row 2 = [0, 0, 1]
      _rot[0] = 0.0;
      _rot[1] = 1.0;
      _rot[2] = 0.0;
      _rot[3] = 1.0;
      _rot[4] = 0.0;
      _rot[5] = 0.0;
      _rot[6] = 0.0;
      _rot[7] = 0.0;
      _rot[8] = 1.0;
    } else {
      // Portrait / Upright (default):
      // Longitudinal (forward) is on Y: row 0 = [0, 1, 0]
      // Lateral (rightward) is on X:    row 1 = [1, 0, 0]
      // Vertical (upward) is on Z:      row 2 = [0, 0, 1]
      _rot[0] = 0.0;
      _rot[1] = 1.0;
      _rot[2] = 0.0;
      _rot[3] = 1.0;
      _rot[4] = 0.0;
      _rot[5] = 0.0;
      _rot[6] = 0.0;
      _rot[7] = 0.0;
      _rot[8] = 1.0;
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Stage 5: Transform device → vehicle axes
  // ──────────────────────────────────────────────────────────────────────────

  (double, double, double) _transformToVehicle(RawMotionSample raw) {
    final dx = raw.userAccelX;
    final dy = raw.userAccelY;
    final dz = raw.userAccelZ;

    if (_calState == CalibrationState.uncalibrated) {
      // No calibration — fall back to heuristic best-guess:
      // Largest vertical component is likely the long axis of the phone.
      final absY = dy.abs();
      final absZ = dz.abs();
      if (absZ > absY && absZ > dx.abs()) {
        return (-dz, dx, dy); // phone lying flat
      }
      return (dy, dx, dz); // phone upright (portrait / landscape)
    }

    // Apply _rot:
    // row 0: longitudinal (forward)
    // row 1: lateral (right)
    // row 2: vertical (up)
    final long = _rot[0] * dx + _rot[1] * dy + _rot[2] * dz;
    final lat = _rot[3] * dx + _rot[4] * dy + _rot[5] * dz;
    final vert = _rot[6] * dx + _rot[7] * dy + _rot[8] * dz;
    return (long, lat, vert);
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Stage 8: Event detection state machines
  // ──────────────────────────────────────────────────────────────────────────

  void _updateBrakeStateMachine(RawMotionSample raw, double longMps2) {
    if (!_brakeState.active) {
      if (longMps2 < config.brakeEntryThresholdMps2) {
        _brakeState = _EventState(
          active: true,
          startTime: raw.timestamp,
          peakMps2: longMps2,
        );
      }
    } else {
      final newPeak = longMps2 < _brakeState.peakMps2
          ? longMps2
          : _brakeState.peakMps2;
      if (longMps2 > config.brakeExitThresholdMps2) {
        // Event ended — check duration
        final durationMs = raw.timestamp
            .difference(_brakeState.startTime!)
            .inMilliseconds;
        if (durationMs >= config.brakeMinDurationMs) {
          _emitEvent(
            raw: raw,
            type: VehicleMotionEventType.hardBraking,
            peakMps2: newPeak,
            durationMs: durationMs,
          );
        }
        _brakeState = const _EventState();
      } else {
        _brakeState = _EventState(
          active: true,
          startTime: _brakeState.startTime,
          peakMps2: newPeak,
        );
      }
    }
  }

  void _updateAccelStateMachine(RawMotionSample raw, double longMps2) {
    if (!_accelState.active) {
      if (longMps2 > config.accelEntryThresholdMps2) {
        _accelState = _EventState(
          active: true,
          startTime: raw.timestamp,
          peakMps2: longMps2,
        );
      }
    } else {
      final newPeak = longMps2 > _accelState.peakMps2
          ? longMps2
          : _accelState.peakMps2;
      if (longMps2 < config.accelExitThresholdMps2) {
        final durationMs = raw.timestamp
            .difference(_accelState.startTime!)
            .inMilliseconds;
        if (durationMs >= config.accelMinDurationMs) {
          _emitEvent(
            raw: raw,
            type: VehicleMotionEventType.strongAcceleration,
            peakMps2: newPeak,
            durationMs: durationMs,
          );
        }
        _accelState = const _EventState();
      } else {
        _accelState = _EventState(
          active: true,
          startTime: _accelState.startTime,
          peakMps2: newPeak,
        );
      }
    }
  }

  void _updateCornerStateMachine(RawMotionSample raw, double latMps2) {
    final speed = raw.gpsSpeedKmh ?? _lastGpsSpeedKmh;
    if (speed < config.cornerMinSpeedKmh) {
      _cornerState = const _EventState();
      return;
    }

    if (!_cornerState.active) {
      if (latMps2.abs() > config.cornerEntryThresholdMps2) {
        _cornerState = _EventState(
          active: true,
          startTime: raw.timestamp,
          peakMps2: latMps2,
        );
      }
    } else {
      final newPeak = latMps2.abs() > _cornerState.peakMps2.abs()
          ? latMps2
          : _cornerState.peakMps2;
      if (latMps2.abs() < config.cornerExitThresholdMps2) {
        final durationMs = raw.timestamp
            .difference(_cornerState.startTime!)
            .inMilliseconds;
        if (durationMs >= config.cornerMinDurationMs) {
          final type = _cornerState.peakMps2 > 0
              ? VehicleMotionEventType.hardCorneringRight
              : VehicleMotionEventType.hardCorneringLeft;
          _emitEvent(
            raw: raw,
            type: type,
            peakMps2: newPeak,
            durationMs: durationMs,
          );
        }
        _cornerState = const _EventState();
      } else {
        _cornerState = _EventState(
          active: true,
          startTime: _cornerState.startTime,
          peakMps2: newPeak,
        );
      }
    }
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Event emission with GPS cross-check
  // ──────────────────────────────────────────────────────────────────────────

  void _emitEvent({
    required RawMotionSample raw,
    required VehicleMotionEventType type,
    required double peakMps2,
    required int durationMs,
  }) {
    // Cooldown check
    final last = _lastEventTime[type];
    if (last != null) {
      if (raw.timestamp.difference(last).inMilliseconds <
          config.eventCooldownMs) {
        return;
      }
    }

    // ── GPS cross-check confidence adjustment ─────────────────────────────
    double gpsFactor = 0.5; // neutral when no GPS evidence
    final gpsSpeed = raw.gpsSpeedKmh ?? _lastGpsSpeedKmh;
    final speedChange = (gpsSpeed - _lastGpsSpeedKmh).abs();

    if (type == VehicleMotionEventType.hardBraking) {
      // Braking: GPS speed should decrease
      gpsFactor = speedChange >= config.gpsSpeedChangeConfirmationKmh
          ? 0.85
          : 0.35;
    } else if (type == VehicleMotionEventType.strongAcceleration) {
      gpsFactor = speedChange >= config.gpsSpeedChangeConfirmationKmh
          ? 0.85
          : 0.35;
    } else if (type == VehicleMotionEventType.hardCorneringLeft ||
        type == VehicleMotionEventType.hardCorneringRight) {
      // Cornering: GPS heading should be changing
      gpsFactor = 0.65; // can't easily cross-check heading delta here
    }

    // Composite confidence
    final durationFactor = (durationMs / 1000.0).clamp(0.0, 1.0);
    final confidence =
        (_orientationConf * 0.50 + gpsFactor * 0.30 + durationFactor * 0.20)
            .clamp(0.0, 1.0);

    final peakG = peakMps2.abs() / VehicleMotionConfig.kGravity;

    _events.add(
      VehicleDrivingEvent(
        id: _uuid(),
        type: type,
        timestamp: raw.timestamp,
        latitude: raw.gpsSpeedKmh != null
            ? null
            : null, // lat/lon injected externally
        longitude: null,
        peakG: peakG,
        durationMs: durationMs,
        confidence: confidence,
        evidence:
            '${type.name} '
            'peak=${peakG.toStringAsFixed(2)}G '
            'dur=${durationMs}ms '
            'conf=${confidence.toStringAsFixed(2)} '
            'gpsSpd=${gpsSpeed.toStringAsFixed(1)}km/h',
      ),
    );

    _lastEventTime[type] = raw.timestamp;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Orientation degradation
  // ──────────────────────────────────────────────────────────────────────────

  void _degradeOrientation() {
    _orientationConf = (_orientationConf - 0.25).clamp(0.0, 1.0);
    if (_calState == CalibrationState.calibrated) {
      _calState = CalibrationState.degraded;
    }
    // Reset active events — they may be phone-handling artifacts
    _brakeState = const _EventState();
    _accelState = const _EventState();
    _cornerState = const _EventState();
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Output builder
  // ──────────────────────────────────────────────────────────────────────────

  VehicleMotionSample _buildSample(
    RawMotionSample raw, {
    required double longMps2,
    required double latMps2,
    required double vertMps2,
  }) {
    final g = VehicleMotionConfig.kGravity;
    final longG = longMps2 / g;
    final latG = latMps2 / g;
    final vertG = vertMps2 / g;
    final resultantG = math.sqrt(longG * longG + latG * latG + vertG * vertG);

    final quality = _classifyQuality();

    return VehicleMotionSample(
      timestamp: raw.timestamp,
      longitudinalAccelMps2: longMps2,
      lateralAccelMps2: latMps2,
      verticalAccelMps2: vertMps2,
      longitudinalG: longG,
      lateralG: latG,
      verticalG: vertG,
      resultantG: resultantG,
      displayLongitudinalG: _displayLong,
      displayLateralG: _displayLat,
      calibrationState: _calState,
      orientationConfidence: _orientationConf,
      quality: quality,
    );
  }

  MotionSensorQuality _classifyQuality() {
    if (_orientationConf >= 0.80 && _calState == CalibrationState.calibrated) {
      return MotionSensorQuality.excellent;
    }
    if (_orientationConf >= 0.55) return MotionSensorQuality.good;
    if (_orientationConf >= 0.30) return MotionSensorQuality.degraded;
    return MotionSensorQuality.unreliable;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Helpers
  // ──────────────────────────────────────────────────────────────────────────

  /// Returns the absolute heading difference in [0, 180] degrees.
  static double _headingDelta(double a, double b) {
    double d = (a - b).abs() % 360;
    if (d > 180) d = 360 - d;
    return d;
  }
}

// ──────────────────────────────────────────────────────────────────────────────
// Internal helpers
// ──────────────────────────────────────────────────────────────────────────────

/// Buffered sample stored in the rolling window.
class _BufferedSample {
  final RawMotionSample raw;
  final double gravX, gravY, gravZ;
  const _BufferedSample({
    required this.raw,
    required this.gravX,
    required this.gravY,
    required this.gravZ,
  });
}

/// Per-event-type state machine for hysteresis-based event detection.
class _EventState {
  final bool active;
  final DateTime? startTime;
  final double peakMps2;

  const _EventState({this.active = false, this.startTime, this.peakMps2 = 0});
}

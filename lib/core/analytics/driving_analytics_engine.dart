import 'dart:math';
import 'package:trip_pulse_ai/core/constants/app_constants.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/gps/gps_service.dart';
import 'package:trip_pulse_ai/core/sensors/models/sensor_data.dart';
import 'package:trip_pulse_ai/core/sensors/sensor_data_processor.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_models.dart';
import 'package:uuid/uuid.dart';

/// Detects driving behavior events from accelerometer, gyroscope, and GPS
/// data, then computes five behavior scores:
///
/// - **smoothness_score** — jerk (rate of change of acceleration) variance
/// - **braking_score** — harsh braking + sudden stop event penalties
/// - **acceleration_score** — harsh acceleration event penalties
/// - **cornering_score** — sharp turn event penalties
/// - **stability_score** — gyroscope variance (body roll/pitch/yaw stability)
class DrivingAnalyticsEngine {
  final List<GpsPoint> _gpsPoints = [];
  final List<DrivingEvent> _events = [];
  final _uuid = const Uuid();

  final SensorDataProcessor _processor = SensorDataProcessor();

  DateTime? _tripStart;
  double _maxSpeed = 0;

  // ── Cooldown tracking (prevents duplicate events) ──
  final Map<DrivingEventType, DateTime> _lastEventTime = {};

  // ── O(1) Streaming accumulators for score computation ──
  int _jerkCount = 0;
  double _jerkSum = 0.0;
  double _jerkSumSq = 0.0;

  int _gyroCount = 0;
  double _gyroSum = 0.0;
  double _gyroSumSq = 0.0;

  double _prevGpsSpeedMs = 0;
  GpsPoint? _prevGpsPoint;

  /// When true, the calibrated V2 motion pipeline owns braking/accel/cornering
  /// events, so the fallback GPS-delta heuristic is suppressed to prevent
  /// false positives from GPS speed jitter on highway cruise control.
  bool suppressGpsMotionEvents = false;

  int _consecutiveGpsBrakeSamples = 0;
  int _consecutiveGpsAccelSamples = 0;

  List<DrivingEvent> get events => List.unmodifiable(_events);
  List<GpsPoint> get gpsPoints => List.unmodifiable(_gpsPoints);

  // ═══════════════════════════════════════════════════════════
  // Public API
  // ═══════════════════════════════════════════════════════════

  void startTrip() {
    _gpsPoints.clear();
    _events.clear();
    _lastEventTime.clear();
    _jerkCount = 0;
    _jerkSum = 0.0;
    _jerkSumSq = 0.0;
    _gyroCount = 0;
    _gyroSum = 0.0;
    _gyroSumSq = 0.0;
    _processor.reset();
    _tripStart = DateTime.now();
    _maxSpeed = 0;
    _prevGpsSpeedMs = 0;
    _prevGpsPoint = null;
    _consecutiveGpsBrakeSamples = 0;
    _consecutiveGpsAccelSamples = 0;
  }

  /// Alias for [startTrip] — clears all accumulated data without starting
  /// a new trip. Used when a trip is discarded mid-session.
  void reset() => startTrip();

  void addGpsPoint(GpsPoint point) {
    _gpsPoints.add(point);
    // Outlier protection: Only update maxSpeed if GPS accuracy is solid (<= 25m)
    // and speed is realistic (<= 250 km/h). Eliminates tunnel/multipath glitch spikes.
    if (point.accuracy <= 25.0 &&
        point.speedKmh > _maxSpeed &&
        point.speedKmh <= AppConstants.maxReasonableSpeedKmh) {
      _maxSpeed = point.speedKmh;
    }
    _checkGpsAccelerationAndBraking(point);
    _prevGpsSpeedMs = point.speed;
    _prevGpsPoint = point;
  }

  void addSensorData(SensorData data) {
    // Process through sliding-window processor
    final snapshot = _processor.process(data);

    // Collect streaming jerk statistics for smoothness scoring (O(1) memory)
    _jerkCount++;
    _jerkSum += snapshot.jerk;
    _jerkSumSq += snapshot.jerk * snapshot.jerk;

    // Collect streaming gyro statistics for stability scoring (O(1) memory)
    _gyroCount++;
    _gyroSum += snapshot.gyroMagnitude;
    _gyroSumSq += snapshot.gyroMagnitude * snapshot.gyroMagnitude;

    // Detect events from processed data
    _detectBehaviorEvents(snapshot, data);
  }

  /// Accept a clean [VehicleDrivingEvent] from the V2 motion pipeline and
  /// convert it into a [DrivingEvent] consumed by score computation.
  ///
  /// This is called by [TripRecordingViewModel._onSensorV2Update] when
  /// [vehicle_motion_pipeline_v2] is enabled.  The legacy [addSensorData]
  /// path is bypassed while V2 is active.
  void addVehicleDrivingEvent(VehicleDrivingEvent ve) {
    final lat = _gpsPoints.isNotEmpty ? _gpsPoints.last.latitude : 0.0;
    final lon = _gpsPoints.isNotEmpty ? _gpsPoints.last.longitude : 0.0;

    DrivingEventType? legacyType;
    switch (ve.type) {
      case VehicleMotionEventType.hardBraking:
        legacyType = DrivingEventType.harshBraking;
      case VehicleMotionEventType.strongAcceleration:
        legacyType = DrivingEventType.harshAcceleration;
      case VehicleMotionEventType.hardCorneringLeft:
      case VehicleMotionEventType.hardCorneringRight:
        legacyType = DrivingEventType.sharpTurn;
      case VehicleMotionEventType.bump:
        return; // bumps do not map to a legacy event type
    }

    // Use existing cooldown / deduplication via _emitEvent
    _emitEvent(
      type: legacyType,
      lat: lat,
      lon: lon,
      intensity: (ve.peakG / 1.0).clamp(0.0, 1.0),
      timestamp: ve.timestamp,
      description: ve.evidence,
    );
  }

  // ═══════════════════════════════════════════════════════════
  // Event Detection
  // ═══════════════════════════════════════════════════════════

  void _detectBehaviorEvents(SensorSnapshot snapshot, SensorData raw) {
    final lat = _gpsPoints.isNotEmpty ? _gpsPoints.last.latitude : 0.0;
    final lon = _gpsPoints.isNotEmpty ? _gpsPoints.last.longitude : 0.0;
    final currentSpeed = _gpsPoints.isNotEmpty ? _gpsPoints.last.speedKmh : 0.0;

    // Road bump immunity: Real braking requires vehicle speed > 10 km/h
    // and confirmed speed reduction from GPS. A pothole/seam on cruise control is ignored.
    final isGpsDecelerating =
        _gpsPoints.length >= 2 &&
        (_gpsPoints.last.speed <
            _prevGpsSpeedMs - 1.5); // speed dropped by > 5.4 km/h

    // ── Hard braking ──
    if (raw.forwardAcceleration < AppConstants.harshBrakingThreshold &&
        currentSpeed > 15.0 &&
        isGpsDecelerating) {
      _emitEvent(
        type: DrivingEventType.harshBraking,
        lat: lat,
        lon: lon,
        intensity: min(
          1.0,
          raw.forwardAcceleration.abs() /
              AppConstants.harshBrakingThreshold.abs() /
              2,
        ),
        timestamp: raw.timestamp,
        description: '${raw.forwardAcceleration.toStringAsFixed(1)} m/s²',
      );
    }

    // ── Hard acceleration ──
    if (raw.forwardAcceleration > AppConstants.harshAccelerationThreshold &&
        currentSpeed > 10.0) {
      _emitEvent(
        type: DrivingEventType.harshAcceleration,
        lat: lat,
        lon: lon,
        intensity: min(
          1.0,
          raw.forwardAcceleration / AppConstants.harshAccelerationThreshold / 2,
        ),
        timestamp: raw.timestamp,
        description: '${raw.forwardAcceleration.toStringAsFixed(1)} m/s²',
      );
    }

    // ── Sharp turn (must be at speed > 20 km/h with confirmed yaw) ──
    if (raw.lateralAcceleration.abs() > AppConstants.sharpTurnThreshold &&
        currentSpeed > 20.0 &&
        raw.gyroscopeZ.abs() > 0.35) {
      _emitEvent(
        type: DrivingEventType.sharpTurn,
        lat: lat,
        lon: lon,
        intensity: min(
          1.0,
          raw.lateralAcceleration.abs() / AppConstants.sharpTurnThreshold / 2,
        ),
        timestamp: raw.timestamp,
        description: '${raw.lateralAcceleration.toStringAsFixed(1)} m/s²',
      );
    }

    // ── Sudden stop (sensor-based: extreme deceleration with GPS confirmation) ──
    if (raw.forwardAcceleration < AppConstants.suddenStopThreshold &&
        currentSpeed > 15.0 &&
        isGpsDecelerating) {
      _emitEvent(
        type: DrivingEventType.suddenStop,
        lat: lat,
        lon: lon,
        intensity: min(
          1.0,
          raw.forwardAcceleration.abs() /
              AppConstants.suddenStopThreshold.abs() /
              1.5,
        ),
        timestamp: raw.timestamp,
        description:
            'Sudden stop: ${raw.forwardAcceleration.toStringAsFixed(1)} m/s²',
      );
    }

    // ── High G-force ──
    if (snapshot.gForce > AppConstants.highGForceThreshold) {
      _emitEvent(
        type: DrivingEventType.highGForce,
        lat: lat,
        lon: lon,
        intensity: min(
          1.0,
          snapshot.gForce / (AppConstants.highGForceThreshold * 2),
        ),
        timestamp: raw.timestamp,
        description: '${snapshot.gForce.toStringAsFixed(2)} G',
      );
    }

    // ── Phone usage (high gyro activity) ──
    if (raw.gyroscopeMagnitude > AppConstants.phoneUsageGyroThreshold) {
      _emitEvent(
        type: DrivingEventType.phoneUsage,
        lat: lat,
        lon: lon,
        intensity: min(
          1.0,
          raw.gyroscopeMagnitude / AppConstants.phoneUsageGyroThreshold / 2,
        ),
        timestamp: raw.timestamp,
      );
    }
  }

  /// GPS-based speed rate of change calculation.
  /// Detects real deceleration & acceleration independent of phone orientation.
  /// Requires good GPS accuracy (<= 20m) and 2 consecutive samples so a single
  /// Doppler speed glitch on highway cruise control cannot fire a false event.
  void _checkGpsAccelerationAndBraking(GpsPoint point) {
    if (suppressGpsMotionEvents) return;

    final prev = _prevGpsPoint;
    if (prev == null) return;

    // Never infer harsh braking/acceleration from low-accuracy GPS fixes.
    if (point.accuracy > 20.0 || prev.accuracy > 20.0) {
      _consecutiveGpsBrakeSamples = 0;
      _consecutiveGpsAccelSamples = 0;
      return;
    }

    final dtSeconds =
        point.timestamp.difference(prev.timestamp).inMilliseconds / 1000.0;
    if (dtSeconds < 0.8 || dtSeconds > 3.0) {
      _consecutiveGpsBrakeSamples = 0;
      _consecutiveGpsAccelSamples = 0;
      return;
    }

    final dvMs = point.speed - _prevGpsSpeedMs;
    final accelMs2 = dvMs / dtSeconds;
    final prevSpeedKmh = _prevGpsSpeedMs * 3.6;

    // Braking / sudden stop check
    if (accelMs2 <= AppConstants.harshBrakingThreshold &&
        prevSpeedKmh >= 15.0) {
      _consecutiveGpsBrakeSamples++;
      _consecutiveGpsAccelSamples = 0;

      // An emergency stop is a single, unambiguous physical event — waiting
      // for a confirmation sample would miss it entirely if the car has
      // already stopped by the next fix. It must also end at a genuinely low
      // speed: a Doppler dip at highway cruise is not a stop, and emitting on
      // that would punish the driver for a GPS glitch. Ordinary harsh braking
      // still needs two consecutive samples.
      final isEmergencyStop =
          accelMs2 <= AppConstants.suddenStopThreshold &&
          point.speedKmh <= 20.0;
      if (isEmergencyStop || _consecutiveGpsBrakeSamples >= 2) {
        if (isEmergencyStop) {
          _emitEvent(
            type: DrivingEventType.suddenStop,
            lat: point.latitude,
            lon: point.longitude,
            intensity: min(1.0, accelMs2.abs() / 7.0),
            timestamp: point.timestamp,
            description: '${accelMs2.toStringAsFixed(1)} m/s² (GPS)',
          );
        } else {
          _emitEvent(
            type: DrivingEventType.harshBraking,
            lat: point.latitude,
            lon: point.longitude,
            intensity: min(1.0, accelMs2.abs() / 5.0),
            timestamp: point.timestamp,
            description: '${accelMs2.toStringAsFixed(1)} m/s² (GPS)',
          );
        }
      }
    } else if (accelMs2 >= AppConstants.harshAccelerationThreshold &&
        point.speedKmh > 8.0) {
      _consecutiveGpsAccelSamples++;
      _consecutiveGpsBrakeSamples = 0;

      if (_consecutiveGpsAccelSamples >= 2) {
        _emitEvent(
          type: DrivingEventType.harshAcceleration,
          lat: point.latitude,
          lon: point.longitude,
          intensity: min(1.0, accelMs2 / 5.0),
          timestamp: point.timestamp,
          description: '+${accelMs2.toStringAsFixed(1)} m/s² (GPS)',
        );
      }
    } else {
      _consecutiveGpsBrakeSamples = 0;
      _consecutiveGpsAccelSamples = 0;
    }
  }

  // ═══════════════════════════════════════════════════════════
  // Cooldown-aware event emitter
  // ═══════════════════════════════════════════════════════════

  void _emitEvent({
    required DrivingEventType type,
    required double lat,
    required double lon,
    required double intensity,
    required DateTime timestamp,
    String? description,
  }) {
    // Cooldown: skip if same event type was emitted too recently
    final lastTime = _lastEventTime[type];
    if (lastTime != null) {
      final elapsed = timestamp.difference(lastTime).inMilliseconds;
      if (elapsed < AppConstants.eventCooldownMs) return;
    }

    _lastEventTime[type] = timestamp;
    _events.add(
      DrivingEvent(
        id: _uuid.v4(),
        type: type,
        latitude: lat,
        longitude: lon,
        intensity: intensity,
        timestamp: timestamp,
        description: description,
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // Score Computation
  // ═══════════════════════════════════════════════════════════

  TripAnalytics computeAnalytics() {
    final now = DateTime.now();
    final tripStart =
        _tripStart ??
        (_gpsPoints.isNotEmpty ? _gpsPoints.first.timestamp : now);
    final tripEnd = _gpsPoints.isNotEmpty ? _gpsPoints.last.timestamp : now;
    final duration = tripEnd.difference(tripStart);

    if (_gpsPoints.isEmpty) {
      return TripAnalytics.empty.copyWith(
        totalDuration: duration.isNegative ? Duration.zero : duration,
      );
    }

    // ── Total distance ──
    double totalDistance = 0;
    for (int i = 1; i < _gpsPoints.length; i++) {
      totalDistance += GpsService.calculateDistance(
        _gpsPoints[i - 1],
        _gpsPoints[i],
      );
    }

    // ── Event counts ──
    int countOf(DrivingEventType t) => _events.where((e) => e.type == t).length;

    final harshBraking = countOf(DrivingEventType.harshBraking);
    final harshAccel = countOf(DrivingEventType.harshAcceleration);
    final sharpTurns = countOf(DrivingEventType.sharpTurn);
    final suddenStops = countOf(DrivingEventType.suddenStop);
    final highGForce = countOf(DrivingEventType.highGForce);
    final speeding = countOf(DrivingEventType.speeding);
    final phoneUsage = countOf(DrivingEventType.phoneUsage);

    final totalKm = totalDistance / 1000;
    // Normalize events by distance blocks (per 50 km) so long highway drives
    // are not penalized for normal road vibrations.
    final distBlocks = max(1.0, totalKm / 50.0);

    // ── Behavior scores (Rate-normalized automotive telematics standard) ──
    final brakingScore =
        (100.0 - ((harshBraking * 3.0 + suddenStops * 6.0) / distBlocks)).clamp(
          80.0,
          100.0,
        );
    final accelScore = (100.0 - ((harshAccel * 2.5) / distBlocks)).clamp(
      85.0,
      100.0,
    );
    final corneringScore =
        (100.0 - ((sharpTurns * 2.5 + highGForce * 3.0) / distBlocks)).clamp(
          85.0,
          100.0,
        );
    final smoothnessScore = _calculateSmoothnessScore();
    final stabilityScore = _calculateStabilityScore();
    const speedScore = 100.0; // Speed is tracked as telematics, not punished
    final focusScore = (100.0 - phoneUsage * 5.0).clamp(80.0, 100.0);

    // True Moving Average Speed: exclude stationary stoplights (< 3 km/h)
    final movingPoints = _gpsPoints.where((p) => p.speedKmh > 3.0).toList();
    final avgSpeed = movingPoints.isEmpty
        ? 0.0
        : movingPoints.map((p) => p.speedKmh).reduce((a, b) => a + b) /
              movingPoints.length;

    // ── Overall score — weighted blend ──
    final overall =
        (brakingScore * 0.20 +
                accelScore * 0.15 +
                corneringScore * 0.15 +
                smoothnessScore * 0.20 +
                stabilityScore * 0.15 +
                speedScore * 0.05 +
                focusScore * 0.10)
            .clamp(0.0, 100.0);

    // Fuel efficiency estimate
    final fuelEfficiency = _estimateFuelEfficiency(
      avgSpeed,
      harshBraking + suddenStops,
      harshAccel,
      totalDistance / 1000,
    );

    return TripAnalytics(
      overallScore: overall,
      brakingScore: brakingScore,
      accelerationScore: accelScore,
      corneringScore: corneringScore,
      speedScore: speedScore,
      focusScore: focusScore,
      smoothnessScore: smoothnessScore,
      stabilityScore: stabilityScore,
      harshBrakingCount: harshBraking,
      harshAccelerationCount: harshAccel,
      sharpTurnCount: sharpTurns,
      suddenStopCount: suddenStops,
      highGForceCount: highGForce,
      speedingCount: speeding,
      phoneUsageCount: phoneUsage,
      maxSpeedKmh: _maxSpeed,
      avgSpeedKmh: avgSpeed,
      totalDistanceKm: totalDistance / 1000,
      totalDuration: duration,
      fuelEfficiencyEstimate: fuelEfficiency,
      grade: _scoreToGrade(overall),
    );
  }

  // ═══════════════════════════════════════════════════════════
  // Score Helpers
  // ═══════════════════════════════════════════════════════════

  /// Smoothness from jerk variance.
  /// Jerk = d(accel)/dt. Low jerk variance = smoother driving.
  double _calculateSmoothnessScore() {
    if (_jerkCount < 5) return 100.0;

    final variance =
        (_jerkSumSq - (_jerkSum * _jerkSum) / _jerkCount) / (_jerkCount - 1);
    final stdDev = sqrt(max(0.0, variance));

    // Realistic scale: stdDev of 0.2 = 96, stdDev of 0.8 = 84, stdDev of 2.0+ = 60
    final penalty = (stdDev * 20.0).clamp(0.0, 50.0);
    return (100.0 - penalty).clamp(0.0, 100.0);
  }

  /// Stability from gyroscope variance.
  /// Low gyro variance = stable phone mount = stable vehicle body.
  double _calculateStabilityScore() {
    if (_gyroCount < 5) return 100.0;

    final variance =
        (_gyroSumSq - (_gyroSum * _gyroSum) / _gyroCount) / (_gyroCount - 1);
    final stdDev = sqrt(max(0.0, variance));

    // Realistic scale: stdDev of 0.05 = 98, stdDev of 0.3 = 86, stdDev of 0.8+ = 60
    final penalty = (stdDev * 45.0).clamp(0.0, 50.0);
    return (100.0 - penalty).clamp(0.0, 100.0);
  }

  double _estimateFuelEfficiency(
    double avgSpeedKmh,
    int brakeEvents,
    int accelEvents,
    double distanceKm,
  ) {
    if (distanceKm <= 0) return 0;
    double base = 7.0; // L/100km baseline
    if (avgSpeedKmh > 100) base += (avgSpeedKmh - 100) * 0.05;
    base += brakeEvents * 0.1;
    base += accelEvents * 0.15;
    return base;
  }

  String _scoreToGrade(double score) {
    if (score >= 95) return 'A+';
    if (score >= 85) return 'A';
    if (score >= 78) return 'B+';
    if (score >= 70) return 'B';
    if (score >= 60) return 'C';
    if (score >= 50) return 'D';
    return 'F';
  }
}

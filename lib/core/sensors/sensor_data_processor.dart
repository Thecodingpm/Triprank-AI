import 'dart:collection';
import 'package:trip_pulse_ai/core/sensors/models/sensor_data.dart';

/// Processes raw sensor data through a sliding window to produce
/// smoothed values, G-force, jerk, and variance metrics used by
/// the driving behavior engine.
class SensorDataProcessor {
  static const double _gravity = 9.81; // m/s²
  static const int _windowSize = 20; // 20 samples × 100ms = 2s window

  final Queue<SensorData> _window = Queue();

  // Running sums for efficient mean calculation
  double _sumForwardAccel = 0;
  double _sumLateralAccel = 0;
  double _sumGyroMag = 0;

  SensorData? _prevData;

  /// Processed snapshot from the latest sensor reading.
  SensorSnapshot? _latestSnapshot;
  SensorSnapshot? get latestSnapshot => _latestSnapshot;

  /// Feed a new sensor reading and receive a processed snapshot.
  SensorSnapshot process(SensorData data) {
    // ── Jerk (rate of change of acceleration) ──
    double jerk = 0;
    final prev = _prevData;
    if (prev != null) {
      final dtSeconds =
          data.timestamp.difference(prev.timestamp).inMilliseconds / 1000.0;
      if (dtSeconds > 0) {
        final dAccel = data.forwardAcceleration - prev.forwardAcceleration;
        jerk = dAccel / dtSeconds;
      }
    }
    _prevData = data;

    // Add to window
    _window.addLast(data);
    _sumForwardAccel += data.forwardAcceleration;
    _sumLateralAccel += data.lateralAcceleration;
    _sumGyroMag += data.gyroscopeMagnitude;

    // Evict oldest if over window size
    while (_window.length > _windowSize) {
      final old = _window.removeFirst();
      _sumForwardAccel -= old.forwardAcceleration;
      _sumLateralAccel -= old.lateralAcceleration;
      _sumGyroMag -= old.gyroscopeMagnitude;
    }

    final n = _window.length;

    // ── Smoothed means ──
    final meanForward = _sumForwardAccel / n;
    final meanLateral = _sumLateralAccel / n;
    final meanGyro = _sumGyroMag / n;

    // ── Instantaneous G-force ──
    // Total acceleration divided by gravity
    final gForce = data.accelerometerMagnitude / _gravity;

    // ── Variance of forward acceleration (smoothness indicator) ──
    double forwardVariance = 0;
    if (n > 1) {
      double sumSq = 0;
      for (final s in _window) {
        final diff = s.forwardAcceleration - meanForward;
        sumSq += diff * diff;
      }
      forwardVariance = sumSq / (n - 1);
    }

    // ── Variance of gyroscope magnitude (stability indicator) ──
    double gyroVariance = 0;
    if (n > 1) {
      double sumSq = 0;
      for (final s in _window) {
        final diff = s.gyroscopeMagnitude - meanGyro;
        sumSq += diff * diff;
      }
      gyroVariance = sumSq / (n - 1);
    }

    // ── Peak values in current window ──
    double peakForward = 0;
    double peakLateral = 0;
    double peakGForce = 0;
    for (final s in _window) {
      if (s.forwardAcceleration.abs() > peakForward.abs()) {
        peakForward = s.forwardAcceleration;
      }
      if (s.lateralAcceleration.abs() > peakLateral.abs()) {
        peakLateral = s.lateralAcceleration;
      }
      final g = s.accelerometerMagnitude / _gravity;
      if (g > peakGForce) peakGForce = g;
    }

    _latestSnapshot = SensorSnapshot(
      timestamp: data.timestamp,
      rawForwardAccel: data.forwardAcceleration,
      rawLateralAccel: data.lateralAcceleration,
      smoothedForwardAccel: meanForward,
      smoothedLateralAccel: meanLateral,
      gForce: gForce,
      jerk: jerk,
      forwardAccelVariance: forwardVariance,
      gyroVariance: gyroVariance,
      gyroMagnitude: data.gyroscopeMagnitude,
      meanGyroMagnitude: meanGyro,
      peakForwardAccel: peakForward,
      peakLateralAccel: peakLateral,
      peakGForce: peakGForce,
      windowSize: n,
    );

    return _latestSnapshot!;
  }

  void reset() {
    _window.clear();
    _sumForwardAccel = 0;
    _sumLateralAccel = 0;
    _sumGyroMag = 0;
    _prevData = null;
    _latestSnapshot = null;
  }
}

/// An immutable processed snapshot from a sensor window.
class SensorSnapshot {
  final DateTime timestamp;

  // Raw instantaneous values
  final double rawForwardAccel;
  final double rawLateralAccel;

  // Smoothed (windowed average)
  final double smoothedForwardAccel;
  final double smoothedLateralAccel;

  // Derived
  final double gForce;
  final double jerk; // m/s³ — rate of change of acceleration

  // Variance across window
  final double forwardAccelVariance;
  final double gyroVariance;

  // Gyroscope
  final double gyroMagnitude;
  final double meanGyroMagnitude;

  // Peaks in current window
  final double peakForwardAccel;
  final double peakLateralAccel;
  final double peakGForce;

  final int windowSize;

  const SensorSnapshot({
    required this.timestamp,
    required this.rawForwardAccel,
    required this.rawLateralAccel,
    required this.smoothedForwardAccel,
    required this.smoothedLateralAccel,
    required this.gForce,
    required this.jerk,
    required this.forwardAccelVariance,
    required this.gyroVariance,
    required this.gyroMagnitude,
    required this.meanGyroMagnitude,
    required this.peakForwardAccel,
    required this.peakLateralAccel,
    required this.peakGForce,
    required this.windowSize,
  });
}

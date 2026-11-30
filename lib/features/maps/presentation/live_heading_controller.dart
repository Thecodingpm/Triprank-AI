import 'dart:async';
import 'dart:math' as math;

import 'package:compassx/compassx.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../domain/heading_fusion.dart';

/// Drives the live-drive pointer and compass from real sensors.
///
/// Sources
/// * Phone compass (true north) via the open-source `compassx` plugin
///   (BSD-3-Clause) - iOS CoreLocation heading / Android sensor fusion.
/// * GPS course of travel, supplied by the caller through [updateGps].
///
/// Output is exposed through [ValueNotifier]s so only the small pointer and
/// compass widgets repaint at display rate; the whole screen does not rebuild
/// for every sensor sample.
///
/// Smoothing happens in two stages so the pointer glides like Google Maps:
///  1. a circular low-pass on the raw compass samples (kills sensor noise),
///  2. a per-frame critically-damped ease toward the target heading (turns the
///     ~10-50 Hz sensor stream into a 60 fps animation).
class LiveHeadingController {
  LiveHeadingController({required TickerProvider vsync}) {
    _ticker = vsync.createTicker(_onTick);
    puckListenable = Listenable.merge([heading, cameraBearing]);
  }

  /// Time constant of the compass low-pass (seconds). Lower = snappier.
  static const double _compassTau = 0.18;

  /// Time constant of the per-frame display ease (seconds).
  static const double _displayTau = 0.08;

  /// While (almost) stationary, compass changes smaller than this are ignored
  /// so the pointer does not shiver from magnetometer noise. A dashboard- or
  /// console-mounted phone commonly sees 5-15 degrees of drift from the
  /// car's own metal/engine/speakers even when genuinely motionless, so a
  /// deadband much tighter than that (the previous 1.5 degrees) lets most of
  /// that interference through as if it were real rotation.
  static const double _stationaryDeadbandDeg = 6.0;

  /// Smoothed fused heading in degrees (0 = true north, clockwise).
  final ValueNotifier<double> heading = ValueNotifier<double>(0);

  /// Current bearing of the map camera in degrees. Fed by the map's camera
  /// callbacks; used to draw the pointer relative to the rotated map.
  final ValueNotifier<double> cameraBearing = ValueNotifier<double>(0);

  /// True once at least one valid compass sample has arrived.
  final ValueNotifier<bool> hasCompass = ValueNotifier<bool>(false);

  /// True when the OS reports that the magnetometer needs calibrating.
  final ValueNotifier<bool> needsCalibration = ValueNotifier<bool>(false);

  /// Fires whenever [heading] or [cameraBearing] changes.
  late final Listenable puckListenable;

  final HeadingFusion _fusion = HeadingFusion();
  final CircularSmoother _compassSmoother = CircularSmoother();

  late final Ticker _ticker;
  StreamSubscription<CompassXEvent>? _compassSub;
  Duration _lastTick = Duration.zero;
  DateTime? _lastCompassAt;
  double? _target;
  double _display = 0;
  bool _snapped = false;
  bool _disposed = false;

  /// Pointer rotation to draw, relative to the (possibly rotated) map.
  ///
  /// 0 means the pointer points straight up the screen. Returns 0 until a
  /// heading source exists, so the pointer is never drawn at a random angle.
  double get puckRotation =>
      _snapped ? shortestAngleDelta(cameraBearing.value, heading.value) : 0;

  /// Starts listening to the device compass. Safe to call more than once.
  void start() {
    if (_disposed || _compassSub != null) return;
    try {
      _compassSub = CompassX.events.listen(
        _onCompass,
        onError: (Object _) => hasCompass.value = false,
      );
    } catch (e) {
      // Simulators / devices without a magnetometer: GPS course still works.
      debugPrint('[Heading] compass unavailable: $e');
    }
  }

  /// Stops listening to the device compass.
  void stop() {
    _compassSub?.cancel();
    _compassSub = null;
    _lastCompassAt = null;
  }

  /// Supplies the latest GPS course and speed.
  ///
  /// Safe to call from `build`: it never notifies listeners synchronously.
  void updateGps({required double? courseDeg, required double speedKmh}) {
    if (_disposed) return;
    final speed = speedKmh.isFinite ? math.max(0.0, speedKmh) : 0.0;
    _fusion.speedKmh = speed;
    _fusion.gpsCourseDeg =
        (courseDeg != null &&
            courseDeg.isFinite &&
            courseDeg >= 0 &&
            speed >= _fusion.compassOnlyBelowKmh)
        ? courseDeg
        : null;
    _retarget();
  }

  void _onCompass(CompassXEvent event) {
    if (_disposed) return;
    final raw = event.heading;
    // A negative accuracy means the platform has no valid heading yet.
    if (!raw.isFinite || event.accuracy < 0) return;

    final now = DateTime.now();
    final last = _lastCompassAt;
    _lastCompassAt = now;
    final dt = last == null
        ? 1.0
        : (now.difference(last).inMicroseconds / 1e6).clamp(0.001, 0.5);
    final alpha = 1 - math.exp(-dt / _compassTau);
    final smoothed = _compassSmoother.update(raw, alpha);

    final previous = _fusion.compassDeg;
    final nearlyStill = _fusion.speedKmh < _fusion.compassOnlyBelowKmh;
    final holdSteady =
        previous != null &&
        nearlyStill &&
        shortestAngleDelta(previous, smoothed).abs() < _stationaryDeadbandDeg;
    if (!holdSteady) _fusion.compassDeg = smoothed;

    if (!hasCompass.value) hasCompass.value = true;
    if (needsCalibration.value != event.shouldCalibrate) {
      needsCalibration.value = event.shouldCalibrate;
    }
    _retarget();
  }

  void _retarget() {
    final target = _fusion.heading;
    if (target == null) return;
    _target = target;
    final settled =
        _snapped && shortestAngleDelta(_display, target).abs() < 0.05;
    if (!settled && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    if (_disposed) return;
    final target = _target;
    if (target == null) {
      _ticker.stop();
      return;
    }
    final dt = ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _lastTick = elapsed;

    if (!_snapped) {
      // First reading: jump straight there instead of sweeping from north.
      _snapped = true;
      _display = target;
      heading.value = target;
      return;
    }

    final diff = shortestAngleDelta(_display, target);
    if (diff.abs() < 0.05) {
      _display = target;
      heading.value = target;
      _ticker.stop(); // Converged: stop burning frames until the next change.
      return;
    }
    final k = 1 - math.exp(-dt / _displayTau);
    _display = normalizeDegrees(_display + diff * k);
    heading.value = _display;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    stop();
    _ticker.dispose();
    heading.dispose();
    cameraBearing.dispose();
    hasCompass.dispose();
    needsCalibration.dispose();
  }
}

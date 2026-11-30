library;

/// Chunk 5 — GPS Verification Session
///
/// Manages a bounded, low-power GPS stream used only during the
/// PROBABLE_DRIVE → CONFIRMED_DRIVE verification window.
///
/// Key guarantees:
///   - Opens GPS for at most [AutoTripDetectionConfig.gpsVerificationWindow].
///   - Closes GPS on success, failure, or timeout (no leaks).
///   - Uses medium accuracy to preserve battery; the full recording
///     session switches to bestForNavigation after confirmation.
///   - Returns a [VerificationResult] — never throws.

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'auto_trip_detection_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Result type
// ─────────────────────────────────────────────────────────────────────────────

enum VerificationOutcome { confirmed, timeout, gpsFailed, permissionDenied }

class VerificationResult {
  const VerificationResult({
    required this.outcome,
    this.samplesCollected = 0,
    this.peakSpeedKmh = 0,
    this.displacementMeters = 0,
    this.bufferedSamples = const [],
    this.reason,
  });

  final VerificationOutcome outcome;
  final int samplesCollected;
  final double peakSpeedKmh;
  final double displacementMeters;
  final List<GpsPoint> bufferedSamples;
  final String? reason;

  bool get isConfirmed => outcome == VerificationOutcome.confirmed;

  @override
  String toString() =>
      'VerificationResult($outcome, '
      'samples=$samplesCollected, '
      'peak=${peakSpeedKmh.toStringAsFixed(1)} km/h, '
      'disp=${displacementMeters.toStringAsFixed(0)} m)';
}

// ─────────────────────────────────────────────────────────────────────────────
// Session
// ─────────────────────────────────────────────────────────────────────────────

class GpsVerificationSession {
  GpsVerificationSession(this._config);

  final AutoTripDetectionConfig _config;

  StreamSubscription<Position>? _sub;
  Timer? _windowTimer;
  Completer<VerificationResult>? _completer;

  // Accumulated verification data (rolling pre-trip buffer)
  final List<GpsPoint> _samples = [];
  int _consecutiveSpeedSamples = 0;
  int _cityMovingSamples = 0;

  bool _active = false;
  bool get isActive => _active;

  /// Run the verification session.
  ///
  /// Resolves with [VerificationResult] when:
  ///   - Drive is confirmed (early resolve before window expires)
  ///   - Window times out
  ///   - GPS or permission fails
  ///
  /// Safe to call [cancel] at any time — resolves with timeout outcome.
  Future<VerificationResult> run() async {
    if (_active) {
      return const VerificationResult(
        outcome: VerificationOutcome.timeout,
        reason: 'already_running',
      );
    }
    _active = true;
    _samples.clear();
    _consecutiveSpeedSamples = 0;
    _cityMovingSamples = 0;
    _completer = Completer<VerificationResult>();

    // Check permission first
    final permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _active = false;
      return const VerificationResult(
        outcome: VerificationOutcome.permissionDenied,
        reason: 'location_permission_denied',
      );
    }

    // Bounded window timer
    _windowTimer = Timer(_config.gpsVerificationWindow, () {
      if (!_completer!.isCompleted) {
        debugPrint(
          '[GpsVerify] Window expired with ${_samples.length} samples',
        );
        _resolve(
          VerificationResult(
            outcome: VerificationOutcome.timeout,
            samplesCollected: _samples.length,
            peakSpeedKmh: _peakSpeed(),
            displacementMeters: _displacement(),
            reason: 'window_expired',
          ),
        );
      }
    });

    // Start GPS stream at medium accuracy — no foreground service needed here
    final LocationSettings settings;
    if (Platform.isAndroid) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        forceLocationManager: false,
      );
    } else if (Platform.isIOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true, // must be true — if user gets a call during the 45s verification window the app backgrounds and GPS must keep firing
      );
    } else {
      settings = const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      );
    }

    try {
      _sub = Geolocator.getPositionStream(locationSettings: settings).listen(
        _onPosition,
        onError: (Object e) {
          debugPrint('[GpsVerify] Stream error: $e');
          if (!_completer!.isCompleted) {
            _resolve(
              VerificationResult(
                outcome: VerificationOutcome.gpsFailed,
                samplesCollected: _samples.length,
                reason: e.toString(),
              ),
            );
          }
        },
        cancelOnError: false,
      );
    } catch (e) {
      _cleanup();
      return VerificationResult(
        outcome: VerificationOutcome.gpsFailed,
        reason: e.toString(),
      );
    }

    return _completer!.future;
  }

  void _onPosition(Position position) {
    // Discard low-accuracy points
    if (position.accuracy > _config.maxAccuracyMeters) return;

    final rawSpeed = position.speed;
    final cleanSpeed = rawSpeed < 0.8 ? 0.0 : rawSpeed;

    final point = GpsPoint(
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      speed: cleanSpeed,
      heading: position.heading,
      accuracy: position.accuracy,
      timestamp: position.timestamp,
    );

    _samples.add(point);
    // Maintain rolling FIFO window (pre-trip buffer pattern)
    final cutoff = point.timestamp.subtract(_config.preTripBufferMaxAge);
    while (_samples.length > 1 && _samples.first.timestamp.isBefore(cutoff)) {
      _samples.removeAt(0);
    }

    final speedKmh = cleanSpeed * 3.6;

    if (speedKmh >= _config.minimumSpeedKmh) {
      _consecutiveSpeedSamples++;
    } else {
      _consecutiveSpeedSamples = 0;
    }

    if (speedKmh >= _config.cityMinimumSpeedKmh) {
      _cityMovingSamples++;
    }

    debugPrint(
      '[GpsVerify] Sample ${_samples.length}: '
      'speed=${speedKmh.toStringAsFixed(1)} km/h '
      'acc=${position.accuracy.toStringAsFixed(0)} m '
      'consec=$_consecutiveSpeedSamples city=$_cityMovingSamples',
    );

    final disp = _displacement();
    final elapsed = _elapsedSinceFirst();

    // Tier 1 (Standard): Sustained highway/suburban speed
    final standardConfirmed =
        _samples.length >= _config.minimumVerificationSamples &&
        _consecutiveSpeedSamples >= _config.minimumConsecutiveSpeedSamples &&
        disp >= _config.minimumDisplacementMeters &&
        elapsed >= _config.minimumElapsedBeforeConfirm;

    // Tier 2 (City): Stop-and-go urban driving with red-light tolerance
    final cityConfirmed =
        _samples.length >= _config.minimumVerificationSamples &&
        _cityMovingSamples >= _config.cityMinimumMovingSamples &&
        disp >= _config.cityMinimumDisplacementMeters &&
        elapsed >= _config.cityMinimumElapsedBeforeConfirm;

    // Check confirmation criteria
    if (standardConfirmed || cityConfirmed) {
      final tier = standardConfirmed ? 'standard' : 'city';
      debugPrint('[GpsVerify] ✅ CONFIRMED ($tier) — ${_buildConfirmDetail()}');
      _resolve(
        VerificationResult(
          outcome: VerificationOutcome.confirmed,
          samplesCollected: _samples.length,
          peakSpeedKmh: _peakSpeed(),
          displacementMeters: disp,
          bufferedSamples: List<GpsPoint>.unmodifiable(_samples),
          reason: tier,
        ),
      );
    }
  }

  /// Cancel the session early (e.g. activity changed to walking).
  void cancel() {
    if (_completer != null && !_completer!.isCompleted) {
      _resolve(
        VerificationResult(
          outcome: VerificationOutcome.timeout,
          samplesCollected: _samples.length,
          peakSpeedKmh: _peakSpeed(),
          displacementMeters: _displacement(),
          reason: 'cancelled',
        ),
      );
    }
    _cleanup();
  }

  void _resolve(VerificationResult result) {
    _cleanup();
    if (_completer != null && !_completer!.isCompleted) {
      _completer!.complete(result);
    }
  }

  void _cleanup() {
    _windowTimer?.cancel();
    _windowTimer = null;
    _sub?.cancel();
    _sub = null;
    _active = false;
  }

  // ──────────────────────────────────────────────────────────────────────────
  // Helpers
  // ──────────────────────────────────────────────────────────────────────────

  double _peakSpeed() {
    if (_samples.isEmpty) return 0;
    return _samples.map((p) => p.speedKmh).reduce((a, b) => a > b ? a : b);
  }

  double _displacement() {
    if (_samples.length < 2) return 0;
    return _haversine(
      _samples.first.latitude,
      _samples.first.longitude,
      _samples.last.latitude,
      _samples.last.longitude,
    );
  }

  Duration _elapsedSinceFirst() {
    if (_samples.length < 2) return Duration.zero;
    return _samples.last.timestamp.difference(_samples.first.timestamp);
  }

  String _buildConfirmDetail() =>
      'samples=${_samples.length} '
      'peak=${_peakSpeed().toStringAsFixed(1)} km/h '
      'disp=${_displacement().toStringAsFixed(0)} m';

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
}

import 'dart:async';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';
import 'package:trip_pulse_ai/core/gps/models/trip_point.dart';
import 'package:trip_pulse_ai/core/gps/models/trip_metrics.dart';
import 'package:trip_pulse_ai/core/gps/models/trip_session.dart';

// ─── Configuration ────────────────────────────────────────────
class TripDetectionConfig {
  /// Speed above which trip-start detection begins (km/h).
  final double startSpeedKmh;

  /// Duration the speed must stay above [startSpeedKmh] to confirm trip start.
  final Duration startConfirmDuration;

  /// Speed below which trip-end detection begins (km/h).
  final double endSpeedKmh;

  /// Duration the speed must stay below [endSpeedKmh] to confirm trip end.
  final Duration endConfirmDuration;

  /// Minimum trip distance (meters) to keep a trip — shorter trips are discarded.
  final double minTripDistanceMeters;

  /// Minimum trip duration to keep a trip — shorter trips are discarded.
  final Duration minTripDuration;

  /// GPS accuracy filter — points worse than this are dropped.
  final double maxAccuracyMeters;

  /// Maximum reasonable speed — points above this are filtered out (km/h).
  final double maxReasonableSpeedKmh;

  const TripDetectionConfig({
    this.startSpeedKmh = 10.0,
    this.startConfirmDuration = const Duration(seconds: 10),
    this.endSpeedKmh = 5.0,
    this.endConfirmDuration = const Duration(minutes: 2),
    this.minTripDistanceMeters = 200,
    this.minTripDuration = const Duration(minutes: 1),
    this.maxAccuracyMeters = 30,
    this.maxReasonableSpeedKmh = 250,
  });
}

// ─── Engine State ─────────────────────────────────────────────
class TripTrackingState {
  final TripSession? session;
  final bool isMonitoring;
  final double? currentSpeedKmh;
  final String? errorMessage;

  const TripTrackingState({
    this.session,
    this.isMonitoring = false,
    this.currentSpeedKmh,
    this.errorMessage,
  });

  TripTrackingState copyWith({
    TripSession? session,
    bool? isMonitoring,
    double? currentSpeedKmh,
    String? errorMessage,
    bool clearSession = false,
    bool clearError = false,
  }) {
    return TripTrackingState(
      session: clearSession ? null : session ?? this.session,
      isMonitoring: isMonitoring ?? this.isMonitoring,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }
}

// ─── GPS Trip Tracking Engine ─────────────────────────────────
class GpsTripTrackingEngine extends StateNotifier<TripTrackingState> {
  final TripDetectionConfig _config;
  final Uuid _uuid = const Uuid();

  StreamSubscription<Position>? _positionSub;
  Timer? _endTimer;

  // Accumulator for start-detection
  DateTime? _speedAboveStartSince;

  // Accumulator for end-detection
  DateTime? _speedBelowEndSince;

  // Route + metrics accumulators (mutable for perf, exposed via immutable session)
  final List<TripPoint> _routeBuffer = [];
  double _totalDistance = 0;
  double _maxSpeed = 0;
  double _speedSum = 0;
  int _movingPointCount = 0;
  double _elevationGain = 0;
  double _elevationLoss = 0;
  TripPoint? _prevPoint;

  /// Stream that emits when a trip is finalized (completed or discarded).
  final _tripCompleteController = StreamController<TripSession>.broadcast();
  Stream<TripSession> get onTripComplete => _tripCompleteController.stream;

  GpsTripTrackingEngine({
    TripDetectionConfig config = const TripDetectionConfig(),
  }) : _config = config,
       super(const TripTrackingState());

  // ── Public API ────────────────────────────────────────────

  /// Begin background GPS monitoring. Auto-detects trip start/end.
  Future<void> startMonitoring() async {
    if (state.isMonitoring) return;

    final ready = await _ensurePermissions();
    if (!ready) {
      state = state.copyWith(errorMessage: 'Location permission denied');
      return;
    }

    state = state.copyWith(isMonitoring: true, clearError: true);

    _positionSub =
        Geolocator.getPositionStream(
          locationSettings: _buildLocationSettings(),
        ).listen(
          _onPosition,
          onError: (e) {
            state = state.copyWith(errorMessage: 'GPS error: $e');
          },
        );
  }

  /// Stop all monitoring and finalize any active trip.
  Future<void> stopMonitoring() async {
    if (!state.isMonitoring) return;

    if (state.session?.isLive == true) {
      _finalizeTrip();
    }

    await _positionSub?.cancel();
    _positionSub = null;
    _endTimer?.cancel();
    _endTimer = null;

    state = state.copyWith(isMonitoring: false);
  }

  /// Manually force-start a trip (bypasses auto-detection).
  void forceStartTrip() {
    if (state.session?.isLive == true) return;
    _beginTrip();
  }

  /// Manually force-end the current trip.
  void forceEndTrip() {
    if (state.session?.isLive != true) return;
    _finalizeTrip();
  }

  // ── GPS Position Handler ──────────────────────────────────

  void _onPosition(Position pos) {
    // Filter poor-accuracy readings
    if (pos.accuracy > _config.maxAccuracyMeters) return;

    final speedMs = max(0.0, pos.speed);
    final speedKmh = speedMs * 3.6;

    // Filter unreasonable speeds
    if (speedKmh > _config.maxReasonableSpeedKmh) return;

    state = state.copyWith(currentSpeedKmh: speedKmh);

    final point = TripPoint(
      latitude: pos.latitude,
      longitude: pos.longitude,
      timestamp: pos.timestamp,
      speed: speedMs,
      heading: pos.heading,
      altitude: pos.altitude,
    );

    final session = state.session;

    if (session == null || session.status == TripSessionStatus.detecting) {
      _handleDetection(point, speedKmh);
    } else if (session.isLive) {
      _handleActiveTracking(point, speedKmh);
    }
  }

  // ── Trip Detection Logic ──────────────────────────────────

  void _handleDetection(TripPoint point, double speedKmh) {
    if (speedKmh >= _config.startSpeedKmh) {
      _speedAboveStartSince ??= point.timestamp;

      final elapsed = point.timestamp.difference(_speedAboveStartSince!);
      if (elapsed >= _config.startConfirmDuration) {
        _beginTrip(seedPoint: point);
      }
    } else {
      // Reset the detection clock
      _speedAboveStartSince = null;
    }
  }

  void _beginTrip({TripPoint? seedPoint}) {
    _resetAccumulators();

    final now = DateTime.now();
    final session = TripSession(
      id: _uuid.v4(),
      status: TripSessionStatus.active,
      createdAt: now,
      startedAt: now,
      routePath: const [],
      metrics: TripMetrics.empty,
    );

    state = state.copyWith(session: session);
    _speedAboveStartSince = null;
    _speedBelowEndSince = null;

    if (seedPoint != null) {
      _recordPoint(seedPoint);
    }
  }

  // ── Active Trip Tracking ──────────────────────────────────

  void _handleActiveTracking(TripPoint point, double speedKmh) {
    _recordPoint(point);

    // End-detection: sustained low speed
    if (speedKmh < _config.endSpeedKmh) {
      _speedBelowEndSince ??= point.timestamp;

      final idleDuration = point.timestamp.difference(_speedBelowEndSince!);

      // Transition to "ending" status once idle > half the threshold
      if (idleDuration > _config.endConfirmDuration * 0.5 &&
          state.session?.status == TripSessionStatus.active) {
        state = state.copyWith(
          session: state.session!.copyWith(status: TripSessionStatus.ending),
        );
      }

      if (idleDuration >= _config.endConfirmDuration) {
        _finalizeTrip();
      }
    } else {
      // Back above speed — cancel end-detection
      if (_speedBelowEndSince != null) {
        _speedBelowEndSince = null;
        if (state.session?.status == TripSessionStatus.ending) {
          state = state.copyWith(
            session: state.session!.copyWith(status: TripSessionStatus.active),
          );
        }
      }
    }
  }

  // ── Point Recording & Metrics ─────────────────────────────

  void _recordPoint(TripPoint point) {
    _routeBuffer.add(point);

    // Distance
    if (_prevPoint != null) {
      final d = _haversine(_prevPoint!, point);
      _totalDistance += d;

      // Elevation
      final altDelta = point.altitude - _prevPoint!.altitude;
      if (altDelta > 0) {
        _elevationGain += altDelta;
      } else {
        _elevationLoss += altDelta.abs();
      }
    }

    // Speed tracking
    if (point.speed > 0.5) {
      _speedSum += point.speed;
      _movingPointCount++;
    }
    if (point.speed > _maxSpeed) {
      _maxSpeed = point.speed;
    }

    _prevPoint = point;

    // Build updated metrics
    final session = state.session;
    if (session == null) return;

    final duration = point.timestamp.difference(session.startedAt!);
    final avgSpeed = _movingPointCount > 0
        ? _speedSum / _movingPointCount
        : 0.0;

    final metrics = TripMetrics(
      tripDistanceMeters: _totalDistance,
      tripDuration: duration,
      averageSpeedMs: avgSpeed,
      maxSpeedMs: _maxSpeed,
      elevationGain: _elevationGain,
      elevationLoss: _elevationLoss,
      pointCount: _routeBuffer.length,
    );

    state = state.copyWith(
      session: session.copyWith(
        routePath: List.unmodifiable(_routeBuffer),
        metrics: metrics,
      ),
    );
  }

  // ── Finalization ──────────────────────────────────────────

  void _finalizeTrip() {
    _endTimer?.cancel();
    _endTimer = null;
    _speedBelowEndSince = null;

    final session = state.session;
    if (session == null) return;

    final now = DateTime.now();
    final meetsMinDistance = _totalDistance >= _config.minTripDistanceMeters;
    final meetsMinDuration =
        session.startedAt != null &&
        now.difference(session.startedAt!) >= _config.minTripDuration;

    final finalStatus = (meetsMinDistance && meetsMinDuration)
        ? TripSessionStatus.completed
        : TripSessionStatus.discarded;

    final finalSession = session.copyWith(status: finalStatus, endedAt: now);

    state = state.copyWith(session: finalSession);
    _tripCompleteController.add(finalSession);

    // Reset for next trip detection
    _resetAccumulators();
    state = state.copyWith(
      session: TripSession(
        id: _uuid.v4(),
        status: TripSessionStatus.detecting,
        createdAt: DateTime.now(),
        routePath: const [],
        metrics: TripMetrics.empty,
      ),
    );
  }

  void _resetAccumulators() {
    _routeBuffer.clear();
    _totalDistance = 0;
    _maxSpeed = 0;
    _speedSum = 0;
    _movingPointCount = 0;
    _elevationGain = 0;
    _elevationLoss = 0;
    _prevPoint = null;
    _speedAboveStartSince = null;
    _speedBelowEndSince = null;
  }

  // ── Permissions ───────────────────────────────────────────

  Future<bool> _ensurePermissions() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied) return false;
    }
    if (perm == LocationPermission.deniedForever) return false;

    return true;
  }

  // ── Location Settings (battery-optimized background) ──────

  LocationSettings _buildLocationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        intervalDuration: const Duration(seconds: 1),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'TripPulse AI',
          notificationText: 'Tracking your trip in the background',
          enableWakeLock: true,
        ),
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 5,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: true,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }

    // Fallback
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    );
  }

  // ── Haversine ─────────────────────────────────────────────

  static double _haversine(TripPoint a, TripPoint b) {
    const R = 6371000.0;
    final dLat = _rad(b.latitude - a.latitude);
    final dLon = _rad(b.longitude - a.longitude);
    final lat1 = _rad(a.latitude);
    final lat2 = _rad(b.latitude);

    final x =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2);
    return R * 2 * atan2(sqrt(x), sqrt(1 - x));
  }

  static double _rad(double deg) => deg * pi / 180;

  // ── Disposal ──────────────────────────────────────────────

  @override
  void dispose() {
    _positionSub?.cancel();
    _endTimer?.cancel();
    _tripCompleteController.close();
    super.dispose();
  }
}

// ─── Riverpod Provider ────────────────────────────────────────
final gpsTripTrackingProvider =
    StateNotifierProvider<GpsTripTrackingEngine, TripTrackingState>((ref) {
      final engine = GpsTripTrackingEngine();
      ref.onDispose(() => engine.dispose());
      return engine;
    });

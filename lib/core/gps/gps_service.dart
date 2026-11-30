import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_pipeline.dart';

/// Chunk 6 — GPS Service with optional V2 quality pipeline.
///
/// When [enableQualityPipelineV2] is true (controlled by Remote Config flag
/// [GpsQualityRemoteConfigKeys.pipelineV2Enabled]):
///   - Raw positions flow through [GpsQualityPipeline] before emission.
///   - [cleanStream] emits [CleanGpsSample] objects.
///   - [pointStream] still emits [GpsPoint] objects (mapped from CleanGpsSample)
///     for backward-compatibility with all existing consumers.
///
/// When false (legacy mode):
///   - The old simple accuracy filter and speed clamping are applied.
///   - [cleanStream] emits nothing.
///   - [pointStream] behaves exactly as before.
class GpsService {
  GpsService({
    bool enableQualityPipelineV2 = true,
    GpsQualityConfig pipelineConfig = GpsQualityConfig.defaults,
  }) : _v2Enabled = enableQualityPipelineV2,
       _pipeline = enableQualityPipelineV2
           ? GpsQualityPipeline(
               config: pipelineConfig,
               clock: () => DateTime.now(),
             )
           : null;

  final bool _v2Enabled;
  final GpsQualityPipeline? _pipeline;

  // ── Legacy fallback stationary lock state ──────────────────────────────────
  bool _legacyStationaryLocked = true;
  bool _legacyHasExitedStationaryLock = false;
  int _legacyMovingSamples = 0;
  int _legacyStationarySamples = 0;
  Position? _legacyPrevPosition;

  StreamSubscription<Position>? _positionSubscription;
  final _pointController = StreamController<GpsPoint>.broadcast();
  final _cleanController = StreamController<CleanGpsSample>.broadcast();

  /// Legacy backward-compatible stream of [GpsPoint].
  Stream<GpsPoint> get pointStream => _pointController.stream;

  /// V2 stream of cleaned/validated samples. Empty in legacy mode.
  Stream<CleanGpsSample> get cleanStream => _cleanController.stream;

  bool _isTracking = false;
  bool get isTracking => _isTracking;

  bool _developerSimulationActive = false;
  double _developerSimulationDistanceMeters = 0;
  bool _developerSimulationHasMoved = false;
  GpsPoint? _developerSimulationPreviousPoint;

  GpsPoint? _lastPoint;
  GpsPoint? get lastPoint => _lastPoint;

  /// Whether the V2 quality pipeline is active.
  bool get isV2Active => _v2Enabled;

  // ── Pipeline accessors (V2 only) ─────────────────────────────────────────

  double get pipelineTotalDistanceMeters => _developerSimulationActive
      ? _developerSimulationDistanceMeters
      : (_pipeline?.totalDistanceMeters ?? 0);
  double get pipelineConfirmedTopSpeedKmh =>
      _pipeline?.confirmedTopSpeedKmh ?? 0;
  double get pipelineAverageMovingSpeedKmh =>
      _pipeline?.averageMovingSpeedKmh ?? 0;
  int get pipelineMovingTimeSeconds => _pipeline?.movingTimeSeconds ?? 0;

  /// Last known GPS heading in degrees (0 = north, clockwise).
  double get pipelineLastHeadingDeg => _lastPoint?.heading ?? 0.0;

  /// Whether the session has ever genuinely moved and released stationary lock.
  bool get hasExitedStationaryLock => _developerSimulationActive
      ? _developerSimulationHasMoved
      : (_v2Enabled
            ? (_pipeline?.hasExitedStationaryLock ?? false)
            : _legacyHasExitedStationaryLock);

  /// Whether the current GPS state is locked to stationary.
  bool get isStationaryLocked => _v2Enabled
      ? (_pipeline?.isStationaryLocked ?? false)
      : _legacyStationaryLocked;

  Future<bool> requestPermission() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }
    if (permission == LocationPermission.deniedForever) return false;
    return true;
  }

  Future<void> startTracking() async {
    if (_isTracking) return;

    final hasPermission = await requestPermission();
    if (!hasPermission) {
      throw Exception('Location permission denied');
    }

    _isTracking = true;
    _pipeline?.reset();
    _legacyStationaryLocked = true;
    _legacyHasExitedStationaryLock = false;
    _legacyMovingSamples = 0;
    _legacyStationarySamples = 0;
    _legacyPrevPosition = null;

    // ── Platform-specific settings for background GPS ──────────────────────
    // Android: use a foreground service with a visible notification so the OS
    //          never kills the GPS subscription when the app is backgrounded.
    // iOS:     request always-on location, disable auto-pause, and explicitly
    //          allow background location updates.
    LocationSettings locationSettings;

    if (Platform.isAndroid) {
      locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0, // V2 pipeline owns filtering; no native pre-filter
        forceLocationManager: false,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'TripRank — Trip Recording',
          notificationText: 'Your trip is being recorded in the background.',
          enableWakeLock: true,
        ),
      );
    } else if (Platform.isIOS) {
      locationSettings = AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    } else {
      locationSettings = const LocationSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
      );
    }

    _positionSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          _onPositionUpdate,
          onError: (e) {
            debugPrint('[GpsService] GPS stream error: $e');
          },
        );

    // Seed with last-known position so trip starts with valid coordinates
    Geolocator.getLastKnownPosition()
        .then((pos) {
          if (pos != null && _isTracking && _lastPoint == null) {
            _onPositionUpdate(pos);
          }
        })
        .catchError((_) {});

    Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 4),
          ),
        )
        .then((pos) {
          if (_isTracking && _lastPoint == null) {
            _onPositionUpdate(pos);
          }
        })
        .catchError((_) {});
  }

  /// Starts an in-process GPS stream for developer drive testing.
  ///
  /// This deliberately bypasses platform location permissions but still emits
  /// through [pointStream], so the normal trip recorder, live route, map
  /// following, persistence, history, and recap paths are exercised.
  void startDeveloperSimulation() {
    if (_isTracking) return;
    _isTracking = true;
    _developerSimulationActive = true;
    _developerSimulationDistanceMeters = 0;
    _developerSimulationHasMoved = false;
    _developerSimulationPreviousPoint = null;
    _lastPoint = null;
    _pipeline?.reset();
  }

  /// Emits one authoritative point into an active developer simulation.
  void injectDeveloperPoint(GpsPoint point) {
    if (!_isTracking || !_developerSimulationActive) return;
    final previous = _developerSimulationPreviousPoint;
    if (previous != null) {
      final delta = calculateDistance(previous, point);
      if (delta.isFinite && delta >= 0) {
        _developerSimulationDistanceMeters += delta;
        if (delta >= 1 || point.speedKmh >= 3) {
          _developerSimulationHasMoved = true;
        }
      }
    }
    _developerSimulationPreviousPoint = point;
    _lastPoint = point;
    if (!_pointController.isClosed) _pointController.add(point);
  }

  /// Seeds pre-trip buffered points (collected during auto-drive verification)
  /// through the active quality pipeline so distance, stationary lock, and
  /// route geometry include the initial segment without losing mileage.
  List<GpsPoint> seedPreTripPoints(List<GpsPoint> points) {
    if (points.isEmpty) return const [];
    final seeded = <GpsPoint>[];
    for (final rawPoint in points) {
      if (_v2Enabled && _pipeline != null) {
        final clean = _pipeline.process(
          RawGpsSample(
            latitude: rawPoint.latitude,
            longitude: rawPoint.longitude,
            altitudeMeters: rawPoint.altitude,
            timestamp: rawPoint.timestamp,
            horizontalAccuracyMeters: rawPoint.accuracy,
            speedMps: rawPoint.speed,
            headingDegrees: rawPoint.heading >= 0 ? rawPoint.heading : null,
          ),
        );
        if (clean.isRejected) continue;
        final cleanedPoint = GpsPoint(
          latitude: clean.latitude,
          longitude: clean.longitude,
          altitude: clean.altitudeMeters,
          speed: clean.displaySpeedMps,
          heading: clean.headingDegrees,
          accuracy: clean.horizontalAccuracyMeters,
          timestamp: clean.timestamp,
          persistToRoute: clean.persistToRoute,
        );
        _lastPoint = cleanedPoint;
        seeded.add(cleanedPoint);
      } else {
        _lastPoint = rawPoint;
        seeded.add(rawPoint);
      }
    }
    return seeded;
  }

  void _onPositionUpdate(Position position) {
    if (_v2Enabled) {
      _onPositionUpdateV2(position);
    } else {
      _onPositionUpdateLegacy(position);
    }
  }

  // ── LEGACY path (with stationary lock) ───────────────────────────────────
  void _onPositionUpdateLegacy(Position position) {
    // Discard erratic points with poor satellite lock.
    // 65m matches the V2 pipeline threshold — urban iOS GPS commonly reports 40–65m.
    if (position.accuracy > 65.0) return;

    final rawSpeed = position.speed;
    double distFromPrev = 0;
    if (_legacyPrevPosition != null) {
      distFromPrev = Geolocator.distanceBetween(
        _legacyPrevPosition!.latitude,
        _legacyPrevPosition!.longitude,
        position.latitude,
        position.longitude,
      );
    }

    final isMovingCandidate =
        rawSpeed >= 1.0 && // ~3.6 km/h
        position.accuracy <= 65.0 && // raised from 30m to match V2 pipeline
        (_legacyPrevPosition == null || distFromPrev >= 1.0);

    if (_legacyStationaryLocked) {
      if (isMovingCandidate) {
        _legacyMovingSamples++;
        if (_legacyMovingSamples >= 3) {
          _legacyStationaryLocked = false;
          _legacyHasExitedStationaryLock = true;
          _legacyStationarySamples = 0;
        }
      } else {
        _legacyMovingSamples = 0;
      }
    } else {
      if (rawSpeed < 0.8 || distFromPrev < 1.0) {
        _legacyStationarySamples++;
        if (_legacyStationarySamples >= 2) {
          _legacyStationaryLocked = true;
          _legacyMovingSamples = 0;
        }
      } else {
        _legacyStationarySamples = 0;
      }
    }

    final isFirstPoint = _lastPoint == null;
    final persistToRoute =
        isFirstPoint || (!_legacyStationaryLocked && distFromPrev >= 5.0);

    final cleanSpeed = _legacyStationaryLocked
        ? 0.0
        : (rawSpeed < 0.8 ? 0.0 : rawSpeed);
    _legacyPrevPosition = position;

    final point = GpsPoint(
      latitude: position.latitude,
      longitude: position.longitude,
      altitude: position.altitude,
      speed: cleanSpeed,
      heading: position.heading,
      accuracy: position.accuracy,
      timestamp: position.timestamp,
      persistToRoute: persistToRoute,
    );

    _lastPoint = point;
    _pointController.add(point);
  }

  // ── V2 path (quality pipeline) ─────────────────────────────────────────────

  void _onPositionUpdateV2(Position position) {
    final raw = RawGpsSample(
      latitude: position.latitude,
      longitude: position.longitude,
      altitudeMeters: position.altitude,
      timestamp: position.timestamp,
      horizontalAccuracyMeters: position.accuracy,
      // Treat speed <= 0 as null: iOS reports -1.0 when Doppler is unavailable
      // (simulator, cold start, low-signal). Passing 0.0 instead of null
      // bypasses the pipeline's delta-speed fallback and keeps the stationary
      // lock permanently engaged. Null lets path ② (position-delta) fire.
      speedMps: position.speed > 0 ? position.speed : null,
      // speedAccuracy available on Android only — Position exposes it
      speedAccuracyMps: position.speedAccuracy >= 0
          ? position.speedAccuracy
          : null,
      headingDegrees: position.heading >= 0 ? position.heading : null,
    );

    final clean = _pipeline!.process(raw);

    // Emit CleanGpsSample on V2 stream for diagnostics
    if (!_cleanController.isClosed) {
      _cleanController.add(clean);
    }

    // A rejected sample must NEVER become an authoritative route point,
    // enter _accumulatedRoute, or update _lastPoint. Live UI retains last valid state.
    if (clean.isRejected) {
      if (kDebugMode) {
        debugPrint(
          '[GpsV2] rejected: ${clean.rejectionReason.name} '
          'acc=${position.accuracy.toStringAsFixed(0)}m',
        );
      }
      return;
    }

    // Map to GpsPoint for backward-compatible consumers.
    // Use clean display speed (EMA smoothed + stationary locked) for live UI.
    final point = GpsPoint(
      latitude: clean.latitude,
      longitude: clean.longitude,
      altitude: clean.altitudeMeters,
      speed: clean.displaySpeedMps,
      heading: clean.headingDegrees,
      accuracy: clean.horizontalAccuracyMeters,
      timestamp: clean.timestamp,
      persistToRoute: clean.persistToRoute,
    );

    _lastPoint = point;
    if (!_pointController.isClosed) {
      _pointController.add(point);
    }
  }

  Future<void> stopTracking() async {
    _isTracking = false;
    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _developerSimulationActive = false;
    _developerSimulationPreviousPoint = null;
  }

  /// Calculates distance between two points in metres using Haversine formula.
  /// Preserved as a static utility for legacy consumers.
  static double calculateDistance(GpsPoint a, GpsPoint b) {
    const R = 6371000.0;
    final dLat = _toRadians(b.latitude - a.latitude);
    final dLon = _toRadians(b.longitude - a.longitude);
    final lat1 = _toRadians(a.latitude);
    final lat2 = _toRadians(b.latitude);

    final x =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2);
    final c = 2 * atan2(sqrt(x), sqrt(1 - x));
    return R * c;
  }

  static double _toRadians(double degrees) => degrees * pi / 180;

  Future<void> dispose() async {
    await stopTracking();
    await _pointController.close();
    await _cleanController.close();
  }
}

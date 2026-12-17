import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/features/trip_history/viewmodel/trip_history_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'package:trip_pulse_ai/ui/onboarding/sample_route.dart';

const bool _internalDriveSimulator = bool.fromEnvironment(
  'TRIPRANK_INTERNAL_TOOLS',
  defaultValue: false,
);

bool developerDriveSimulatorAvailable({
  bool debugBuild = kDebugMode,
  bool internalBuild = _internalDriveSimulator,
}) => debugBuild || internalBuild || reviewerToolsUnlocked;

class DeveloperDriveSimulationState {
  final bool isRunning;
  final int emittedPoints;
  final int totalPoints;

  const DeveloperDriveSimulationState({
    this.isRunning = false,
    this.emittedPoints = 0,
    this.totalPoints = 48,
  });

  double get progress => totalPoints == 0 ? 0 : emittedPoints / totalPoints;
}

class DeveloperDriveSimulator
    extends StateNotifier<DeveloperDriveSimulationState> {
  DeveloperDriveSimulator(this._ref)
    : super(const DeveloperDriveSimulationState());

  final Ref _ref;
  Timer? _timer;
  static const int defaultTotalPoints = 48;

  /// Picks real Mapbox Directions road coordinates matching the configured mock
  /// region (or defaults to Islamabad's road route for +05:00 / non-US/UK).
  @visibleForTesting
  static List<LatLng> selectRoadPolyline({
    double? referenceLatitude,
    double? referenceLongitude,
    int? timeZoneOffsetHours,
  }) {
    if (referenceLatitude != null && referenceLongitude != null) {
      final candidates = <List<LatLng>>[
        pakistanSampleRoute,
        unitedKingdomSampleRoute,
        sampleRoute,
      ];
      var best = pakistanSampleRoute;
      var bestDist = double.infinity;
      for (final route in candidates) {
        final d = _haversineMeters(
          referenceLatitude,
          referenceLongitude,
          route.first.latitude,
          route.first.longitude,
        );
        if (d < bestDist) {
          bestDist = d;
          best = route;
        }
      }
      return best;
    }
    final offsetHours =
        timeZoneOffsetHours ?? DateTime.now().timeZoneOffset.inHours;
    if (offsetHours >= 4 && offsetHours <= 6) {
      return pakistanSampleRoute;
    }
    if (offsetHours >= -1 && offsetHours <= 2) {
      return unitedKingdomSampleRoute;
    }
    return sampleRoute;
  }

  /// Generates [pointCount] points sampled smoothly along real road geometry
  /// with realistic city -> avenue -> expressway -> cool-down speeds so every
  /// coordinate stays on road and displacement matches speed cleanly.
  @visibleForTesting
  static List<GpsPoint> buildRoadSimulationRoute({
    double? referenceLatitude,
    double? referenceLongitude,
    int? timeZoneOffsetHours,
    DateTime? startTime,
    int pointCount = defaultTotalPoints,
  }) {
    final road = selectRoadPolyline(
      referenceLatitude: referenceLatitude,
      referenceLongitude: referenceLongitude,
      timeZoneOffsetHours: timeZoneOffsetHours,
    );
    if (road.isEmpty || pointCount <= 0) return const [];
    final originTime = startTime ?? DateTime.now();

    // Precompute cumulative distance along the real road polyline.
    final cumulative = List<double>.filled(road.length, 0.0);
    for (var i = 1; i < road.length; i++) {
      cumulative[i] =
          cumulative[i - 1] +
          _haversineMeters(
            road[i - 1].latitude,
            road[i - 1].longitude,
            road[i].latitude,
            road[i].longitude,
          );
    }
    final totalRoadMeters = cumulative.last;

    // Step along the road at realistic speed tiers:
    // teal (<50) -> green (50-80) -> yellow (80-110) -> orange (110-160) -> ramp down
    double targetSpeedKmhForIndex(int i, int total) {
      final frac = total <= 1 ? 0.0 : i / (total - 1);
      if (frac < 0.18) {
        return 36.0 + (frac / 0.18) * 12.0; // 36..48 km/h
      } else if (frac < 0.38) {
        return 56.0 + ((frac - 0.18) / 0.20) * 20.0; // 56..76 km/h
      } else if (frac < 0.64) {
        return 86.0 + ((frac - 0.38) / 0.26) * 20.0; // 86..106 km/h
      } else if (frac < 0.84) {
        return 114.0 + ((frac - 0.64) / 0.20) * 20.0; // 114..134 km/h
      } else {
        return 76.0 - ((frac - 0.84) / 0.16) * 42.0; // 76..34 km/h
      }
    }

    final targetDistances = List<double>.filled(pointCount, 0.0);
    final speedsKmh = List<double>.filled(pointCount, 0.0);
    for (var i = 0; i < pointCount; i++) {
      final spd = targetSpeedKmhForIndex(i, pointCount);
      speedsKmh[i] = spd;
      if (i > 0) {
        targetDistances[i] = targetDistances[i - 1] + (spd / 3.6);
      }
    }

    // Scale total travel distance onto the real road polyline if needed, while
    // capping speed-consistent spacing.
    final rawTotal = targetDistances.last;
    final scale = (rawTotal > 0 && totalRoadMeters > 0)
        ? math.min(1.0, (totalRoadMeters * 0.96) / rawTotal)
        : 1.0;

    final sampledCoords = <LatLng>[];
    for (var i = 0; i < pointCount; i++) {
      final dist = (targetDistances[i] * scale).clamp(0.0, totalRoadMeters);
      sampledCoords.add(_interpolateAlongPolyline(road, cumulative, dist));
    }

    final points = <GpsPoint>[];
    for (var i = 0; i < pointCount; i++) {
      final curr = sampledCoords[i];
      final next = i < pointCount - 1 ? sampledCoords[i + 1] : curr;
      final prev = i > 0 ? sampledCoords[i - 1] : curr;
      final heading = i < pointCount - 1
          ? _bearingDegrees(curr, next)
          : _bearingDegrees(prev, curr);
      points.add(
        GpsPoint(
          latitude: curr.latitude,
          longitude: curr.longitude,
          altitude: 0,
          speed: (speedsKmh[i] * scale) / 3.6,
          heading: heading,
          accuracy: 3,
          timestamp: originTime.add(Duration(seconds: i)),
        ),
      );
    }
    return points;
  }

  static LatLng _interpolateAlongPolyline(
    List<LatLng> road,
    List<double> cumulative,
    double targetMeters,
  ) {
    if (road.length == 1 || targetMeters <= 0) return road.first;
    if (targetMeters >= cumulative.last) return road.last;
    for (var i = 1; i < cumulative.length; i++) {
      if (cumulative[i] >= targetMeters) {
        final segStart = cumulative[i - 1];
        final segLen = cumulative[i] - segStart;
        final t = segLen <= 0 ? 0.0 : (targetMeters - segStart) / segLen;
        final a = road[i - 1];
        final b = road[i];
        return LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
      }
    }
    return road.last;
  }

  static double _bearingDegrees(LatLng a, LatLng b) {
    final lat1 = a.latitude * math.pi / 180.0;
    final lat2 = b.latitude * math.pi / 180.0;
    final dLng = (b.longitude - a.longitude) * math.pi / 180.0;
    final y = math.sin(dLng) * math.cos(lat2);
    final x =
        math.cos(lat1) * math.sin(lat2) -
        math.sin(lat1) * math.cos(lat2) * math.cos(dLng);
    return (math.atan2(y, x) * 180.0 / math.pi + 360.0) % 360.0;
  }

  static double _haversineMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const r = 6371000.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLng = (lng2 - lng1) * math.pi / 180.0;
    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final h =
        sinLat * sinLat +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            sinLng *
            sinLng;
    return 2 * r * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
  }

  Future<void> start() async {
    if (!developerDriveSimulatorAvailable() || state.isRunning) return;
    final recorder = _ref.read(tripRecordingProvider.notifier);
    final recording = _ref.read(tripRecordingProvider);
    if (recording.status != RecordingState.idle) {
      throw StateError('Finish the current trip before starting a simulation.');
    }

    final mock = _ref.read(developerMockLocationProvider);
    final routePoints = buildRoadSimulationRoute(
      referenceLatitude: mock.enabled ? mock.latitude : null,
      referenceLongitude: mock.enabled ? mock.longitude : null,
      startTime: DateTime.now(),
      pointCount: defaultTotalPoints,
    );

    await recorder.startTrip(
      isManual: true,
      startSource: 'developer_simulation',
      developerSimulation: true,
    );
    if (_ref.read(tripRecordingProvider).status != RecordingState.recording) {
      throw StateError('The simulated drive could not be started.');
    }

    state = DeveloperDriveSimulationState(
      isRunning: true,
      emittedPoints: 0,
      totalPoints: routePoints.length,
    );
    _emitPoint(0, routePoints);
    var index = 1;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_ref.read(tripRecordingProvider).status != RecordingState.recording) {
        timer.cancel();
        state = const DeveloperDriveSimulationState();
        return;
      }
      _emitPoint(index, routePoints);
      index++;
      if (index >= routePoints.length) {
        timer.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 300));
        await recorder.stopTrip();
        _ref.invalidate(dashboardTripsProvider);
        _ref.invalidate(driverScoreProvider);
        _ref.invalidate(tripHistoryProvider);
        state = const DeveloperDriveSimulationState();
      }
    });
  }

  void _emitPoint(int index, List<GpsPoint> routePoints) {
    final template = routePoints[index];
    final point = GpsPoint(
      latitude: template.latitude,
      longitude: template.longitude,
      altitude: template.altitude,
      speed: template.speed,
      heading: template.heading,
      accuracy: template.accuracy,
      timestamp: DateTime.now(),
    );
    debugPrint(
      '[DevSim] step ${index + 1}/${routePoints.length} '
      'lat=${point.latitude.toStringAsFixed(6)} '
      'lng=${point.longitude.toStringAsFixed(6)} '
      'speed=${point.speedKmh.toStringAsFixed(1)}km/h '
      'heading=${point.heading.toStringAsFixed(1)}',
    );
    _ref.read(tripRecordingProvider.notifier).injectDeveloperGpsPoint(point);
    state = DeveloperDriveSimulationState(
      isRunning: true,
      emittedPoints: index + 1,
      totalPoints: routePoints.length,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final developerDriveSimulatorProvider =
    StateNotifierProvider<
      DeveloperDriveSimulator,
      DeveloperDriveSimulationState
    >((ref) => DeveloperDriveSimulator(ref));

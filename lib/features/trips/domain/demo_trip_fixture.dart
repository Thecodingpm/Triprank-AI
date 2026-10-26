import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'demo_long_route.dart';
import 'demo_road_routes.dart';

/// Road geometry retrieved from Mapbox Directions, not invented waypoints.
/// Timing and scores are sample values, not measurements from a real driver.
/// These fixtures stay in memory and never enter the user's trip repository.
abstract final class DemoTripFixture {
  static final DateTime latestDriveStart = DateTime(2026, 10, 10, 9);

  /// Total demo trips generated. Cycles through the 5 real road routes
  /// multiple times (varied dates/times/scores) to give testers a fuller
  /// trip history to browse, rather than a single real route per cycle.
  static const int _sampleDriveCount = 15;

  static Trip get defaultDemoTrip => createDemoTrip();
  static Trip createDemoTrip() => _buildTrip(0);

  static Trip get longDrive => _buildLongTrip();

  /// The long mixed-speed drive comes first, so it's the demo's latest trip.
  static List<Trip> get sampleDrives => List.unmodifiable([
    _buildLongTrip(),
    ...List.generate(_sampleDriveCount, _buildTrip),
  ]);
  static DriverScoreState get demoScore => DriverScoreState(
    overallScore: 90,
    totalTrips: _sampleDriveCount + 1,
    totalDistanceKm:
        demoRoadDistancesKm.fold(0.0, (sum, value) => sum + value) *
            (_sampleDriveCount / demoRoadRoutes.length) +
        _longTripKm,
    streak: 4,
    isLoading: false,
  );
  static const _names = [
    'Market Street to Nob Hill',
    'Embarcadero to Marina',
    'Castro to Twin Peaks',
    'Pacific Heights to Presidio',
    'Mission to Financial District',
  ];
  static const _minutes = [8, 14, 21, 16, 12];
  static const _scores = [86.0, 92.0, 88.0, 94.0, 90.0];
  static const double _longTripKm = 25.6;

  /// A ~26 km drive mixing slow city streets, a fast freeway stretch and
  /// medium roads, with events where they'd plausibly happen — in town, on
  /// the merge, at freeway speed, at the exit — so the quality-colored
  /// route shows a real mix of green, amber and red stretches.
  static Trip _buildLongTrip() {
    final start = latestDriveStart.add(const Duration(hours: 3));
    const measure = Distance();
    final times = <DateTime>[start];
    var elapsedMs = 0.0;
    for (var i = 1; i < demoLongRoute.length; i++) {
      final meters = measure(demoLongRoute[i - 1], demoLongRoute[i]);
      final kmh = math.max(5.0, demoLongRouteSpeedsKmh[i - 1]);
      elapsedMs += meters / (kmh / 3.6) * 1000;
      times.add(start.add(Duration(milliseconds: elapsedMs.round())));
    }
    final route = List<GpsPoint>.unmodifiable([
      for (var i = 0; i < demoLongRoute.length; i++)
        GpsPoint(
          latitude: demoLongRoute[i].latitude,
          longitude: demoLongRoute[i].longitude,
          altitude: 0,
          speed: demoLongRouteSpeedsKmh[i] / 3.6,
          heading: 0,
          accuracy: 5,
          timestamp: times[i],
        ),
    ]);

    final freewayStart = demoLongRouteSpeedsKmh.indexWhere((v) => v > 85);
    final freewayEnd = demoLongRouteSpeedsKmh.lastIndexWhere((v) => v > 85);
    DrivingEvent eventAt(
      int index,
      DrivingEventType type,
      double intensity,
      String id,
    ) {
      final p = route[index.clamp(0, route.length - 1)];
      return DrivingEvent(
        id: 'demo-long-$id',
        type: type,
        latitude: p.latitude,
        longitude: p.longitude,
        intensity: intensity,
        timestamp: p.timestamp,
      );
    }

    int alongFreeway(double share) =>
        freewayStart + ((freewayEnd - freewayStart) * share).round();
    final events = List<DrivingEvent>.unmodifiable([
      // Downtown: a quick turn and a late brake (caution).
      eventAt(
        (route.length * 0.06).round(),
        DrivingEventType.sharpTurn,
        0.5,
        'city-turn',
      ),
      eventAt(
        (route.length * 0.14).round(),
        DrivingEventType.harshBraking,
        0.5,
        'city-brake',
      ),
      // Merging onto the freeway too hard (caution).
      eventAt(
        freewayStart - 3,
        DrivingEventType.harshAcceleration,
        0.55,
        'merge',
      ),
      // Risky moments at freeway speed (poor), and an overtake (caution).
      eventAt(
        alongFreeway(0.25),
        DrivingEventType.harshBraking,
        0.85,
        'freeway-brake',
      ),
      eventAt(
        alongFreeway(0.4),
        DrivingEventType.harshAcceleration,
        0.5,
        'overtake',
      ),
      eventAt(
        alongFreeway(0.55),
        DrivingEventType.sharpTurn,
        0.8,
        'lane-change',
      ),
      eventAt(alongFreeway(0.75), DrivingEventType.phoneUsage, 0.6, 'phone'),
      // Braking hard at the exit, then a sudden stop near the end (poor).
      eventAt(freewayEnd + 2, DrivingEventType.harshBraking, 0.88, 'exit'),
      eventAt(
        (route.length * 0.97).round(),
        DrivingEventType.suddenStop,
        0.6,
        'stop',
      ),
    ]);
    int count(DrivingEventType type) =>
        events.where((e) => e.type == type).length;

    final moving = demoLongRouteSpeedsKmh.where((v) => v > 3);
    final duration = times.last.difference(start);
    return Trip(
      id: 'local-demo-long',
      name: 'Union Square to Pacifica',
      startTime: start,
      endTime: start.add(duration),
      status: TripStatus.completed,
      route: route,
      events: events,
      startAddress: 'Union Square',
      endAddress: 'Pacifica',
      analytics: TripAnalytics.empty.copyWith(
        overallScore: 74,
        totalDistanceKm: _longTripKm,
        totalDuration: duration,
        avgSpeedKmh: moving.reduce((a, b) => a + b) / moving.length,
        maxSpeedKmh: demoLongRouteSpeedsKmh.reduce(math.max),
        grade: 'C',
        harshBrakingCount: count(DrivingEventType.harshBraking),
        harshAccelerationCount: count(DrivingEventType.harshAcceleration),
        sharpTurnCount: count(DrivingEventType.sharpTurn),
        suddenStopCount: count(DrivingEventType.suddenStop),
        phoneUsageCount: count(DrivingEventType.phoneUsage),
      ),
    );
  }

  static Trip _buildTrip(int index) {
    // Cycle through the 5 real routes repeatedly across a longer history —
    // still genuine road-snapped geometry each time, just driven again on
    // a different day, same way a real commuter re-drives the same roads.
    final routeIndex = index % demoRoadRoutes.length;
    final start = latestDriveStart.subtract(
      Duration(days: index, hours: (index * 7) % 13),
    );
    final minutes = (_minutes[routeIndex] + (index % 5) - 2).clamp(5, 60);
    final duration = Duration(minutes: minutes);
    final coords = demoRoadRoutes[routeIndex];
    final km = demoRoadDistancesKm[routeIndex];
    final speed = km / (minutes / 60);
    // Place sample timestamps by traveled distance, rather than vertex count.
    const measure = Distance();
    final cumulative = <double>[0];
    for (var i = 1; i < coords.length; i++) {
      cumulative.add(cumulative.last + measure(coords[i - 1], coords[i]));
    }
    final totalDistance = cumulative.last;
    final route = List<GpsPoint>.unmodifiable(
      List.generate(coords.length, (i) {
        final progress = totalDistance > 0
            ? cumulative[i] / totalDistance
            : 0.0;
        // Realistic point-to-point speed, not a flat constant: ramps up
        // from a stop, cruises, eases back down near the end (like real
        // city driving), plus gentle variation along the way (turns,
        // lights, traffic flow) — so the speed-colored route line has
        // real bands to show instead of one flat color.
        final ramp = math.sin(progress * math.pi).clamp(0.25, 1.0);
        final wobble = 1 + 0.3 * math.sin(progress * math.pi * 5 + routeIndex);
        final pointSpeedKmh = (speed * ramp * wobble).clamp(4.0, speed * 1.6);
        return GpsPoint(
          latitude: coords[i].latitude,
          longitude: coords[i].longitude,
          altitude: 0,
          speed: pointSpeedKmh / 3.6,
          heading: 0,
          accuracy: 5,
          timestamp: start.add(
            Duration(
              microseconds: (duration.inMicroseconds * progress).round(),
            ),
          ),
        );
      }),
    );
    final name = _names[routeIndex];
    final score = (_scores[routeIndex] + ((index % 7) - 3)).clamp(65.0, 98.0);
    final maxPointSpeedKmh = route
        .map((p) => p.speedKmh)
        .fold(0.0, (max, v) => v > max ? v : max);
    final events = _demoEvents(route, score, index);
    return Trip(
      id: index == 0 ? 'local-demo-only' : 'local-demo-${index + 1}',
      name: name,
      startTime: start,
      endTime: start.add(duration),
      status: TripStatus.completed,
      route: route,
      events: events,
      startAddress: name.split(' to ').first,
      endAddress: name.split(' to ').last,
      analytics: TripAnalytics.empty.copyWith(
        overallScore: score,
        totalDistanceKm: km,
        totalDuration: duration,
        avgSpeedKmh: speed,
        maxSpeedKmh: maxPointSpeedKmh,
        grade: 'A',
        harshBrakingCount: _count(events, DrivingEventType.harshBraking),
        harshAccelerationCount: _count(
          events,
          DrivingEventType.harshAcceleration,
        ),
        sharpTurnCount: _count(events, DrivingEventType.sharpTurn),
        suddenStopCount: _count(events, DrivingEventType.suddenStop),
      ),
    );
  }

  static int _count(List<DrivingEvent> events, DrivingEventType type) =>
      events.where((e) => e.type == type).length;

  /// A few driving events sized to the demo score (roughly one per 5 points
  /// below 99), so the quality-colored demo route agrees with its score:
  /// 95+ stays all green, an 86 shows a couple of marked stretches.
  static List<DrivingEvent> _demoEvents(
    List<GpsPoint> route,
    double score,
    int index,
  ) {
    const types = [
      DrivingEventType.harshBraking,
      DrivingEventType.sharpTurn,
      DrivingEventType.harshAcceleration,
    ];
    final count = ((99 - score) / 5).floor().clamp(0, 3);
    return List.unmodifiable([
      for (var k = 0; k < count; k++)
        () {
          final at =
              route[((k + 1) / (count + 1) * (route.length - 1)).round()];
          return DrivingEvent(
            id: 'demo-$index-$k',
            type: types[(index + k) % types.length],
            latitude: at.latitude,
            longitude: at.longitude,
            // The lowest-scoring demos get one strong event.
            intensity: score < 88 && k == 0 ? 0.85 : 0.5,
            timestamp: at.timestamp,
          );
        }(),
    ]);
  }

  static List<MapCoordinate> extractRoute(Trip trip) => trip.route
      .where(
        (p) =>
            p.latitude.isFinite &&
            p.longitude.isFinite &&
            p.latitude.abs() <= 90 &&
            p.longitude.abs() <= 180,
      )
      .map((p) => MapCoordinate(p.latitude, p.longitude))
      .toList(growable: false);
}

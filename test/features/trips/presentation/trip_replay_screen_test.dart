import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/replay/trip_replay_engine.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/route_visualization.dart';
import 'package:trip_pulse_ai/features/trips/presentation/trip_replay_screen.dart';

GpsPoint _point(double lat, double speedKmh) => GpsPoint(
  latitude: lat,
  longitude: 0,
  altitude: 0,
  speed: speedKmh / 3.6,
  heading: 0,
  accuracy: 3,
  timestamp: DateTime(2026),
);

Trip _tripWithVaryingSpeed() {
  // 10 points: slow, then fast, then slow again, so pointColors has more
  // than one color to actually test the slicing — a flat-speed trip would
  // pass the length checks below even with the old flat-color behavior.
  final route = [
    for (var i = 0; i < 4; i++) _point(i * 0.001, 20),
    for (var i = 4; i < 7; i++) _point(i * 0.001, 110),
    for (var i = 7; i < 10; i++) _point(i * 0.001, 20),
  ];
  return Trip(
    id: 't1',
    startTime: DateTime(2026),
    status: TripStatus.completed,
    route: route,
    events: const [],
  );
}

void main() {
  group('replayRouteColorsAtFrame', () {
    test('returns null when there is no base color (short/flat trip)', () {
      expect(replayRouteColorsAtFrame(null, 3), isNull);
      expect(replayRouteColorsAtFrame(const [], 3), isNull);
    });

    test('slices to the visible prefix, matching replayRouteAtFrame length', () {
      final trip = _tripWithVaryingSpeed();
      final full = RouteVisualization.pointColors(trip)!;
      expect(full.length, trip.route.length);

      const visibleLength = 5;
      final sliced = replayRouteColorsAtFrame(full, visibleLength)!;
      expect(sliced.length, visibleLength);
      expect(sliced, full.sublist(0, visibleLength));
    });

    test(
      'pads with the last known color for the interpolated head point '
      'that replayRouteAtFrame appends beyond the real route',
      () {
        final trip = _tripWithVaryingSpeed();
        final full = RouteVisualization.pointColors(trip)!;

        // replayRouteAtFrame appends exactly one extra coordinate for the
        // live interpolated position — mirror that with length+1.
        final sliced = replayRouteColorsAtFrame(full, full.length + 1)!;
        expect(sliced.length, full.length + 1);
        expect(sliced.last, full.last);
      },
    );

    test('at full progress, matches the full per-point color list exactly', () {
      final trip = _tripWithVaryingSpeed();
      final full = RouteVisualization.pointColors(trip)!;
      final sliced = replayRouteColorsAtFrame(full, full.length)!;
      expect(sliced, full);
    });

    test(
      'the route is not a single flat color — confirms the trip actually '
      'has varying speed and this is a real coloring check, not a vacuous one',
      () {
        final trip = _tripWithVaryingSpeed();
        final full = RouteVisualization.pointColors(trip)!;
        expect(full.toSet().length, greaterThan(1));
      },
    );
  });

  group('replayRouteAtFrame / replayRouteColorsAtFrame length agreement', () {
    test('colors length always matches the coordinates length at a mid frame', () {
      final trip = _tripWithVaryingSpeed();
      final frame = ReplayFrame(
        latitude: 0.0045,
        longitude: 0,
        heading: 0,
        speedKmh: 90,
        altitude: 0,
        progress: 0.5,
        elapsed: const Duration(seconds: 17),
        totalDuration: const Duration(seconds: 35),
        segmentIndex: 4,
        segmentFraction: 0.5,
      );
      final coords = replayRouteAtFrame(trip.route, frame);
      final colors = replayRouteColorsAtFrame(
        RouteVisualization.pointColors(trip),
        coords.length,
      );
      expect(colors!.length, coords.length);
    });
  });
}

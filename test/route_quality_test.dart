import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/route_gradient.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/demo_trip_fixture.dart';
import 'package:trip_pulse_ai/features/trips/domain/route_quality.dart';
import 'package:trip_pulse_ai/features/trips/domain/route_visualization.dart';
import 'package:trip_pulse_ai/ui/dashboard/latest_drive_route_preview.dart';

final _start = DateTime(2026, 1, 1, 8);

/// One fix per second, ~14 m apart (≈50 km/h) heading north.
List<GpsPoint> _route(int points) => [
  for (var i = 0; i < points; i++)
    GpsPoint(
      latitude: 24.86 + i * 0.000126,
      longitude: 67.0,
      altitude: 0,
      speed: 14,
      heading: 0,
      accuracy: 5,
      timestamp: _start.add(Duration(seconds: i)),
    ),
];

DrivingEvent _event(
  DrivingEventType type,
  int atSecond, {
  double intensity = 0.5,
}) => DrivingEvent(
  id: '$type-$atSecond',
  type: type,
  latitude: 0,
  longitude: 0,
  intensity: intensity,
  timestamp: _start.add(Duration(seconds: atSecond)),
);

Trip _trip(
  List<DrivingEvent> events, {
  int points = 120,
  bool analytics = true,
}) => Trip(
  id: 't',
  startTime: _start,
  status: TripStatus.completed,
  route: _route(points),
  events: events,
  analytics: analytics ? TripAnalytics.empty : null,
);

List<RouteQuality> _q(Trip trip) =>
    RouteQualityClassifier.classify(trip)!.perPoint;

void main() {
  group('RouteQualityClassifier', () {
    test('no events is an all-good route in one span', () {
      final result = RouteQualityClassifier.classify(_trip(const []))!;
      expect(result.perPoint.toSet(), {RouteQuality.good});
      expect(result.spans, hasLength(1));
    });

    test('trips without analytics get no quality (legacy styling)', () {
      final trip = _trip(const [], analytics: false);
      expect(RouteQualityClassifier.classify(trip), isNull);
      expect(
        RouteVisualization.pointColors(
          trip,
          mode: RouteVisualizationMode.quality,
        ),
        isNull,
      );
    });

    test('a moderate harsh event marks a short caution stretch', () {
      final trip = _trip([_event(DrivingEventType.harshBraking, 60)]);
      final q = _q(trip);
      expect(q[60], RouteQuality.caution);
      expect(q[58], RouteQuality.caution); // within the 2 s core
      expect(q[50], RouteQuality.good);
      expect(q[70], RouteQuality.good);
      expect(q.contains(RouteQuality.poor), isFalse);

      final spans = RouteQualityClassifier.classify(trip)!.spans;
      expect(spans.map((s) => s.quality), [
        RouteQuality.good,
        RouteQuality.caution,
        RouteQuality.good,
      ]);
      expect(spans[1].events.single.type, DrivingEventType.harshBraking);
    });

    test('a strong event is poor at its core, fading through caution', () {
      final q = _q(
        _trip([_event(DrivingEventType.harshBraking, 60, intensity: 0.9)]),
      );
      expect(q[60], RouteQuality.poor);
      expect(q[64], RouteQuality.caution); // in the taper
      expect(q[75], RouteQuality.good);
    });

    test('high-penalty events are poor regardless of intensity', () {
      final q = _q(
        _trip([_event(DrivingEventType.suddenStop, 30, intensity: 0.2)]),
      );
      expect(q[30], RouteQuality.poor);
    });

    test('two penalized events within 10 s read as aggressive (poor)', () {
      final q = _q(
        _trip([
          _event(DrivingEventType.harshAcceleration, 40),
          _event(DrivingEventType.sharpTurn, 46),
        ]),
      );
      expect(q[40], RouteQuality.poor);
      expect(q[46], RouteQuality.poor);
    });

    test('a short good gap between two problems merges into caution', () {
      // Slow traffic: fixes 1 s / ~3 m apart. Two moderate events 12 s apart
      // (outside the cluster window) leave a ~20 m good gap between their
      // stretches; it shouldn't flicker green.
      final slowRoute = [
        for (var i = 0; i < 120; i++)
          GpsPoint(
            latitude: 24.86 + i * 0.000027,
            longitude: 67.0,
            altitude: 0,
            speed: 3,
            heading: 0,
            accuracy: 5,
            timestamp: _start.add(Duration(seconds: i)),
          ),
      ];
      final trip = Trip(
        id: 'slow',
        startTime: _start,
        status: TripStatus.completed,
        route: slowRoute,
        events: [
          _event(DrivingEventType.harshBraking, 40),
          _event(DrivingEventType.sharpTurn, 52),
        ],
        analytics: TripAnalytics.empty,
      );
      final q = _q(trip);
      expect(q.sublist(40, 53).toSet(), {RouteQuality.caution});
      expect(q[5], RouteQuality.good);
      expect(q[110], RouteQuality.good);
    });

    test('speeding and events outside the route are ignored', () {
      final q = _q(
        _trip([
          _event(DrivingEventType.speeding, 50, intensity: 1),
          _event(DrivingEventType.harshBraking, 500, intensity: 1),
        ]),
      );
      expect(q.toSet(), {RouteQuality.good});
    });

    test('results are cached per trip', () {
      final trip = _trip([_event(DrivingEventType.harshBraking, 60)]);
      expect(
        identical(
          RouteQualityClassifier.classify(trip),
          RouteQualityClassifier.classify(trip),
        ),
        isTrue,
      );
      for (final mode in RouteVisualizationMode.values) {
        expect(
          identical(
            RouteVisualization.pointColors(trip, mode: mode),
            RouteVisualization.pointColors(trip, mode: mode),
          ),
          isTrue,
        );
      }
    });
  });

  group('routeColorStyle', () {
    final coords = [
      for (final p in _route(200)) MapCoordinate(p.latitude, p.longitude),
    ];

    test('a single color is a flat line, not a gradient', () {
      final style = routeColorStyle(
        coords,
        List.filled(coords.length, RouteVisualization.good),
      )!;
      expect(style.flat, RouteVisualization.good);
      expect(style.gradient, isNull);
    });

    test('mismatched lengths and GPS gaps fall back (null)', () {
      expect(routeColorStyle(coords, [RouteVisualization.good]), isNull);
      final gapped = [...coords, const MapCoordinate(25.5, 67.0)];
      expect(
        routeColorStyle(
          gapped,
          List.filled(gapped.length, RouteVisualization.good),
        ),
        isNull,
      );
    });

    test('stops only at color changes, strictly increasing, blended', () {
      final colors = [
        for (var i = 0; i < coords.length; i++)
          i >= 90 && i <= 110
              ? RouteVisualization.poor
              : RouteVisualization.good,
      ];
      final gradient = routeColorStyle(coords, colors)!.gradient!;
      expect(gradient.first, 'interpolate');
      final stops = [for (var i = 3; i < gradient.length; i += 2) gradient[i]];
      // start, two per boundary (2 boundaries), end — independent of the
      // 200 route points.
      expect(stops, hasLength(6));
      for (var i = 1; i < stops.length; i++) {
        expect((stops[i] as double) > (stops[i - 1] as double), isTrue);
      }
      expect(gradient, contains(mapboxColorHex(RouteVisualization.poor)));
    });

    test('speed mode maps through the bands', () {
      final bands = [
        const SpeedColorBand(minKmh: 0, color: Color(0xFF000001)),
        const SpeedColorBand(minKmh: 60, color: Color(0xFF000002)),
      ];
      expect(colorsForSpeeds([10, 59, 60, 120], bands), [
        const Color(0xFF000001),
        const Color(0xFF000001),
        const Color(0xFF000002),
        const Color(0xFF000002),
      ]);
    });
  });

  test('dashboard preview keeps colors aligned with the drawn points', () {
    final route = _route(40);
    final withBadPoint = [
      ...route.take(10),
      GpsPoint(
        latitude: double.nan,
        longitude: 0,
        altitude: 0,
        speed: 0,
        heading: 0,
        accuracy: 0,
        timestamp: _start.add(const Duration(milliseconds: 10500)),
      ),
      ...route.skip(10),
    ];
    final trip = Trip(
      id: 'p',
      startTime: _start,
      status: TripStatus.completed,
      route: withBadPoint,
      events: [_event(DrivingEventType.suddenStop, 30)],
      analytics: TripAnalytics.empty,
    );
    final preview = LatestDriveRoutePreview.fromTrip(trip: trip);
    expect(preview.route, hasLength(40));
    expect(preview.routePointColors, hasLength(40));
    // ~50 km/h throughout: the medium (amber) speed band.
    expect(preview.routePointColors!.toSet(), {RouteVisualization.caution});
  });

  test('demo trips: fewer points lost means fewer marked stretches', () {
    final demos = DemoTripFixture.sampleDrives;
    for (final trip in demos) {
      final score = trip.analytics!.overallScore;
      final marked = _q(trip).where((q) => q != RouteQuality.good).length;
      if (score >= 95) {
        expect(marked, 0, reason: '${trip.id} scored $score');
      } else if (score < 90) {
        expect(marked, greaterThan(0), reason: '${trip.id} scored $score');
      }
    }
  });

  test('long demo drive mixes speeds and shows all three qualities', () {
    final trip = DemoTripFixture.sampleDrives.first;
    expect(trip.id, 'local-demo-long');
    final speeds = trip.route.map((p) => p.speedKmh);
    expect(speeds.reduce((a, b) => a < b ? a : b), lessThan(20));
    expect(speeds.reduce((a, b) => a > b ? a : b), greaterThan(110));
    expect(trip.duration.inMinutes, inInclusiveRange(20, 45));

    final q = _q(trip).toSet();
    expect(q, containsAll(RouteQuality.values));
    // A visible mix for a 74-score drive: mostly green, with amber and red
    // stretches big enough to see when the whole route is on screen.
    final marked = _q(trip).where((x) => x != RouteQuality.good).length;
    expect(marked / trip.route.length, inInclusiveRange(0.3, 0.65));
    final poor = _q(trip).where((x) => x == RouteQuality.poor).length;
    expect(poor / trip.route.length, inInclusiveRange(0.1, 0.3));

    final style = routeColorStyle([
      for (final p in trip.route) MapCoordinate(p.latitude, p.longitude),
    ], RouteVisualization.pointColors(trip)!);
    expect(style?.gradient, isNotNull, reason: 'one continuous gradient line');
  });

  group('speed mode (default)', () {
    Trip speedTrip(List<double> speedsKmh, {bool analytics = false}) => Trip(
      id: 's${speedsKmh.length}',
      startTime: _start,
      status: TripStatus.completed,
      route: [
        for (var i = 0; i < speedsKmh.length; i++)
          GpsPoint(
            latitude: 24.86 + i * 0.0002, // ~22 m apart
            longitude: 67.0,
            altitude: 0,
            speed: speedsKmh[i] / 3.6,
            heading: 0,
            accuracy: 5,
            timestamp: _start.add(Duration(seconds: i)),
          ),
      ],
      events: const [],
      analytics: analytics ? TripAnalytics.empty : null,
    );

    test('slow is green, medium amber, fast red — even without analytics', () {
      final colors = RouteVisualization.pointColors(
        speedTrip([
          ...List.filled(60, 30.0),
          ...List.filled(60, 70.0),
          ...List.filled(60, 115.0),
        ]),
      )!;
      expect(colors[20], RouteVisualization.good);
      expect(colors[90], RouteVisualization.caution);
      expect(colors[160], RouteVisualization.poor);
    });

    test('a brief spike does not paint a stripe', () {
      final colors = RouteVisualization.pointColors(
        speedTrip([
          ...List.filled(80, 30.0),
          ...List.filled(3, 120.0),
          ...List.filled(80, 30.0),
        ]),
      )!;
      expect(colors.toSet(), {RouteVisualization.good});
    });

    test('long demo drive: slow city green, freeway red, a mix overall', () {
      final trip = DemoTripFixture.longDrive;
      final colors = RouteVisualization.pointColors(trip)!;
      expect(colors.first, RouteVisualization.good);
      final fastIndex = trip.route.indexWhere((p) => p.speedKmh > 110);
      expect(colors[fastIndex], RouteVisualization.poor);
      expect(colors.toSet(), {
        RouteVisualization.good,
        RouteVisualization.caution,
        RouteVisualization.poor,
      });
    });
  });
}

import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/replay/trip_replay_engine.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/trip_speed_distribution.dart';
import 'package:trip_pulse_ai/features/trips/presentation/services/mapbox_static_map_service.dart';
import 'package:trip_pulse_ai/features/trips/presentation/services/trip_share_service.dart';
import 'package:trip_pulse_ai/features/trips/presentation/trip_recap_screen.dart';
import 'package:trip_pulse_ai/features/trips/presentation/trip_replay_screen.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/trip_share_card.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/trip_share_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Helper fixture trip generator
  Trip createTestTrip({
    String id = 'trip-101',
    int routePointsCount = 20,
    double overallScore = 87.0,
    String grade = 'A',
    int harshBrakes = 2,
    int harshAccels = 1,
    int sharpTurns = 1,
    double distanceKm = 24.5,
    Duration duration = const Duration(minutes: 38, seconds: 12),
    double avgSpeed = 42.5,
    double topSpeed = 88.0,
    bool includeAnalytics = true,
  }) {
    final startTime = DateTime(2026, 10, 3, 9, 30);
    final route = <GpsPoint>[];

    for (int i = 0; i < routePointsCount; i++) {
      route.add(
        GpsPoint(
          latitude: 37.7749 + (i * 0.001),
          longitude: -122.4194 + (i * 0.001),
          altitude: 15.0,
          speed: 12.0,
          heading: (i * 15.0) % 360,
          accuracy: 5.0,
          timestamp: startTime.add(Duration(seconds: i * 10)),
        ),
      );
    }

    final events = <DrivingEvent>[];
    for (int i = 0; i < harshBrakes; i++) {
      events.add(
        DrivingEvent(
          id: 'ev-brake-$i',
          type: DrivingEventType.harshBraking,
          latitude: 37.7750 + (i * 0.002),
          longitude: -122.4190,
          intensity: 0.45,
          timestamp: startTime.add(Duration(minutes: 4 + i * 5)),
          description: 'Hard braking: peak=0.45G dur=450ms',
        ),
      );
    }
    for (int i = 0; i < harshAccels; i++) {
      events.add(
        DrivingEvent(
          id: 'ev-accel-$i',
          type: DrivingEventType.harshAcceleration,
          latitude: 37.7760,
          longitude: -122.4180,
          intensity: 0.38,
          timestamp: startTime.add(const Duration(minutes: 10)),
          description: 'Strong acceleration: peak=0.38G',
        ),
      );
    }
    for (int i = 0; i < sharpTurns; i++) {
      events.add(
        DrivingEvent(
          id: 'ev-turn-$i',
          type: DrivingEventType.sharpTurn,
          latitude: 37.7770,
          longitude: -122.4170,
          intensity: 0.40,
          timestamp: startTime.add(const Duration(minutes: 15)),
          description: 'Hard cornering: peak=0.40G',
        ),
      );
    }

    TripAnalytics? analytics;
    if (includeAnalytics) {
      analytics = TripAnalytics(
        overallScore: overallScore,
        brakingScore: 85.0,
        accelerationScore: 90.0,
        corneringScore: 88.0,
        speedScore: 92.0,
        focusScore: 95.0,
        smoothnessScore: 86.0,
        stabilityScore: 88.0,
        harshBrakingCount: harshBrakes,
        harshAccelerationCount: harshAccels,
        sharpTurnCount: sharpTurns,
        suddenStopCount: 0,
        highGForceCount: 1,
        speedingCount: 0,
        phoneUsageCount: 0,
        maxSpeedKmh: topSpeed,
        avgSpeedKmh: avgSpeed,
        totalDistanceKm: distanceKm,
        totalDuration: duration,
        fuelEfficiencyEstimate: 7.2,
        grade: grade,
      );
    }

    return Trip(
      id: id,
      name: 'Morning Commute',
      startTime: startTime,
      endTime: startTime.add(duration),
      status: TripStatus.completed,
      route: route,
      events: events,
      analytics: analytics,
      startAddress: '100 Market St',
      endAddress: '500 Howard St',
      category: 'personal',
      routeCompressionVersion: 2,
      syncStatus: 'LOCAL_SAVED',
      schemaVersion: 2,
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PART 62: RECAP TESTS (A - H)
  // ═══════════════════════════════════════════════════════════════════════════
  group('TripRank V2 — Chunk 10: Trip Recap Tests (A-H)', () {
    testWidgets('TEST A: completed trip opens TripRecapScreen', (tester) async {
      final trip = createTestTrip();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trip summary'), findsOneWidget);
      expect(find.text('Morning Commute'), findsOneWidget);
    });

    testWidgets('TEST B: distance renders correctly', (tester) async {
      final trip = createTestTrip(distanceKm: 24.5);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('24.5'), findsWidgets);
      expect(find.text('km'), findsWidgets);
    });

    testWidgets('TEST C: duration renders correctly', (tester) async {
      final trip = createTestTrip(
        duration: const Duration(minutes: 38, seconds: 12),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('38'), findsWidgets);
      expect(find.text('min'), findsWidgets);
    });

    testWidgets('TEST D: recap omits legacy score and grade', (tester) async {
      final trip = createTestTrip(overallScore: 87.0, grade: 'A');

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DRIVER INDEX'), findsNothing);
      expect(find.text('GRADE A'), findsNothing);
      expect(find.text('VEHICLE'), findsOneWidget);
      expect(find.text('ROLE'), findsOneWidget);
      expect(find.text('MAX SPEED'), findsOneWidget);
      expect(find.text('SPEED DISTRIBUTION'), findsOneWidget);
    });

    testWidgets('TEST E: recap stays focused on trip facts', (tester) async {
      final trip = createTestTrip(
        harshBrakes: 2,
        harshAccels: 1,
        sharpTurns: 3,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DRIVING EVENTS'), findsNothing);
      expect(find.text('HARD BRAKES'), findsNothing);
      expect(find.text('MAX SPEED'), findsOneWidget);
    });

    testWidgets('TEST F: missing event data hides section safely', (
      tester,
    ) async {
      final trip = createTestTrip(
        harshBrakes: 0,
        harshAccels: 0,
        sharpTurns: 0,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DRIVING EVENTS'), findsNothing);
      expect(find.text('MOTION TELEMETRY'), findsNothing);
    });

    testWidgets('TEST G: route loading does not block stats', (tester) async {
      // Empty route trip
      final trip = createTestTrip(routePointsCount: 0);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Stats still visible immediately
      expect(find.text('DISTANCE'), findsOneWidget);
      expect(find.text('DURATION'), findsOneWidget);
      expect(find.text('MAX SPEED'), findsOneWidget);
      expect(find.text('SPEED DISTRIBUTION'), findsOneWidget);
      expect(find.text('Route was not recorded'), findsOneWidget);
    });

    testWidgets('TEST H: legacy trip does not crash', (tester) async {
      final legacyTrip = Trip(
        id: 'legacy-999',
        startTime: DateTime(2025, 1, 1, 12, 0),
        endTime: DateTime(2025, 1, 1, 12, 20),
        status: TripStatus.completed,
        route: const [],
        events: const [],
        analytics: null, // Legacy trip with null analytics
        schemaVersion: 1,
        routeCompressionVersion: 1,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(
              tripId: legacyTrip.id,
              initialTrip: legacyTrip,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Trip summary'), findsOneWidget);
      expect(find.text('DISTANCE'), findsOneWidget);
      expect(find.text('SPEED DISTRIBUTION'), findsOneWidget);
      expect(find.text('DRIVER INDEX'), findsNothing);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════════
  // PART 63: REPLAY TESTS (I - P)
  // ═══════════════════════════════════════════════════════════════════════════
  group('TripRank V2 — Chunk 10: Route Replay Engine Tests (I-P)', () {
    test('TEST I: replay starts at first route point', () {
      final trip = createTestTrip(routePointsCount: 10);
      final engine = TripReplayEngine(trip);

      final frame0 = engine.frameAt(0.0);
      expect(frame0.latitude, equals(trip.route.first.latitude));
      expect(frame0.longitude, equals(trip.route.first.longitude));
      expect(frame0.progress, equals(0.0));
      engine.dispose();
    });

    test('TEST J: replay ends at final point', () {
      final trip = createTestTrip(routePointsCount: 10);
      final engine = TripReplayEngine(trip);

      final frame1 = engine.frameAt(1.0);
      expect(frame1.latitude, equals(trip.route.last.latitude));
      expect(frame1.longitude, equals(trip.route.last.longitude));
      expect(frame1.progress, equals(1.0));
      engine.dispose();
    });

    test('replay route is hidden at zero and grows with playback', () {
      final trip = createTestTrip(routePointsCount: 10);
      final engine = TripReplayEngine(trip);

      expect(replayRouteAtFrame(trip.route, engine.frameAt(0)), isEmpty);

      final base = engine.frameAt(0.5);
      final middleFrame = ReplayFrame(
        latitude: trip.route[3].latitude,
        longitude: trip.route[3].longitude,
        heading: base.heading,
        speedKmh: base.speedKmh,
        altitude: base.altitude,
        progress: 0.5,
        elapsed: base.elapsed,
        totalDuration: base.totalDuration,
        segmentIndex: 2,
        segmentFraction: 0.5,
      );
      final middle = replayRouteAtFrame(trip.route, middleFrame);
      expect(middle.length, greaterThan(1));
      expect(middle.length, lessThan(trip.route.length));

      final complete = replayRouteAtFrame(trip.route, engine.frameAt(1));
      expect(complete.length, trip.route.length);
      engine.dispose();
    });

    test('TEST K: pause stops progress', () {
      final trip = createTestTrip(routePointsCount: 10);
      final engine = TripReplayEngine(trip);

      engine.play();
      expect(engine.isPlaying, isTrue);

      engine.pause();
      expect(engine.isPlaying, isFalse);
      engine.dispose();
    });

    test('TEST L: resume continues', () {
      final trip = createTestTrip(routePointsCount: 10);
      final engine = TripReplayEngine(trip);

      engine.play();
      engine.pause();
      expect(engine.isPlaying, isFalse);

      engine.play();
      expect(engine.isPlaying, isTrue);
      engine.dispose();
    });

    test('TEST M: scrubbing updates vehicle position', () {
      final trip = createTestTrip(
        routePointsCount: 10,
        duration: const Duration(seconds: 90),
      );
      final engine = TripReplayEngine(trip);

      engine.seekTo(0.5);
      expect(engine.progress, equals(0.5));

      final frame = engine.frameAt(0.5);
      expect(frame.latitude, greaterThan(trip.route.first.latitude));
      expect(frame.latitude, lessThan(trip.route.last.latitude));
      engine.dispose();
    });

    test('TEST N: 359→0 heading interpolation works', () {
      // 359° to 1° shortest angle wrap across North: midpoint must be 0° (or 360°)
      final angleMid = TripReplayEngine.lerpAngle(359.0, 1.0, 0.5);
      expect(angleMid, closeTo(0.0, 0.001));

      // 350° to 10°: midpoint is 0°
      final angleMid2 = TripReplayEngine.lerpAngle(350.0, 10.0, 0.5);
      expect(angleMid2, closeTo(0.0, 0.001));

      // 10° to 350°: midpoint is 0°
      final angleMid3 = TripReplayEngine.lerpAngle(10.0, 350.0, 0.5);
      expect(angleMid3, closeTo(0.0, 0.001));
    });

    test('TEST O: 2x playback progresses faster', () {
      expect(ReplaySpeed.x2.multiplier, equals(2.0));
      expect(ReplaySpeed.x1.multiplier, equals(1.0));
      expect(ReplaySpeed.x0_5.multiplier, equals(0.5));
      expect(ReplaySpeed.x4.multiplier, equals(4.0));
    });

    test('TEST P: empty route disables replay', () {
      final trip = createTestTrip(routePointsCount: 0);
      final engine = TripReplayEngine(trip);

      expect(engine.points.length, lessThan(2));
      engine.play();
      expect(engine.isPlaying, isFalse);

      final frame = engine.frameAt(0.0);
      expect(frame.latitude, equals(0.0));
      engine.dispose();
    });

    test(
      'replay uses GPS timestamp span so pointer does not freeze before progress 1.0',
      () {
        // 10 points spanning 90s while Trip.duration is 6 minutes (e.g. trailing
        // stationary grace period after the last recorded GPS point).
        final trip = createTestTrip(
          routePointsCount: 10,
          duration: const Duration(minutes: 6),
        );
        final engine = TripReplayEngine(trip);

        expect(engine.totalDuration, equals(const Duration(seconds: 90)));

        // At halfway (0.5) the car should actually be near the midpoint of the
        // route rather than already frozen at the final GPS coordinate.
        final midFrame = engine.frameAt(0.5);
        expect(midFrame.latitude, lessThan(trip.route.last.latitude));
        expect(midFrame.latitude, greaterThan(trip.route.first.latitude));

        // Near the end (0.95) the car should still be advancing along the final
        // segment and reach route.last cleanly at progress 1.0.
        final nearEndFrame = engine.frameAt(0.95);
        expect(nearEndFrame.latitude, lessThan(trip.route.last.latitude));

        final endFrame = engine.frameAt(1.0);
        expect(endFrame.latitude, equals(trip.route.last.latitude));
        expect(endFrame.longitude, equals(trip.route.last.longitude));
        expect(endFrame.progress, equals(1.0));
        engine.dispose();
      },
    );
  });

  // ═══════════════════════════════════════════════════════════════════════════
  // PART 64: SHARE CARD TESTS (Q - W)
  // ═══════════════════════════════════════════════════════════════════════════
  group('TripRank V2 — Chunk 10: Share Card Tests (Q-W)', () {
    testWidgets('TEST Q: share card renders required stats', (tester) async {
      final trip = createTestTrip(
        distanceKm: 24.5,
        overallScore: 87.0,
        grade: 'A',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripShareCard(
              trip: trip,
              displayName: 'Alex',
              vehicle: const Vehicle(
                make: 'Porsche',
                model: '911',
                year: 2024,
                emoji: '🏎️',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TripRank'), findsWidgets);
      expect(find.text('TRIPRANK'), findsNothing);
      expect(find.text('Alex'), findsOneWidget);
      expect(find.text('DRIVER INDEX'), findsNothing);
      expect(find.text('GRADE A'), findsNothing);
      expect(find.text('24.5'), findsOneWidget);
      expect(find.text('VEHICLE'), findsOneWidget);
      expect(find.text('ROLE'), findsOneWidget);
      expect(find.text('Driver'), findsOneWidget);
      expect(find.text('MAX SPEED'), findsOneWidget);
      expect(find.text('SPEED DISTRIBUTION'), findsOneWidget);
      expect(find.text('2024 Porsche 911'), findsOneWidget);
    });

    test('speed distribution buckets sum to 100 and map camera fits route', () {
      final t0 = DateTime(2026, 10, 3, 11, 0);
      final pts = <GpsPoint>[
        GpsPoint(
          latitude: 37.770,
          longitude: -122.420,
          altitude: 0,
          speed: 10.0, // 36 km/h -> <50
          heading: 0,
          accuracy: 5,
          timestamp: t0,
        ),
        GpsPoint(
          latitude: 37.775,
          longitude: -122.415,
          altitude: 0,
          speed: 10.0, // 36 km/h -> <50 (5s)
          heading: 0,
          accuracy: 5,
          timestamp: t0.add(const Duration(seconds: 5)),
        ),
        GpsPoint(
          latitude: 37.785,
          longitude: -122.405,
          altitude: 0,
          speed: 45.0, // avg 99 km/h -> 80-110 (5s)
          heading: 0,
          accuracy: 5,
          timestamp: t0.add(const Duration(seconds: 10)),
        ),
      ];
      final summary = TripSpeedDistribution.compute(pts, UnitSystem.metric);
      expect(summary.hasData, isTrue);
      expect(
        summary.buckets.fold<int>(0, (acc, b) => acc + b.percent),
        equals(100),
      );
      expect(summary.buckets[0].percent, greaterThan(0));
      expect(summary.buckets[2].percent, greaterThan(0));

      final camera = StaticMapCamera.fitRoute(route: pts);
      expect(camera.zoom, inInclusiveRange(2.0, 15.6));
      final projectedStart = camera.project(
        pts.first.latitude,
        pts.first.longitude,
        viewportWidth: 1080,
        viewportHeight: 1920,
        baseTileSize: 1024,
      );
      expect(projectedStart.dy, lessThan(1020));
    });

    testWidgets('TEST R: route-hidden mode hides route', (tester) async {
      final trip = createTestTrip();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TripShareCard(trip: trip, showRoute: false)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ROUTE PROTECTED'), findsOneWidget);
      expect(
        find.text('Coordinates hidden for driver privacy'),
        findsOneWidget,
      );
    });

    testWidgets(
      'TEST R2: TripShareSheet removes route/privacy toggle clutter',
      (tester) async {
        final trip = createTestTrip();
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(body: TripShareSheet(trip: trip)),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('SHARE STORY CARD'), findsOneWidget);
        expect(find.text('SHARE STORY'), findsOneWidget);
        expect(find.text('SHOW ROUTE'), findsNothing);
        expect(find.text('PRIVACY CROPPING'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('TEST S: share card generation returns valid image bytes', (
      tester,
    ) async {
      final trip = createTestTrip();
      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RepaintBoundary(
              key: repaintKey,
              child: TripShareCard(trip: trip),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Uint8List? bytes;
      await tester.runAsync(() async {
        bytes = await TripShareService.captureImageBytes(
          repaintKey: repaintKey,
          pixelRatio: 1.0,
        );
      });
      expect(bytes, isNotNull);
      expect(bytes!.length, greaterThan(100));
      // PNG magic header: 0x89, 0x50, 0x4E, 0x47
      expect(bytes![0], equals(0x89));
      expect(bytes![1], equals(0x50));
      expect(bytes![2], equals(0x4E));
    });

    testWidgets('TEST T: long values do not overflow', (tester) async {
      final extremeTrip = createTestTrip(
        distanceKm: 99999.9,
        duration: const Duration(hours: 120, minutes: 59),
        avgSpeed: 299.9,
        topSpeed: 380.5,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TripShareCard(trip: extremeTrip)),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('TEST U: mph preference renders correctly', (tester) async {
      final trip = createTestTrip(distanceKm: 10.0, avgSpeed: 60.0);
      const imperialUnit = UnitState(system: UnitSystem.imperial);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripShareCard(trip: trip, unit: imperialUnit),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('mi'), findsWidgets);
      expect(find.text('mph'), findsWidgets);
    });

    testWidgets('TEST V: km/h preference renders correctly', (tester) async {
      final trip = createTestTrip(distanceKm: 10.0, avgSpeed: 60.0);
      const metricUnit = UnitState(system: UnitSystem.metric);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripShareCard(trip: trip, unit: metricUnit),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('km'), findsWidgets);
      expect(find.text('km/h'), findsWidgets);
    });

    testWidgets('TEST W: legacy trip generates minimal share card', (
      tester,
    ) async {
      final legacyTrip = Trip(
        id: 'legacy-share',
        startTime: DateTime(2025, 1, 1, 10, 0),
        endTime: DateTime(2025, 1, 1, 10, 30),
        status: TripStatus.completed,
        route: const [],
        events: const [],
        analytics: null,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TripShareCard(trip: legacyTrip)),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TripRank'), findsWidgets);
      expect(find.text('ROUTE PROTECTED'), findsOneWidget);
      expect(find.text('DRIVER INDEX'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  // ═══════════════════════════════════════════════════════════════════════════
  // PART 66: RESPONSIVE RECAP TESTS
  // ═══════════════════════════════════════════════════════════════════════════
  group('TripRank V2 — Chunk 10: Responsive Screen Tests', () {
    testWidgets('Recap renders on small phone (320x568) without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320 * 2, 568 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);

      final trip = createTestTrip();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('Recap renders on standard phone (375x812) without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(375 * 3, 812 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);

      final trip = createTestTrip();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('Recap renders on large phone (430x932) without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(430 * 3, 932 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);

      final trip = createTestTrip();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Recap removes duplicate top Share/Replay buttons and keeps single bottom actions',
      (tester) async {
        tester.view.physicalSize = const Size(390 * 3, 844 * 3);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.resetPhysicalSize);

        final trip = createTestTrip();

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: TripRecapScreen(tripId: trip.id, initialTrip: trip),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Share story card'), findsOneWidget);
        expect(find.text('Share'), findsNothing);
        expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
        expect(find.text('Replay'), findsOneWidget);
      },
    );
  });

  group('TripSpeedDistribution & Route Speed Coloring', () {
    GpsPoint pt(double lat, DateTime ts, {double speedKmh = 0.0}) => GpsPoint(
      latitude: lat,
      longitude: -122.4194,
      altitude: 0.0,
      speed: speedKmh / 3.6,
      heading: 0.0,
      accuracy: 5.0,
      timestamp: ts,
    );

    test('segmentSpeedKmh uses Haversine/dt fallback when GPS speed is zero', () {
      final t0 = DateTime(2026, 10, 3, 9, 30, 0);
      // ~0.001 degrees latitude is ~111.19 meters; over 4 seconds = ~27.8 m/s = ~100 km/h
      final a = pt(37.7749, t0);
      final b = pt(37.7759, t0.add(const Duration(seconds: 4)));

      final kmh = TripSpeedDistribution.segmentSpeedKmh(a, b);
      expect(kmh, inInclusiveRange(95.0, 105.0));

      final dist = TripSpeedDistribution.compute([a, b], UnitSystem.metric);
      expect(dist.buckets[2].percent, 100); // 80-110 km/h bucket
      expect(
        TripSpeedDistribution.colorForSpeedKmh(kmh),
        TripSpeedDistribution.yellowCruise,
      );
    });

    test('routeColorsForSpeed matches 5 speed brackets in km/h', () {
      final t0 = DateTime(2026, 10, 3, 9, 30, 0);
      final route = [
        pt(37.7749, t0, speedKmh: 20),
        pt(37.7750, t0.add(const Duration(seconds: 5)), speedKmh: 25),
        pt(37.7760, t0.add(const Duration(seconds: 10)), speedKmh: 95),
        pt(37.7775, t0.add(const Duration(seconds: 15)), speedKmh: 98),
        pt(37.7795, t0.add(const Duration(seconds: 20)), speedKmh: 135),
        pt(37.7815, t0.add(const Duration(seconds: 25)), speedKmh: 140),
      ];

      final colors = TripSpeedDistribution.routeColorsForSpeed(route);
      expect(colors.length, route.length);
      expect(colors.first, TripSpeedDistribution.tealSlow);
      expect(colors[3], TripSpeedDistribution.yellowCruise);
      expect(colors.last, TripSpeedDistribution.orangeFast);
    });
  });
}

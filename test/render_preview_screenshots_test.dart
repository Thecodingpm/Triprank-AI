import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/demo_trip_fixture.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';

class _FakeScore extends StateNotifier<DriverScoreState>
    implements DriverScoreViewModel {
  _FakeScore(super.state);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeStore extends StateNotifier<RevenueCatState>
    implements RevenueCatService {
  _FakeStore() : super(const RevenueCatState(status: RCStatus.free));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _artifactDir =
    '/Users/ahmadmuaaz/.gemini/antigravity-ide/brain/42080e10-2c25-4b02-b91b-2488e32637a5';

Future<void> _capture(GlobalKey key, String filename) async {
  final boundary =
      key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return;
  final image = await boundary.toImage(pixelRatio: 2.0);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  if (byteData != null) {
    final file = File('$_artifactDir/$filename');
    await file.writeAsBytes(byteData.buffer.asUint8List());
  }
}

Widget _wrap(Widget child, GlobalKey key) {
  return MaterialApp(
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: Colors.black,
      splashFactory: NoSplash.splashFactory,
    ),
    home: Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: SizedBox(
          width: 393,
          child: RepaintBoundary(
            key: key,
            child: SingleChildScrollView(
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Render Screenshot A: Demo route', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();

    final demoTrip = DemoTripFixture.defaultDemoTrip;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driverScoreProvider.overrideWith(
            (_) => _FakeScore(DemoTripFixture.demoScore),
          ),
          dashboardTripsProvider.overrideWith((_) async => [demoTrip]),
          revenueCatServiceProvider.overrideWith((_) => _FakeStore()),
        ],
        child: _wrap(
          DashboardOverview(
            startKey: GlobalKey(),
            battleKey: GlobalKey(),
            mapProvider: MapProviderType.legacy,
            onStartTrip: () {},
          ),
          key,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => _capture(key, 'screenshot_demo_route.png'));
  });

  testWidgets('Render Screenshot B: Real trip route', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();

    final realTrip = Trip(
      id: 'real-trip-sunset',
      name: 'Pacific Heights to Marina',
      startTime: DateTime(2026, 10, 10, 19, 15),
      status: TripStatus.completed,
      route: [
        GpsPoint(
          latitude: 37.7930,
          longitude: -122.4340,
          altitude: 10,
          speed: 12,
          heading: 45,
          accuracy: 4,
          timestamp: DateTime(2026, 10, 10, 19, 15),
        ),
        GpsPoint(
          latitude: 37.7985,
          longitude: -122.4380,
          altitude: 10,
          speed: 12,
          heading: 45,
          accuracy: 4,
          timestamp: DateTime(2026, 10, 10, 19, 20),
        ),
        GpsPoint(
          latitude: 37.8040,
          longitude: -122.4410,
          altitude: 8,
          speed: 12,
          heading: 45,
          accuracy: 4,
          timestamp: DateTime(2026, 10, 10, 19, 25),
        ),
      ],
      events: const [],
      analytics: TripAnalytics.empty.copyWith(
        overallScore: 94,
        totalDistanceKm: 3.4,
        totalDuration: const Duration(minutes: 10),
        avgSpeedKmh: 20.4,
        maxSpeedKmh: 42.0,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driverScoreProvider.overrideWith(
            (_) => _FakeScore(
              const DriverScoreState(
                overallScore: 94,
                totalTrips: 1,
                totalDistanceKm: 3.4,
                streak: 1,
                isLoading: false,
              ),
            ),
          ),
          dashboardTripsProvider.overrideWith((_) async => [realTrip]),
          revenueCatServiceProvider.overrideWith((_) => _FakeStore()),
        ],
        child: _wrap(
          DashboardOverview(
            startKey: GlobalKey(),
            battleKey: GlobalKey(),
            mapProvider: MapProviderType.legacy,
            onStartTrip: () {},
          ),
          key,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => _capture(key, 'screenshot_real_route.png'));
  });

  testWidgets('Render Screenshot C: Route loading', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driverScoreProvider.overrideWith(
            (_) => _FakeScore(DemoTripFixture.demoScore),
          ),
          dashboardTripsProvider.overrideWith((_) {
            // Never completes to simulate loading state
            return Future<List<Trip>>.delayed(const Duration(hours: 1));
          }),
          revenueCatServiceProvider.overrideWith((_) => _FakeStore()),
        ],
        child: _wrap(
          DashboardOverview(
            startKey: GlobalKey(),
            battleKey: GlobalKey(),
            onStartTrip: () {},
          ),
          key,
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => _capture(key, 'screenshot_route_loading.png'));
  });

  testWidgets('Render Screenshot D: Missing route fallback', (tester) async {
    await tester.binding.setSurfaceSize(const Size(393, 852));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final key = GlobalKey();

    final noRouteTrip = Trip(
      id: 'no-route-trip',
      name: 'Evening Drive (No GPS)',
      startTime: DateTime(2026, 10, 10, 18, 30),
      status: TripStatus.completed,
      route: const [],
      events: const [],
      analytics: TripAnalytics.empty.copyWith(
        overallScore: 82,
        totalDistanceKm: 5.1,
        totalDuration: const Duration(minutes: 15),
        avgSpeedKmh: 20.4,
        maxSpeedKmh: 35.0,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          driverScoreProvider.overrideWith(
            (_) => _FakeScore(
              const DriverScoreState(
                overallScore: 82,
                totalTrips: 1,
                totalDistanceKm: 5.1,
                streak: 1,
                isLoading: false,
              ),
            ),
          ),
          dashboardTripsProvider.overrideWith((_) async => [noRouteTrip]),
          revenueCatServiceProvider.overrideWith((_) => _FakeStore()),
        ],
        child: _wrap(
          DashboardOverview(
            startKey: GlobalKey(),
            battleKey: GlobalKey(),
            onStartTrip: () {},
          ),
          key,
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() => _capture(key, 'screenshot_missing_route.png'));
  });
}

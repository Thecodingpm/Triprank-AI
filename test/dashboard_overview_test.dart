import 'dart:io';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_preview_map_style.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/demo_trip_fixture.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'package:trip_pulse_ai/ui/dashboard/latest_drive_route_preview.dart';
import 'package:trip_pulse_ai/ui/dashboard/zero_trip_location_preview.dart';

class _Score extends StateNotifier<DriverScoreState>
    implements DriverScoreViewModel {
  _Score(super.state);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Store extends StateNotifier<RevenueCatState>
    implements RevenueCatService {
  _Store() : super(const RevenueCatState(status: RCStatus.free));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'DashboardTest':
          '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      'MaterialIcons':
          '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final file = File(entry.value);
      if (await file.exists()) {
        final loader = FontLoader(entry.key)
          ..addFont(
            Future.value(ByteData.sublistView(await file.readAsBytes())),
          );
        await loader.load();
      }
    }
  });
  testWidgets('four tabs preserve existing branch destinations without Trips', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) =>
              MainNavigationShell(navigationShell: shell),
          branches: List.generate(
            5,
            (index) => StatefulShellBranch(
              routes: [
                GoRoute(
                  path: index == 0 ? '/' : '/branch$index',
                  builder: (context, state) => Text('Destination $index'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Trips'), findsNothing);
    for (final entry in {
      'Friends': 1,
      'Rank': 2,
      'Stats': 3,
      'Dash': 0,
    }.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text('Destination ${entry.value}'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final size in [const Size(320, 568), const Size(393, 852)]) {
    testWidgets(
      'dashboard empty state is honest and start action works at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var started = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              driverScoreProvider.overrideWith(
                (_) => _Score(const DriverScoreState(isLoading: false)),
              ),
              dashboardTripsProvider.overrideWith((_) async => <Trip>[]),
              revenueCatServiceProvider.overrideWith((_) => _Store()),
            ],
            child: MaterialApp(
              theme: ThemeData.dark().copyWith(
                splashFactory: NoSplash.splashFactory,
                textTheme: ThemeData.dark().textTheme.apply(
                  fontFamily: 'DashboardTest',
                ),
              ),
              home: Scaffold(
                backgroundColor: Colors.black,
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                    onStartTrip: () => started++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('YOUR FIRST ROUTE STARTS HERE'), findsOneWidget);
        expect(
          find.text('Start a drive and your route will appear here.'),
          findsOneWidget,
        );
        expect(find.text('85'), findsNothing);
        await tester.drag(find.byType(PageView), const Offset(-350, 0));
        await tester.pumpAndSettle();
        expect(find.text('Total distance').hitTestable(), findsOneWidget);
        expect(find.text('Across all your recorded trips.'), findsOneWidget);
        await tester.ensureVisible(find.text('Start trip'));
        await tester.tap(find.text('Start trip'));
        expect(started, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'latest drive without geometry keeps trip accessible; render layout',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driverScoreProvider.overrideWith(
              (_) => _Score(
                const DriverScoreState(
                  overallScore: 85,
                  totalTrips: 12,
                  totalDistanceKm: 148,
                  streak: 3,
                  isLoading: false,
                ),
              ),
            ),
            dashboardTripsProvider.overrideWith(
              (_) async => [
                Trip(
                  id: 'latest',
                  name: 'Evening drive',
                  startTime: DateTime(2026, 10, 9, 18, 24),
                  status: TripStatus.completed,
                  route: const [],
                  events: const [],
                ),
              ],
            ),
            revenueCatServiceProvider.overrideWith((_) => _Store()),
          ],
          child: MaterialApp(
            theme: ThemeData.dark().copyWith(
              splashFactory: NoSplash.splashFactory,
              textTheme: ThemeData.dark().textTheme.apply(
                fontFamily: 'DashboardTest',
              ),
            ),
            home: RepaintBoundary(
              key: boundaryKey,
              child: Scaffold(
                backgroundColor: Colors.black,
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                    onStartTrip: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Evening drive'), findsNothing);
      expect(find.text('Route unavailable'), findsOneWidget);
      expect(find.text('View all'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final image =
            await (boundaryKey.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '/tmp/triprank-dashboard-render.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    },
  );

  testWidgets(
    'dashboard with demo trips renders spacious layout with demo data',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final demoTrips = DemoTripFixture.sampleDrives;
      final demoScore = DemoTripFixture.demoScore;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driverScoreProvider.overrideWith((_) => _Score(demoScore)),
            revenueCatServiceProvider.overrideWith((_) => _Store()),
          ],
          child: MaterialApp(
            theme: ThemeData.dark().copyWith(
              splashFactory: NoSplash.splashFactory,
              textTheme: ThemeData.dark().textTheme.apply(
                fontFamily: 'DashboardTest',
              ),
            ),
            home: Scaffold(
              backgroundColor: Colors.black,
              body: SingleChildScrollView(
                child: DashboardOverview(
                  previewScore: demoScore,
                  previewTrips: demoTrips,
                  startKey: GlobalKey(),
                  battleKey: GlobalKey(),
                  onStartTrip: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Start trip'), findsOneWidget);
      expect(find.text('Latest Drive'), findsOneWidget);
      expect(find.text('Market Street to Nob Hill'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'MapboxTripMapAdapter preserves route points and tracks style loaded state',
    () async {
      final adapter = MapboxTripMapAdapter(
        theme: TripPreviewMapStyle.previewTheme,
      );
      expect(adapter.isStyleLoaded, isFalse);
      final points = DemoTripFixture.extractRoute(
        DemoTripFixture.defaultDemoTrip,
      );
      await adapter.setRoute(points);
      expect(adapter.route.length, points.length);

      adapter.notifyStyleLoaded();
      expect(adapter.isStyleLoaded, isTrue);
    },
  );

  group('CHUNK 1: ZERO-TRIP + LATEST-TRIP DASHBOARD REQUIREMENTS', () {
    testWidgets(
      'A. ZERO TRIPS + LOCATION AVAILABLE: renders real map at user position with zero-trip copy and no fake route',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final testSample = SocialLocationSample(
          latitude: 31.5204,
          longitude: 74.3587,
          heading: 90.0,
          speedKmh: 0.0,
          accuracyMeters: 5.0,
          timestamp: DateTime(2026, 10, 14, 12, 0),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              driverScoreProvider.overrideWith(
                (_) => _Score(const DriverScoreState(isLoading: false)),
              ),
              dashboardTripsProvider.overrideWith((_) async => <Trip>[]),
              revenueCatServiceProvider.overrideWith((_) => _Store()),
              socialLocationProvider.overrideWith(
                (ref) => Stream.value(
                  SocialLocationState(
                    SocialLocationStatus.ready,
                    sample: testSample,
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    mapProvider: MapProviderType.legacy,
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                    onStartTrip: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        // Zero-trip preview is rendered
        expect(find.byType(ZeroTripLocationPreview), findsOneWidget);
        expect(find.text('YOUR FIRST ROUTE STARTS HERE'), findsOneWidget);
        expect(
          find.text('Start a drive and your route will appear here.'),
          findsOneWidget,
        );

        // Trailing View all button is NOT present when 0 trips exist
        expect(find.text('View all'), findsNothing);

        // Real TripMapView is used
        expect(find.byType(TripMapView), findsOneWidget);
        final tripMap = tester.widget<TripMapView>(find.byType(TripMapView));

        // No fake route exists
        expect(tripMap.route, isEmpty);
        // Position matches real location
        expect(tripMap.initialCenter?.latitude, closeTo(31.5204, 0.0001));
        expect(tripMap.initialCenter?.longitude, closeTo(74.3587, 0.0001));
        expect(tripMap.theme.showLocationPuck, isTrue);

        // Start trip CTA is prominent
        expect(find.text('Start trip'), findsOneWidget);
      },
    );

    testWidgets(
      'B. ZERO TRIPS + LOCATION UNAVAILABLE: graceful state without fake location or crash',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              driverScoreProvider.overrideWith(
                (_) => _Score(const DriverScoreState(isLoading: false)),
              ),
              dashboardTripsProvider.overrideWith((_) async => <Trip>[]),
              revenueCatServiceProvider.overrideWith((_) => _Store()),
              socialLocationProvider.overrideWith(
                (ref) => Stream.value(
                  const SocialLocationState(
                    SocialLocationStatus.permissionDenied,
                    message:
                        'Location permission is needed to show your position.',
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    mapProvider: MapProviderType.legacy,
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                    onStartTrip: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.byType(ZeroTripLocationPreview), findsOneWidget);
        expect(find.text('YOUR FIRST ROUTE STARTS HERE'), findsOneWidget);
        expect(
          find.text('Start a drive and your route will appear here.'),
          findsOneWidget,
        );
        // No TripMapView with fake coordinates should be rendered
        expect(find.byType(TripMapView), findsNothing);
      },
    );

    testWidgets(
      'C. ONE OR MORE TRIPS: switches to latest real trip route and zero-trip message disappears',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final realTrip = Trip(
          id: 'real-trip-alpha',
          name: 'Morning Commute',
          startTime: DateTime(2026, 10, 14, 8, 30),
          status: TripStatus.completed,
          route: [
            GpsPoint(
              latitude: 31.5200,
              longitude: 74.3500,
              altitude: 0,
              speed: 30,
              heading: 45,
              accuracy: 3,
              timestamp: DateTime(2026, 10, 14, 8, 30),
            ),
            GpsPoint(
              latitude: 31.5300,
              longitude: 74.3600,
              altitude: 0,
              speed: 40,
              heading: 50,
              accuracy: 3,
              timestamp: DateTime(2026, 10, 14, 8, 35),
            ),
          ],
          events: const [],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              driverScoreProvider.overrideWith(
                (_) => _Score(
                  const DriverScoreState(
                    overallScore: 92,
                    totalTrips: 1,
                    totalDistanceKm: 4.5,
                    streak: 1,
                    isLoading: false,
                  ),
                ),
              ),
              dashboardTripsProvider.overrideWith((_) async => [realTrip]),
              revenueCatServiceProvider.overrideWith((_) => _Store()),
            ],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    mapProvider: MapProviderType.legacy,
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                    onStartTrip: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Zero-trip state is GONE
        expect(find.byType(ZeroTripLocationPreview), findsNothing);
        expect(find.text('YOUR FIRST ROUTE STARTS HERE'), findsNothing);

        // Latest drive route preview is present
        expect(find.byType(LatestDriveRoutePreview), findsOneWidget);
        final preview = tester.widget<LatestDriveRoutePreview>(
          find.byType(LatestDriveRoutePreview),
        );
        expect(preview.tripId, 'real-trip-alpha');
        expect(preview.route.length, 2);
        expect(preview.route[0].latitude, 31.5200);
        expect(preview.route[1].latitude, 31.5300);

        // Trailing "View all" is present
        expect(find.text('View all'), findsOneWidget);
      },
    );

    testWidgets(
      'D. NAVIGATION: View all and Start Trip callbacks fire properly',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(393, 852));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var viewAllPressed = 0;
        var startTripPressed = 0;

        final realTrip = Trip(
          id: 'real-trip-beta',
          name: 'Downtown Cruise',
          startTime: DateTime(2026, 10, 14, 10, 0),
          status: TripStatus.completed,
          route: [
            GpsPoint(
              latitude: 31.5200,
              longitude: 74.3500,
              altitude: 0,
              speed: 25,
              heading: 0,
              accuracy: 3,
              timestamp: DateTime(2026, 10, 14, 10, 0),
            ),
            GpsPoint(
              latitude: 31.5250,
              longitude: 74.3550,
              altitude: 0,
              speed: 35,
              heading: 0,
              accuracy: 3,
              timestamp: DateTime(2026, 10, 14, 10, 5),
            ),
          ],
          events: const [],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              driverScoreProvider.overrideWith(
                (_) => _Score(
                  const DriverScoreState(
                    overallScore: 85,
                    totalTrips: 1,
                    totalDistanceKm: 2.0,
                    streak: 1,
                    isLoading: false,
                  ),
                ),
              ),
              dashboardTripsProvider.overrideWith((_) async => [realTrip]),
              revenueCatServiceProvider.overrideWith((_) => _Store()),
            ],
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    mapProvider: MapProviderType.legacy,
                    onViewTrip: () => viewAllPressed++,
                    onStartTrip: () => startTripPressed++,
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('View all'));
        expect(viewAllPressed, 1);

        await tester.ensureVisible(find.text('Start trip'));
        await tester.tap(find.text('Start trip'));
        expect(startTripPressed, 1);
      },
    );

    testWidgets('E. VIEW ALL: opens the existing trip history destination', (
      tester,
    ) async {
      final trip = Trip(
        id: 'history-navigation-trip',
        name: 'Saved drive',
        startTime: DateTime(2026, 10, 14, 10),
        status: TripStatus.completed,
        route: const [],
        events: const [],
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => Scaffold(
              body: SingleChildScrollView(
                child: DashboardOverview(
                  startKey: GlobalKey(),
                  battleKey: GlobalKey(),
                  onStartTrip: () {},
                ),
              ),
            ),
          ),
          GoRoute(
            path: AppRoutes.tripHistory,
            builder: (context, state) =>
                const Scaffold(body: Text('Existing trip history destination')),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driverScoreProvider.overrideWith(
              (_) => _Score(
                const DriverScoreState(totalTrips: 1, isLoading: false),
              ),
            ),
            dashboardTripsProvider.overrideWith((_) async => [trip]),
            revenueCatServiceProvider.overrideWith((_) => _Store()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('View all'));
      await tester.pumpAndSettle();

      expect(find.text('Existing trip history destination'), findsOneWidget);
    });
  });
}

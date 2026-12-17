import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_preview_map_style.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/demo_trip_fixture.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'package:trip_pulse_ai/ui/dashboard/latest_drive_route_preview.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TRIPRANK V2 — LATEST DRIVE ROUTE PREVIEW TEST SUITE', () {
    // TEST A: demo trip contains route geometry
    test('TEST A: demo trip contains route geometry', () {
      final demoTrip = DemoTripFixture.defaultDemoTrip;
      expect(demoTrip.route.isNotEmpty, isTrue);
      expect(demoTrip.route.length, greaterThanOrEqualTo(2));

      final extracted = DemoTripFixture.extractRoute(demoTrip);
      expect(extracted.length, equals(demoTrip.route.length));

      for (final pt in extracted) {
        expect(pt.latitude.isFinite, isTrue);
        expect(pt.longitude.isFinite, isTrue);
        expect(pt.latitude, inInclusiveRange(-90.0, 90.0));
        expect(pt.longitude, inInclusiveRange(-180.0, 180.0));
      }
    });

    // TEST B: demo and real trip use same preview component
    testWidgets('TEST B: demo and real trip use same preview component', (
      tester,
    ) async {
      final demoTrip = DemoTripFixture.defaultDemoTrip;
      final realTrip = Trip(
        id: 'real-trip-123',
        name: 'Real Commute',
        startTime: DateTime(2026, 10, 10, 8, 0),
        status: TripStatus.completed,
        route: [
          GpsPoint(
            latitude: 37.7749,
            longitude: -122.4194,
            altitude: 0,
            speed: 10,
            heading: 0,
            accuracy: 5,
            timestamp: DateTime(2026, 10, 10, 8, 0),
          ),
          GpsPoint(
            latitude: 37.7849,
            longitude: -122.4094,
            altitude: 0,
            speed: 10,
            heading: 0,
            accuracy: 5,
            timestamp: DateTime(2026, 10, 10, 8, 5),
          ),
        ],
        events: const [],
      );

      // Render Demo preview
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LatestDriveRoutePreview.fromTrip(
                trip: demoTrip,
                isDemo: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LatestDriveRoutePreview), findsOneWidget);
      expect(find.byType(TripMapView), findsOneWidget);
      final demoMapView = tester.widget<TripMapView>(find.byType(TripMapView));
      expect(demoMapView.theme.hideLabels, isFalse);
      expect(
        demoMapView.theme.routeColor,
        equals(TripPreviewMapStyle.amberAccent),
      );

      // Render Real trip preview
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LatestDriveRoutePreview.fromTrip(
                trip: realTrip,
                isDemo: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LatestDriveRoutePreview), findsOneWidget);
      expect(find.byType(TripMapView), findsOneWidget);
      final realMapView = tester.widget<TripMapView>(find.byType(TripMapView));
      expect(realMapView.theme.hideLabels, isFalse);
      expect(
        realMapView.theme.routeColor,
        equals(TripPreviewMapStyle.amberAccent),
      );
    });

    // TEST C: route geometry is passed into preview
    testWidgets('TEST C: route geometry is passed into preview', (
      tester,
    ) async {
      final customPoints = [
        const MapCoordinate(37.7749, -122.4194),
        const MapCoordinate(37.7849, -122.4094),
        const MapCoordinate(37.7949, -122.3994),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(body: LatestDriveRoutePreview(route: customPoints)),
          ),
        ),
      );
      await tester.pump();

      final mapView = tester.widget<TripMapView>(find.byType(TripMapView));
      expect(mapView.route, orderedEquals(customPoints));
      expect(mapView.route.length, equals(customPoints.length));
      expect(mapView.route.first, equals(customPoints.first));
      expect(mapView.route.last, equals(customPoints.last));
    });

    // TEST D: empty route does not crash
    testWidgets('TEST D: empty route does not crash', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LatestDriveRoutePreview(route: [], isLoading: false),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LatestDriveRoutePreview), findsOneWidget);
      expect(find.text('Route unavailable'), findsOneWidget);
      expect(find.byType(TripMapView), findsNothing);
      expect(tester.takeException(), isNull);
    });

    // TEST E: route-loading state renders
    testWidgets('TEST E: route-loading state renders', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LatestDriveRoutePreview(route: [], isLoading: true),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LatestDriveRoutePreview), findsOneWidget);
      expect(find.text('Loading route preview…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    // TEST F: tapping preview opens TripRecapScreen
    testWidgets('TEST F: tapping preview opens TripRecapScreen', (
      tester,
    ) async {
      var tapped = false;
      final trip = DemoTripFixture.defaultDemoTrip;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LatestDriveRoutePreview.fromTrip(
                trip: trip,
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byType(LatestDriveRoutePreview));
      expect(tapped, isTrue);
    });

    // TEST G: newest trip is used as Latest Drive
    testWidgets('TEST G: newest trip is used as Latest Drive', (tester) async {
      final tripOld = Trip(
        id: 'trip-old',
        name: 'Morning Commute',
        startTime: DateTime(2026, 10, 8, 8, 0),
        status: TripStatus.completed,
        route: [
          GpsPoint(
            latitude: 31.51,
            longitude: 74.35,
            altitude: 0,
            speed: 20,
            heading: 0,
            accuracy: 4,
            timestamp: DateTime(2026, 10, 8, 8),
          ),
          GpsPoint(
            latitude: 31.52,
            longitude: 74.36,
            altitude: 0,
            speed: 20,
            heading: 0,
            accuracy: 4,
            timestamp: DateTime(2026, 10, 8, 8, 5),
          ),
        ],
        events: const [],
      );
      final tripNew = Trip(
        id: 'trip-new',
        name: 'Night Drive',
        startTime: DateTime(2026, 10, 10, 21, 30),
        status: TripStatus.completed,
        route: const [],
        events: const [],
      );

      // List ordered by newest first as returned by repository
      final tripsList = [tripNew, tripOld];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driverScoreProvider.overrideWith(
              (_) => _FakeScore(
                const DriverScoreState(
                  overallScore: 85,
                  totalTrips: 2,
                  totalDistanceKm: 20,
                  streak: 1,
                  isLoading: false,
                ),
              ),
            ),
            dashboardTripsProvider.overrideWith((_) async => tripsList),
            revenueCatServiceProvider.overrideWith((_) => _FakeStore()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DashboardOverview(
                  startKey: GlobalKey(),
                  onStartTrip: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LatestDriveRoutePreview), findsOneWidget);
      final preview = tester.widget<LatestDriveRoutePreview>(
        find.byType(LatestDriveRoutePreview),
      );
      expect(preview.tripId, 'trip-new');
    });

    // TEST H: Dashboard updates after saved trip
    testWidgets('TEST H: Dashboard updates after saved trip', (tester) async {
      final initialTrip = Trip(
        id: 'trip-1',
        name: 'First Trip',
        startTime: DateTime(2026, 10, 9, 10, 0),
        status: TripStatus.completed,
        route: const [],
        events: const [],
      );
      final newlySavedTrip = Trip(
        id: 'trip-2',
        name: 'Just Completed Trip',
        startTime: DateTime(2026, 10, 10, 15, 0),
        status: TripStatus.completed,
        route: const [],
        events: const [],
      );

      final tripsState = StateProvider<List<Trip>>((ref) => [initialTrip]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driverScoreProvider.overrideWith(
              (_) => _FakeScore(
                const DriverScoreState(
                  overallScore: 88,
                  totalTrips: 1,
                  totalDistanceKm: 10,
                  streak: 1,
                  isLoading: false,
                ),
              ),
            ),
            dashboardTripsProvider.overrideWith(
              (ref) async => ref.watch(tripsState),
            ),
            revenueCatServiceProvider.overrideWith((_) => _FakeStore()),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              return MaterialApp(
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: DashboardOverview(
                      startKey: GlobalKey(),
                      onStartTrip: () {},
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(LatestDriveRoutePreview), findsOneWidget);
      var preview = tester.widget<LatestDriveRoutePreview>(
        find.byType(LatestDriveRoutePreview),
      );
      expect(preview.tripId, 'trip-1');

      // Now simulate a newly completed drive updating the provider
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DashboardOverview)),
      );
      container.read(tripsState.notifier).state = [newlySavedTrip, initialTrip];

      await tester.pump();
      await tester.pump();

      preview = tester.widget<LatestDriveRoutePreview>(
        find.byType(LatestDriveRoutePreview),
      );
      expect(preview.tripId, 'trip-2');
    });

    // TEST I: route fit bounds contains every valid route point
    test('TEST I: route fit bounds contains every valid route point', () {
      final demoTrip = DemoTripFixture.defaultDemoTrip;
      final route = DemoTripFixture.extractRoute(demoTrip);

      final bounds = MapBounds.fromPoints(route);
      expect(bounds, isNotNull);

      for (final pt in route) {
        expect(
          pt.latitude,
          greaterThanOrEqualTo(bounds!.southWest.latitude - 1e-7),
          reason:
              'Latitude ${pt.latitude} should be >= minLat ${bounds.southWest.latitude}',
        );
        expect(
          pt.latitude,
          lessThanOrEqualTo(bounds.northEast.latitude + 1e-7),
          reason:
              'Latitude ${pt.latitude} should be <= maxLat ${bounds.northEast.latitude}',
        );
        expect(
          pt.longitude,
          greaterThanOrEqualTo(bounds.southWest.longitude - 1e-7),
          reason:
              'Longitude ${pt.longitude} should be >= minLng ${bounds.southWest.longitude}',
        );
        expect(
          pt.longitude,
          lessThanOrEqualTo(bounds.northEast.longitude + 1e-7),
          reason:
              'Longitude ${pt.longitude} should be <= maxLng ${bounds.northEast.longitude}',
        );
      }
    });

    // TEST J: start/end coordinates match route endpoints
    test('TEST J: start/end coordinates match route endpoints', () {
      final demoTrip = DemoTripFixture.defaultDemoTrip;
      final route = DemoTripFixture.extractRoute(demoTrip);

      final preview = LatestDriveRoutePreview.fromTrip(trip: demoTrip);

      expect(preview.startCoordinate, isNotNull);
      expect(preview.endCoordinate, isNotNull);
      expect(preview.startCoordinate, equals(route.first));
      expect(preview.endCoordinate, equals(route.last));
    });

    test('TEST K: malformed persisted coordinates are removed safely', () {
      final trip = Trip(
        id: 'malformed-route',
        name: 'Malformed route',
        startTime: DateTime(2026, 10, 14, 12),
        status: TripStatus.completed,
        route: [
          GpsPoint(
            latitude: 31.5204,
            longitude: 74.3587,
            altitude: 0,
            speed: 0,
            heading: 0,
            accuracy: 5,
            timestamp: DateTime(2026, 10, 14, 12),
          ),
          GpsPoint(
            latitude: double.nan,
            longitude: 74.36,
            altitude: 0,
            speed: 0,
            heading: 0,
            accuracy: 5,
            timestamp: DateTime(2026, 10, 14, 12, 1),
          ),
          GpsPoint(
            latitude: 91,
            longitude: 181,
            altitude: 0,
            speed: 0,
            heading: 0,
            accuracy: 5,
            timestamp: DateTime(2026, 10, 14, 12, 2),
          ),
        ],
        events: const [],
      );

      final preview = LatestDriveRoutePreview.fromTrip(trip: trip);

      expect(preview.route, const [MapCoordinate(31.5204, 74.3587)]);
      expect(preview.startCoordinate, preview.endCoordinate);
    });

    testWidgets('TEST L: one valid coordinate renders a point, not a route', (
      tester,
    ) async {
      const point = MapCoordinate(31.5204, 74.3587);
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: LatestDriveRoutePreview(
                route: [point],
                mapProvider: MapProviderType.legacy,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final map = tester.widget<TripMapView>(find.byType(TripMapView));
      expect(map.route, const [point]);
      expect(map.showStartEndMarkers, isFalse);
      expect(map.customMarkers, hasLength(1));
      expect(find.text('Route unavailable'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'TEST M: keeps Dash preview map clean without bottom address footer',
      (tester) async {
        final trip = DemoTripFixture.defaultDemoTrip.copyWith(
          startAddress: 'Market St, San Francisco',
          endAddress: 'Embarcadero, San Francisco',
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(
                body: LatestDriveRoutePreview.fromTrip(
                  trip: trip,
                  mapProvider: MapProviderType.legacy,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(
          find.text('Market St, San Francisco → Embarcadero, San Francisco'),
          findsNothing,
        );
        expect(find.text('Location unavailable'), findsNothing);
        final mapView = tester.widget<TripMapView>(find.byType(TripMapView));
        expect(mapView.theme.hideLabels, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

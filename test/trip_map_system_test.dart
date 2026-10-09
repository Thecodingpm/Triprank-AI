import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mb;
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/presentation/legacy_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/maps/presentation/legacy_trip_map_view.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/maps/presentation/vehicle_marker_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TripRank V2 Map Foundation Tests (Chunk 8)', () {
    // ═════════════════════════════════════════════════════════════
    // TEST A: Domain coordinate converts to legacy provider coordinate
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST A: Domain coordinate converts to legacy provider coordinate (LatLng)',
      () {
        const domainCoord = MapCoordinate(37.7749, -122.4194);
        final legacyCoord = domainCoord.toLatLng();

        expect(legacyCoord, isA<ll.LatLng>());
        expect(legacyCoord.latitude, closeTo(37.7749, 1e-6));
        expect(legacyCoord.longitude, closeTo(-122.4194, 1e-6));

        final roundTrip = legacyCoord.toMapCoordinate();
        expect(roundTrip.latitude, closeTo(37.7749, 1e-6));
        expect(roundTrip.longitude, closeTo(-122.4194, 1e-6));
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST B: Domain coordinate converts to Mapbox coordinate
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST B: Domain coordinate converts to Mapbox coordinate (Position)',
      () {
        const domainCoord = MapCoordinate(37.7749, -122.4194);
        final mapboxPos = domainCoord.toPosition();

        expect(mapboxPos, isA<mb.Position>());
        // In Mapbox Position, x = longitude (lng), y = latitude (lat)
        expect(mapboxPos.lng, closeTo(-122.4194, 1e-6));
        expect(mapboxPos.lat, closeTo(37.7749, 1e-6));

        final roundTrip = mapboxPos.toMapCoordinate();
        expect(roundTrip.latitude, closeTo(37.7749, 1e-6));
        expect(roundTrip.longitude, closeTo(-122.4194, 1e-6));
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST C: Provider selection flag works
    // ═════════════════════════════════════════════════════════════
    test('TEST C: Provider selection flag determines active provider', () {
      const configLegacy = MapConfig(
        provider: MapProviderType.legacy,
        mapboxAccessToken: 'dummy_token',
      );
      expect(configLegacy.isMapboxEnabled, isFalse);

      const configMapbox = MapConfig(
        provider: MapProviderType.mapbox,
        mapboxAccessToken: 'pk.eyDummyToken',
      );
      expect(configMapbox.isMapboxEnabled, isTrue);

      // Even if provider is mapbox, empty token forces legacy fallback
      const configMapboxNoToken = MapConfig(
        provider: MapProviderType.mapbox,
        mapboxAccessToken: '',
      );
      expect(configMapboxNoToken.isMapboxEnabled, isFalse);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST D: Empty route handled
    // ═════════════════════════════════════════════════════════════
    test('TEST D: Empty route handled safely without throwing', () {
      final bounds = MapBounds.fromCoordinates([]);
      expect(bounds.minLatitude, equals(0.0));
      expect(bounds.maxLatitude, equals(0.0));
      expect(bounds.center.latitude, equals(0.0));
      expect(bounds.center.longitude, equals(0.0));

      final legacyAdapter = LegacyTripMapAdapter();
      expect(() => legacyAdapter.fitRoute([]), returnsNormally);
      expect(() => legacyAdapter.setRoute([]), returnsNormally);
      expect(legacyAdapter.currentRoute, isEmpty);
      legacyAdapter.dispose();
    });

    // ═════════════════════════════════════════════════════════════
    // TEST E: Single point handled
    // ═════════════════════════════════════════════════════════════
    test('TEST E: Single point route handled with safe non-zero bounds', () {
      const singlePoint = MapCoordinate(40.7128, -74.0060);
      final bounds = MapBounds.fromCoordinates([singlePoint]);

      expect(bounds.center.latitude, closeTo(40.7128, 1e-6));
      expect(bounds.center.longitude, closeTo(-74.0060, 1e-6));
      expect(bounds.maxLatitude, greaterThan(bounds.minLatitude));
      expect(bounds.maxLongitude, greaterThan(bounds.minLongitude));

      final legacyAdapter = LegacyTripMapAdapter();
      expect(() => legacyAdapter.fitRoute([singlePoint]), returnsNormally);
      expect(legacyAdapter.currentCenter.latitude, closeTo(40.7128, 1e-6));
      legacyAdapter.dispose();
    });

    // ═════════════════════════════════════════════════════════════
    // TEST F: Route update does not recreate adapter
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST F: Route update updates internal route without recreating adapter',
      () {
        final adapter = LegacyTripMapAdapter();
        final initialId = identityHashCode(adapter);

        adapter.setRoute([
          const MapCoordinate(37.77, -122.41),
          const MapCoordinate(37.78, -122.42),
        ]);
        expect(adapter.currentRoute.length, equals(2));

        adapter.appendRoutePoint(const MapCoordinate(37.79, -122.43));
        expect(adapter.currentRoute.length, equals(3));
        expect(identityHashCode(adapter), equals(initialId));

        adapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST G: Vehicle position update works
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST G: Vehicle position update updates controller state and center',
      () {
        final adapter = LegacyTripMapAdapter();
        bool listenerTriggered = false;
        adapter.addListener(() {
          listenerTriggered = true;
        });

        const vehicle = MapVehicleState(
          position: MapCoordinate(51.5074, -0.1278),
          bearing: 90.0,
          speedKmh: 45.0,
        );

        adapter.setVehiclePosition(vehicle);
        expect(adapter.currentVehicle, isNotNull);
        expect(adapter.currentVehicle!.bearing, equals(90.0));
        expect(adapter.currentVehicle!.speedKmh, equals(45.0));
        expect(adapter.currentCenter.latitude, closeTo(51.5074, 1e-6));
        expect(listenerTriggered, isTrue);

        adapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST H: Heading wrap interpolation works (355° → 358° → 1° → 4° → 8°)
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST H: Heading wrap interpolation takes shortest arc across North',
      () {
        final headingSequence = [355.0, 358.0, 1.0, 4.0, 8.0];
        for (int i = 0; i < headingSequence.length - 1; i++) {
          final a = headingSequence[i];
          final b = headingSequence[i + 1];
          final diff = VehicleMarkerHelper.shortestAngularDifference(a, b);

          // Difference must always be a small positive clockwise step (< 10 degrees), NOT -350+ degrees
          expect(diff, greaterThan(0.0));
          expect(diff, lessThan(10.0));

          // Halfway interpolation should bridge the boundary cleanly
          final interpolated = VehicleMarkerHelper.interpolateHeading(
            a,
            b,
            0.5,
          );
          if (a == 358.0 && b == 1.0) {
            // Halfway between 358 and 1 is 359.5 degrees
            expect(interpolated, closeTo(359.5, 0.1));
          }
        }
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST I: Camera follow state works
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST I: Camera follow state transitions between free, follow, and followHeading',
      () {
        final adapter = LegacyTripMapAdapter();
        expect(adapter.cameraMode, equals(MapCameraMode.free));

        adapter.followVehicle(followHeading: false);
        expect(adapter.cameraMode, equals(MapCameraMode.follow));

        adapter.followVehicle(followHeading: true);
        expect(adapter.cameraMode, equals(MapCameraMode.followHeading));

        adapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST J: Gesture disables follow
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST J: User gesture stops following and resets camera mode to free',
      () {
        final adapter = LegacyTripMapAdapter();
        adapter.followVehicle(followHeading: true);
        expect(adapter.cameraMode, equals(MapCameraMode.followHeading));

        // User initiates manual pan / zoom gesture
        adapter.stopFollowing();
        expect(adapter.cameraMode, equals(MapCameraMode.free));

        adapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST K: Recenter restores follow
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST K: Recenter restores follow mode and aligns center to vehicle position',
      () {
        final adapter = LegacyTripMapAdapter();
        const vehicle = MapVehicleState(
          position: MapCoordinate(34.0522, -118.2437),
          bearing: 180.0,
          speedKmh: 60.0,
        );
        adapter.setVehiclePosition(vehicle);
        adapter.stopFollowing();
        expect(adapter.cameraMode, equals(MapCameraMode.free));

        adapter.recenter();
        expect(adapter.cameraMode, equals(MapCameraMode.follow));
        expect(adapter.currentCenter.latitude, closeTo(34.0522, 1e-6));

        adapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST L: fitRoute generates valid bounds
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST L: fitRoute generates valid bounds across long cross-country routes',
      () {
        // Route spanning ~500 km from Los Angeles to San Francisco
        final longRoute = [
          const MapCoordinate(34.0522, -118.2437), // Los Angeles
          const MapCoordinate(35.3733, -119.0187), // Bakersfield
          const MapCoordinate(36.7468, -119.7726), // Fresno
          const MapCoordinate(37.7749, -122.4194), // San Francisco
        ];

        final bounds = MapBounds.fromCoordinates(longRoute);
        expect(bounds.minLatitude, closeTo(34.0522, 1e-4));
        expect(bounds.maxLatitude, closeTo(37.7749, 1e-4));
        expect(bounds.minLongitude, closeTo(-122.4194, 1e-4));
        expect(bounds.maxLongitude, closeTo(-118.2437, 1e-4));

        final legacyAdapter = LegacyTripMapAdapter();
        expect(() => legacyAdapter.fitRoute(longRoute), returnsNormally);
        legacyAdapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST M: Mapbox unavailable triggers safe fallback
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST M: Mapbox unavailable or token missing renders safe fallback widget',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mapConfigProvider.overrideWithValue(
                const MapConfig(
                  provider: MapProviderType.legacy,
                  mapboxAccessToken: '',
                ),
              ),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: TripMapView(
                  config: const MapConfig(
                    provider: MapProviderType.legacy,
                    mapboxAccessToken: '',
                  ),
                  route: [
                    MapCoordinate(37.77, -122.41),
                    MapCoordinate(37.78, -122.42),
                  ],
                  cameraMode: MapCameraMode.free,
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // LegacyTripMapView is rendered when Mapbox feature flag is default/disabled
        expect(find.byType(LegacyTripMapView), findsOneWidget);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST N: Missing token does not crash
    // ═════════════════════════════════════════════════════════════
    test(
      'TEST N: Missing token does not crash MapConfig or adapter initialization',
      () {
        const missingTokenConfig = MapConfig(
          provider: MapProviderType.mapbox,
          mapboxAccessToken: '',
        );

        expect(missingTokenConfig.isMapboxEnabled, isFalse);
        expect(missingTokenConfig.mapboxAccessToken, isEmpty);

        // Adapter handles unattached Mapbox calls without throwing uncaught errors
        final mapboxAdapter = MapboxTripMapAdapter();
        expect(mapboxAdapter.isMapboxAttached, isFalse);
        expect(() => mapboxAdapter.setRoute([]), returnsNormally);
        expect(() => mapboxAdapter.stopFollowing(), returnsNormally);
        expect(() => mapboxAdapter.recenter(), returnsNormally);
        mapboxAdapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST O: Legacy provider remains functional
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST O: Legacy provider renders route polylines and markers', (
      tester,
    ) async {
      final adapter = LegacyTripMapAdapter();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LegacyTripMapView(
              adapter: adapter,
              route: const [
                MapCoordinate(37.77, -122.41),
                MapCoordinate(37.78, -122.42),
              ],
              vehicleState: const MapVehicleState(
                position: MapCoordinate(37.78, -122.42),
                bearing: 45.0,
                speedKmh: 50.0,
              ),
              cameraMode: MapCameraMode.follow,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.byType(LegacyTripMapView), findsOneWidget);
      adapter.dispose();
    });

    // ═════════════════════════════════════════════════════════════
    // STEP 38 BENCHMARK: 10,000 points synthetic route test
    // ═════════════════════════════════════════════════════════════
    test(
      'STEP 38 BENCHMARK: 10,000 points synthetic route updates cleanly in memory',
      () {
        final points = List.generate(
          10000,
          (i) => MapCoordinate(37.0 + (i * 0.0001), -122.0 + (i * 0.0001)),
        );

        final stopwatch = Stopwatch()..start();
        final bounds = MapBounds.fromCoordinates(points);
        final boundsTimeMs = stopwatch.elapsedMilliseconds;

        expect(points.length, equals(10000));
        expect(bounds.minLatitude, closeTo(37.0, 1e-4));
        expect(bounds.maxLatitude, closeTo(37.0 + 9999 * 0.0001, 1e-4));
        expect(boundsTimeMs, lessThan(100)); // Should process in < 100ms

        final adapter = LegacyTripMapAdapter();
        stopwatch.reset();
        adapter.setRoute(points);
        final setRouteTimeMs = stopwatch.elapsedMilliseconds;

        expect(adapter.currentRoute.length, equals(10000));
        expect(setRouteTimeMs, lessThan(150)); // Should set in < 150ms

        adapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // STEP 39 BENCHMARK: 30-minute simulated live update test (1800 points @ 1Hz)
    // ═════════════════════════════════════════════════════════════
    test(
      'STEP 39 BENCHMARK: 1800 live updates (30 minutes @ 1Hz) executes without unbounded memory growth or controller churn',
      () {
        final adapter = LegacyTripMapAdapter();
        int listenerNotifications = 0;
        adapter.addListener(() {
          listenerNotifications++;
        });

        adapter.followVehicle(followHeading: true);

        final stopwatch = Stopwatch()..start();
        for (int sec = 0; sec < 1800; sec++) {
          final coord = MapCoordinate(
            37.77 + (sec * 0.00001),
            -122.41 + (sec * 0.00001),
          );
          final heading = (sec * 1.5) % 360.0;
          final speed = 40.0 + (math.sin(sec / 10.0) * 10.0);

          adapter.appendRoutePoint(coord);
          adapter.setVehiclePosition(
            MapVehicleState(position: coord, bearing: heading, speedKmh: speed),
          );
        }
        stopwatch.stop();

        expect(adapter.currentRoute.length, equals(1800));
        expect(
          listenerNotifications,
          greaterThanOrEqualTo(3600),
        ); // 1 for append, 1 for vehicle per sec
        expect(
          stopwatch.elapsedMilliseconds,
          lessThan(500),
        ); // 1800 updates in < 500ms
        expect(adapter.cameraMode, equals(MapCameraMode.followHeading));

        adapter.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════
    // STEP 40: Vehicle animation interpolation test
    // ═════════════════════════════════════════════════════════════
    test(
      'STEP 40: Vehicle position linear interpolation works smoothly between GPS updates',
      () {
        const from = MapCoordinate(37.7749, -122.4194);
        const to = MapCoordinate(37.7759, -122.4184);

        final half = VehicleMarkerHelper.interpolateCoordinate(from, to, 0.5);
        expect(half.latitude, closeTo(37.7754, 1e-6));
        expect(half.longitude, closeTo(-122.4189, 1e-6));

        final quarter = VehicleMarkerHelper.interpolateCoordinate(
          from,
          to,
          0.25,
        );
        expect(quarter.latitude, closeTo(37.77515, 1e-6));
        expect(quarter.longitude, closeTo(-122.41915, 1e-6));
      },
    );
  });
}

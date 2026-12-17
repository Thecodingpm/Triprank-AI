import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/analytics/driving_analytics_engine.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/gps/gps_service.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/scoring/driver_style_classifier.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/maps/data/route_map_matching_service.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/domain/glb_model_bounds.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_detection_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/zero_to_sixty_tracker.dart';
import 'package:trip_pulse_ai/features/trip_recording/data/active_trip_checkpoint_service.dart';
import 'package:trip_pulse_ai/ui/car_marker/car_marker_picker_screen.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/map_identity_sheet.dart';

void main() {
  group('Precision Tracking Upgrades', () {
    test(
      'GpsService.seedPreTripPoints preserves initial mileage and route points',
      () {
        final gpsService = GpsService(enableQualityPipelineV2: true);
        final base = DateTime.now().subtract(const Duration(seconds: 15));

        final preTripPoints = List<GpsPoint>.generate(10, (i) {
          return GpsPoint(
            latitude: 37.7749 + i * 0.00009,
            longitude: -122.4194,
            altitude: 20.0,
            speed: 10.0, // 36 km/h
            heading: 0.0,
            accuracy: 5.0,
            timestamp: base.add(Duration(seconds: i)),
          );
        });

        final seeded = gpsService.seedPreTripPoints(preTripPoints);

        expect(seeded, isNotEmpty);
        expect(gpsService.hasExitedStationaryLock, isTrue);
        expect(gpsService.pipelineTotalDistanceMeters, greaterThan(40.0));
        expect(gpsService.lastPoint, isNotNull);
      },
    );

    test('AutoTripDetectionConfig exposes city-tier and buffer settings', () {
      const cfg = AutoTripDetectionConfig.defaults;
      expect(cfg.cityMinimumSpeedKmh, 10.0);
      expect(cfg.cityMinimumDisplacementMeters, 40.0);
      expect(cfg.cityMinimumMovingSamples, 3);
      expect(cfg.preTripBufferMaxAge, const Duration(seconds: 120));
    });

    test('ZeroToSixtyTracker records 0-60 MPH launch from standstill', () {
      final tracker = ZeroToSixtyTracker();
      final t0 = DateTime(2026, 11, 29, 12, 0, 0);

      // Standstill -> arms
      expect(tracker.evaluate(speedKmh: 0.5, timestamp: t0), isNull);
      // Accelerating
      expect(
        tracker.evaluate(
          speedKmh: 45.0,
          timestamp: t0.add(const Duration(seconds: 2)),
        ),
        isNull,
      );
      // Crosses 60 mph (96.56 km/h) at 5.5s
      final rec = tracker.evaluate(
        speedKmh: 98.0,
        timestamp: t0.add(const Duration(milliseconds: 5500)),
      );
      expect(rec, isNotNull);
      expect(rec!.seconds, closeTo(5.5, 0.01));
      expect(tracker.bestSeconds, closeTo(5.5, 0.01));
    });

    test(
      'DriverStyleClassifier classifies speed buckets and driver personas',
      () {
        expect(
          DriverStyleClassifier.speedBucketForKmh(20.0),
          DriverSpeedBracket.slow,
        );
        expect(
          DriverStyleClassifier.speedBucketForKmh(60.0),
          DriverSpeedBracket.moderate,
        );
        expect(
          DriverStyleClassifier.speedBucketForKmh(95.0),
          DriverSpeedBracket.fast,
        );
        expect(
          DriverStyleClassifier.speedBucketForKmh(130.0),
          DriverSpeedBracket.veryFast,
        );

        expect(
          DriverStyleClassifier.classifyTrip(
            startTime: DateTime(2026, 11, 29, 23, 30),
            distanceKm: 15.0,
            maxSpeedKmh: 80.0,
            averageSpeedKmh: 45.0,
          ),
          DriverStyle.nightOwl,
        );
        expect(
          DriverStyleClassifier.classifyTrip(
            startTime: DateTime(2026, 11, 29, 14, 0),
            distanceKm: 20.0,
            maxSpeedKmh: 145.0,
            averageSpeedKmh: 75.0,
          ),
          DriverStyle.speedDemon,
        );
      },
    );

    test(
      'ActiveTripCheckpoint round-trips JSON cleanly for crash recovery',
      () {
        final t0 = DateTime(2026, 11, 29, 12, 0, 0);
        final cp = ActiveTripCheckpoint(
          tripId: 'trip-123',
          startTime: t0,
          startSource: 'autoDetected',
          totalDistanceMeters: 1234.5,
          bestZeroToSixtySeconds: 6.2,
          routePoints: [
            GpsPoint(
              latitude: 37.7749,
              longitude: -122.4194,
              altitude: 10.0,
              speed: 12.0,
              heading: 90.0,
              accuracy: 5.0,
              timestamp: t0,
            ),
          ],
        );

        final decoded = ActiveTripCheckpoint.fromJson(cp.toJson());
        expect(decoded.tripId, 'trip-123');
        expect(decoded.startSource, 'autoDetected');
        expect(decoded.totalDistanceMeters, 1234.5);
        expect(decoded.bestZeroToSixtySeconds, 6.2);
        expect(decoded.routePoints.length, 1);
        expect(decoded.routePoints.first.latitude, 37.7749);
      },
    );

    test(
      'DrivingAnalyticsEngine ignores single-sample GPS speed glitch on cruise control',
      () {
        final engine = DrivingAnalyticsEngine()..startTrip();
        final t0 = DateTime(2026, 1, 1, 12, 0, 0);

        // Calm highway cruise at 30 m/s (~108 km/h)
        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7749,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 30.0,
            heading: 0.0,
            accuracy: 5.0,
            timestamp: t0,
          ),
        );
        // Single-sample GPS Doppler dip (-5 m/s in 1s -> -5 m/s^2)
        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7752,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 25.0,
            heading: 0.0,
            accuracy: 5.0,
            timestamp: t0.add(const Duration(seconds: 1)),
          ),
        );
        // Immediately recovers to 30 m/s
        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7755,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 30.0,
            heading: 0.0,
            accuracy: 5.0,
            timestamp: t0.add(const Duration(seconds: 2)),
          ),
        );

        expect(engine.events, isEmpty);
      },
    );

    test(
      'DrivingAnalyticsEngine detects sustained GPS harsh braking with good accuracy',
      () {
        final engine = DrivingAnalyticsEngine()..startTrip();
        final t0 = DateTime(2026, 1, 1, 12, 0, 0);

        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7749,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 25.0,
            heading: 0.0,
            accuracy: 5.0,
            timestamp: t0,
          ),
        );
        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7751,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 21.0, // -4.0 m/s^2
            heading: 0.0,
            accuracy: 5.0,
            timestamp: t0.add(const Duration(seconds: 1)),
          ),
        );
        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7752,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 17.0, // -4.0 m/s^2 sustained
            heading: 0.0,
            accuracy: 5.0,
            timestamp: t0.add(const Duration(seconds: 2)),
          ),
        );

        expect(
          engine.events.any((e) => e.type == DrivingEventType.harshBraking),
          isTrue,
        );
      },
    );

    test('RouteMapMatchingService downsamples and maps colors cleanly', () {
      final raw = List<MapCoordinate>.generate(
        500,
        (i) => MapCoordinate(37.0 + i * 0.0001, -122.0),
      );
      final sampled = RouteMapMatchingService.downsampleForMatching(
        raw,
        maxPoints: 100,
      );
      expect(sampled.length, 100);
      expect(sampled.first, raw.first);
      expect(sampled.last, raw.last);

      final colors = RouteMapMatchingService.mapColorsToSnappedRoute(
        rawColors: const [Colors.green, Colors.amber, Colors.red],
        snappedLength: 5,
      );
      expect(colors, isNotNull);
      expect(colors!.length, 5);
      expect(colors.first, Colors.green);
      expect(colors.last, Colors.red);
    });

    test(
      'CarMarkerCatalog loads all 20 3D car models and valid RGBA PNG previews',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final options = await CarMarkerCatalog.loadAvailable();
        // 1 default option + 20 3D car models
        expect(options.length, 21);
        expect(options.first.isDefault, isTrue);

        final models = options.where((o) => !o.isDefault).toList();
        expect(models.length, 20);

        for (final option in models) {
          expect(
            option.has3dModel,
            isTrue,
            reason: '${option.id} missing 3D GLB',
          );
          final glbBytes = await rootBundle.load(option.modelAssetPath!);
          // Verify glTF binary magic header "glTF" (0x67, 0x6C, 0x54, 0x46)
          expect(
            glbBytes.buffer.asUint8List().sublist(0, 4),
            equals([0x67, 0x6C, 0x54, 0x46]),
            reason: '${option.modelAssetPath} is not a valid GLB',
          );

          final pngBytes = (await rootBundle.load(
            option.assetPath!,
          )).buffer.asUint8List();
          final codec = await ui.instantiateImageCodec(pngBytes);
          final frame = await codec.getNextFrame();
          expect(
            frame.image.width,
            greaterThan(0),
            reason: '${option.assetPath} failed decode',
          );
          frame.image.dispose();
          codec.dispose();
        }
      },
    );

    test(
      'GlbModelBounds normalizes car scales across mesh sizes and node scales',
      () {
        Uint8List buildSyntheticGlb({
          required List<double> min,
          required List<double> max,
          List<double>? nodeScale,
        }) {
          final jsonBytes = utf8.encode(
            jsonEncode({
              'scene': 0,
              'scenes': [
                {
                  'nodes': [0],
                },
              ],
              'nodes': [
                {'mesh': 0, 'scale': ?nodeScale},
              ],
              'meshes': [
                {
                  'primitives': [
                    {
                      'attributes': {'POSITION': 0},
                    },
                  ],
                },
              ],
              'accessors': [
                {'min': min, 'max': max},
              ],
            }),
          );
          final paddedLen = (jsonBytes.length + 3) & ~3;
          final out = ByteData(20 + paddedLen);
          out.setUint32(0, 0x46546C67, Endian.little); // "glTF"
          out.setUint32(4, 2, Endian.little);
          out.setUint32(8, 20 + paddedLen, Endian.little);
          out.setUint32(12, paddedLen, Endian.little);
          out.setUint32(16, 0x4E4F534A, Endian.little); // "JSON"
          final bytes = out.buffer.asUint8List();
          bytes.setRange(20, 20 + jsonBytes.length, jsonBytes);
          for (var i = 20 + jsonBytes.length; i < 20 + paddedLen; i++) {
            bytes[i] = 0x20;
          }
          return bytes;
        }

        // Standard 4.5m car
        final standardCar = buildSyntheticGlb(
          min: [-2.25, 0.0, -1.0],
          max: [2.25, 1.4, 1.0],
        );
        expect(
          GlbModelBounds.viewportScaleFromBytes(standardCar),
          closeTo(GlbModelBounds.baseViewportScale, 0.01),
        );

        // Centimeter-exported 4.5m car (scale 0.01 applied on node)
        final scaledCmCar = buildSyntheticGlb(
          min: [-225.0, 0.0, -100.0],
          max: [225.0, 140.0, 100.0],
          nodeScale: [0.01, 0.01, 0.01],
        );
        expect(
          GlbModelBounds.viewportScaleFromBytes(scaledCmCar),
          closeTo(GlbModelBounds.baseViewportScale, 0.01),
        );

        // 9.0m truck scales down to half of standard car scale
        final largeTruck = buildSyntheticGlb(
          min: [-4.5, 0.0, -1.5],
          max: [4.5, 2.8, 1.5],
        );
        expect(
          GlbModelBounds.viewportScaleFromBytes(largeTruck),
          closeTo(GlbModelBounds.baseViewportScale * 0.5, 0.01),
        );
      },
    );

    test(
      'CarMarkerCatalog resolves friend car IDs and formats display names',
      () async {
        SharedPreferences.setMockInitialValues({});
        expect(CarMarkerCatalog.displayNameForId(null), '');
        expect(CarMarkerCatalog.displayNameForId('default'), '');
        expect(
          CarMarkerCatalog.displayNameForId(
            'assets/images/car_markers/bronze_gt.png',
          ),
          'Bronze Gt',
        );
        final resolved = await CarMarkerCatalog.optionForId('bronze_gt');
        expect(resolved.isDefault, isFalse);
        expect(resolved.modelAssetPath, endsWith('bronze_gt.glb'));
      },
    );

    test('FriendProfile reads carMarkerId while keeping toMap invite-safe', () {
      final profile = FriendProfile.fromMap({
        'uid': 'u1',
        'displayName': 'Alex',
        'avatarId': 'img2',
        'carMarkerId': 'assets/images/car_markers/bronze_gt.png',
      });
      expect(profile.carMarkerId, 'assets/images/car_markers/bronze_gt.png');
      expect(
        profile.toMap().keys,
        unorderedEquals(['uid', 'displayName', 'avatarId']),
      );
    });

    test(
      'MapboxTripMapAdapter builds multi-friend 3D GeoJSON with normalized scales',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final jsonStr = await MapboxTripMapAdapter.buildExtra3dVehiclesGeoJson([
          const Extra3dVehicleMarker(
            id: 'friend-1',
            coordinate: MapCoordinate(31.52, 74.35),
            bearing: 135.0,
            modelAssetPath: 'assets/images/car_markers/models/bronze_gt.glb',
          ),
        ]);
        final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
        expect(decoded['type'], 'FeatureCollection');
        final features = decoded['features'] as List<dynamic>;
        expect(features, hasLength(1));
        final props =
            (features.first as Map<String, dynamic>)['properties']
                as Map<String, dynamic>;
        expect(
          props['modelId'],
          MapboxTripMapAdapter.extraVehicleModelId(
            'assets/images/car_markers/models/bronze_gt.glb',
          ),
        );
        // 135 + the pack's 90-degree forward-axis calibration offset (see
        // _vehicleModelYawOffsetDegrees in mapbox_trip_map_adapter.dart).
        expect(props['rotation'], [0.0, 0.0, 225.0]);
        final scale = (props['scale'] as List<dynamic>).first as num;
        expect(
          scale,
          inInclusiveRange(GlbModelBounds.minScale, GlbModelBounds.maxScale),
        );
        expect(props['translation'], isA<List<dynamic>>());
      },
    );

    testWidgets(
      'showMapIdentitySheet switches cleanly between Avatar and Map Car tabs',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => showMapIdentitySheet(context),
                    child: const Text('Open Identity'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Identity'));
        await tester.pumpAndSettle();

        expect(find.text('Map identity'), findsOneWidget);
        expect(find.text('Avatar'), findsOneWidget);
        expect(find.text('Map Car'), findsOneWidget);
        expect(find.text('CHOOSE AVATAR'), findsOneWidget);

        await tester.tap(find.text('Map Car'));
        await tester.pumpAndSettle();

        expect(find.text('Classic pointer'), findsWidgets);
      },
    );

    testWidgets(
      'CarMarkerPickerScreen renders clean showroom without helper/glow clutter',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              carMarkerOptionsProvider.overrideWith(
                (_) async => const [
                  CarMarkerOption.defaultOption,
                  CarMarkerOption(
                    id: 'assets/images/car_markers/sport_cruiser.png',
                    assetPath: 'assets/images/car_markers/sport_cruiser.png',
                    modelAssetPath:
                        'assets/images/car_markers/models/sport_cruiser.glb',
                    displayName: 'Sport Cruiser',
                  ),
                ],
              ),
              selectedCarMarkerProvider.overrideWith(
                (_) async => const CarMarkerOption(
                  id: 'assets/images/car_markers/sport_cruiser.png',
                  assetPath: 'assets/images/car_markers/sport_cruiser.png',
                  modelAssetPath:
                      'assets/images/car_markers/models/sport_cruiser.glb',
                  displayName: 'Sport Cruiser',
                ),
              ),
            ],
            child: const MaterialApp(home: CarMarkerPickerScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Map Car'), findsOneWidget);
        expect(find.text('Sport Cruiser'), findsWidgets);
        expect(find.text('3D MODEL'), findsNothing);
        expect(find.text('3D'), findsNothing);
        expect(find.textContaining('Add your own'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}

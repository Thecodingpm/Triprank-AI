import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_pipeline.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  RawGpsSample makeSample({
    required double lat,
    required double lon,
    double? speedMps,
    double accuracy = 5.0,
    double? headingDegrees = 0.0,
    required int offsetSeconds,
  }) {
    return RawGpsSample(
      latitude: lat,
      longitude: lon,
      altitudeMeters: 50.0,
      timestamp: DateTime.utc(
        2026,
        10,
        2,
        12,
        0,
        0,
      ).add(Duration(seconds: offsetSeconds)),
      horizontalAccuracyMeters: accuracy,
      speedMps: speedMps,
      headingDegrees: headingDegrees,
    );
  }

  group('TripRank V2 — Active Drive Part B: Stationary Speed Jitter & Lock Suite', () {
    late GpsQualityPipeline pipeline;

    setUp(() {
      pipeline = GpsQualityPipeline(config: GpsQualityConfig.defaults);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST A: Stationary clean GPS => 0 km/h
    // ─────────────────────────────────────────────────────────────────────────
    test('TEST A: stationary clean GPS => 0 km/h display speed', () {
      CleanGpsSample? lastSample;
      for (int i = 0; i < 5; i++) {
        lastSample = pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 0.0,
            accuracy: 4.0,
            offsetSeconds: i,
          ),
        );
      }

      expect(lastSample, isNotNull);
      expect(lastSample!.displaySpeedKmh, equals(0.0));
      expect(lastSample.isStationaryLocked, isTrue);
      expect(lastSample.isStationary, isTrue);
      expect(pipeline.totalDistanceMeters, equals(0.0));
      expect(pipeline.confirmedTopSpeedKmh, equals(0.0));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST B: Stationary noisy coordinates => 0 km/h
    // ─────────────────────────────────────────────────────────────────────────
    test('TEST B: stationary noisy coordinates => 0 km/h display speed', () {
      final random = math.Random(12345);
      const centerLat = 37.7749;
      const centerLon = -122.4194;

      for (int i = 0; i < 30; i++) {
        // GPS wander ±2 to 5 meters around center
        final dLat = (random.nextDouble() - 0.5) * 0.00004;
        final dLon = (random.nextDouble() - 0.5) * 0.00004;
        final noisySpeed =
            0.1 + (random.nextDouble() * 0.5); // 0.1–0.6 m/s (0.36–2.16 km/h)

        final sample = pipeline.process(
          makeSample(
            lat: centerLat + dLat,
            lon: centerLon + dLon,
            speedMps: noisySpeed,
            accuracy: 12.0 + (random.nextDouble() * 8.0),
            offsetSeconds: i,
          ),
        );

        expect(sample.displaySpeedKmh, equals(0.0));
        expect(sample.isStationaryLocked, isTrue);
      }

      expect(pipeline.totalDistanceMeters, equals(0.0));
      expect(pipeline.confirmedTopSpeedKmh, equals(0.0));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST C: One 5 km/h bad sample => still 0
    // ─────────────────────────────────────────────────────────────────────────
    test('TEST C: one 5 km/h bad sample => still 0 km/h', () {
      // 1. Establish initial stationary state
      for (int i = 0; i < 3; i++) {
        pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 0.0,
            accuracy: 5.0,
            offsetSeconds: i,
          ),
        );
      }
      expect(pipeline.isStationaryLocked, isTrue);

      // 2. Erroneous single spike: 5.0 km/h (1.39 m/s) with small GPS jump
      final spikeSample = pipeline.process(
        makeSample(
          lat: 37.77492,
          lon: -122.4194,
          speedMps: 1.39, // 5 km/h
          accuracy: 15.0,
          offsetSeconds: 3,
        ),
      );

      // Single spike must NOT exit stationary lock
      expect(spikeSample.isStationaryLocked, isTrue);
      expect(spikeSample.displaySpeedKmh, equals(0.0));
      expect(pipeline.confirmedTopSpeedKmh, equals(0.0));

      // 3. Next sample returns to 0
      final returnSample = pipeline.process(
        makeSample(
          lat: 37.7749,
          lon: -122.4194,
          speedMps: 0.0,
          accuracy: 5.0,
          offsetSeconds: 4,
        ),
      );
      expect(returnSample.displaySpeedKmh, equals(0.0));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST D: Three valid moving samples => stationary lock exits
    // ─────────────────────────────────────────────────────────────────────────
    test('TEST D: three valid moving samples => stationary lock exits', () {
      // Establish stationary
      for (int i = 0; i < 3; i++) {
        pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 0.0,
            accuracy: 5.0,
            offsetSeconds: i,
          ),
        );
      }
      expect(pipeline.isStationaryLocked, isTrue);

      // Moving sample 1: 12 km/h (3.33 m/s), moved ~3.5m
      final m1 = pipeline.process(
        makeSample(
          lat: 37.77493,
          lon: -122.4194,
          speedMps: 3.33,
          accuracy: 5.0,
          offsetSeconds: 3,
        ),
      );
      expect(
        m1.isStationaryLocked,
        isTrue,
        reason: 'Sample 1 alone must not release lock',
      );
      expect(m1.displaySpeedKmh, equals(0.0));

      // Moving sample 2: 15 km/h (4.16 m/s), moved ~4m
      final m2 = pipeline.process(
        makeSample(
          lat: 37.77497,
          lon: -122.4194,
          speedMps: 4.16,
          accuracy: 5.0,
          offsetSeconds: 4,
        ),
      );
      expect(
        m2.isStationaryLocked,
        isTrue,
        reason: 'Sample 2 alone must not release lock',
      );
      expect(m2.displaySpeedKmh, equals(0.0));

      // Moving sample 3: 18 km/h (5.0 m/s), moved ~5m
      final m3 = pipeline.process(
        makeSample(
          lat: 37.77502,
          lon: -122.4194,
          speedMps: 5.0,
          accuracy: 5.0,
          offsetSeconds: 5,
        ),
      );
      expect(
        m3.isStationaryLocked,
        isFalse,
        reason: '3 consistent moving samples must release lock',
      );
      expect(m3.displaySpeedKmh, greaterThan(0.0));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST E: Poor accuracy + tiny displacement => 0 km/h
    // ─────────────────────────────────────────────────────────────────────────
    test('TEST E: poor accuracy + tiny displacement => 0 km/h', () {
      pipeline.process(
        makeSample(
          lat: 37.7749,
          lon: -122.4194,
          speedMps: 0.0,
          offsetSeconds: 0,
        ),
      );

      // Poor accuracy 45m with 0.5m displacement and platform reported 1.0 m/s (3.6 km/h)
      final sample = pipeline.process(
        makeSample(
          lat: 37.774905,
          lon: -122.4194,
          speedMps: 1.0,
          accuracy: 45.0,
          offsetSeconds: 1,
        ),
      );

      expect(sample.displaySpeedKmh, equals(0.0));
      expect(sample.isStationaryLocked, isTrue);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST F: Real movement above threshold => correct speed displayed
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'TEST F: real movement above threshold => correct speed displayed',
      () {
        // 15 consecutive moving points at 45 km/h (12.5 m/s) = 12.5m per second
        CleanGpsSample? lastSample;
        for (int i = 0; i < 15; i++) {
          lastSample = pipeline.process(
            makeSample(
              lat: 37.7749 + (i * 0.000112),
              lon: -122.4194,
              speedMps: 12.5,
              accuracy: 4.0,
              offsetSeconds: i,
            ),
          );
        }

        expect(lastSample, isNotNull);
        expect(lastSample!.isStationaryLocked, isFalse);
        expect(lastSample.displaySpeedKmh, closeTo(45.0, 5.0));
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST G: Stationary jitter does not affect top speed
    // ─────────────────────────────────────────────────────────────────────────
    test('TEST G: stationary jitter does not affect top speed', () {
      final random = math.Random(999);
      for (int i = 0; i < 40; i++) {
        final dLat = (random.nextDouble() - 0.5) * 0.00003;
        final dLon = (random.nextDouble() - 0.5) * 0.00003;
        final jitterSpeed = random.nextDouble() * 1.5; // up to 5.4 km/h

        pipeline.process(
          makeSample(
            lat: 37.7749 + dLat,
            lon: -122.4194 + dLon,
            speedMps: jitterSpeed,
            accuracy: 10.0,
            offsetSeconds: i,
          ),
        );
      }

      expect(pipeline.confirmedTopSpeedKmh, equals(0.0));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST H: Stationary jitter does not add meaningful distance
    // ─────────────────────────────────────────────────────────────────────────
    test('TEST H: stationary jitter does not add meaningful distance', () {
      final random = math.Random(777);
      for (int i = 0; i < 100; i++) {
        final dLat = (random.nextDouble() - 0.5) * 0.00005;
        final dLon = (random.nextDouble() - 0.5) * 0.00005;

        pipeline.process(
          makeSample(
            lat: 37.7749 + dLat,
            lon: -122.4194 + dLon,
            speedMps: 0.2,
            accuracy: 15.0,
            offsetSeconds: i,
          ),
        );
      }

      expect(pipeline.totalDistanceMeters, equals(0.0));
    });
  });

  group(
    'TripRank V2 — Active Drive Part A: Map Interaction & Camera State Suite',
    () {
      test(
        'TEST I: User gesture disengages follow mode into USER_EXPLORING',
        () {
          final adapter = MapboxTripMapAdapter();
          adapter.followVehicle(followHeading: true);

          expect(adapter.isFollowing, isTrue);
          expect(adapter.cameraMode, equals(MapCameraMode.followHeading));

          // User interacts/drags map
          adapter.stopFollowing();

          expect(adapter.isFollowing, isFalse);
          expect(adapter.cameraMode, equals(MapCameraMode.free));
        },
      );

      test(
        'TEST J: Vehicle marker continues updating independently during USER_EXPLORING',
        () async {
          final adapter = MapboxTripMapAdapter();
          adapter.followVehicle(followHeading: true);
          adapter.stopFollowing(); // enter USER_EXPLORING

          expect(adapter.isFollowing, isFalse);

          // New GPS position arrives while exploring
          const newPos = MapCoordinate(37.7800, -122.4200);
          await adapter.setVehiclePosition(
            const MapVehicleState(
              position: newPos,
              bearing: 90.0,
              speedKmh: 45.0,
            ),
          );

          // Vehicle state is properly recorded without forcing camera follow
          expect(adapter.vehicleState?.position.latitude, equals(37.7800));
          // Bearing is smoothed with factor 0.8 from 0.0 -> 72.0
          expect(adapter.vehicleState?.bearing, closeTo(72.0, 0.1));
          expect(adapter.isFollowing, isFalse);
        },
      );

      test(
        'TEST K: Recenter smoothly restores follow mode with dynamic padded viewport',
        () async {
          final adapter = MapboxTripMapAdapter();
          adapter.setViewportPadding(
            const EdgeInsets.only(bottom: 220, top: 80),
          );
          await adapter.followVehicle(followHeading: true);

          // User explores
          adapter.stopFollowing();
          expect(adapter.isFollowing, isFalse);

          // Tap Recenter button
          await adapter.recenter();

          expect(adapter.isFollowing, isTrue);
          expect(adapter.cameraMode, equals(MapCameraMode.followHeading));
          expect(adapter.viewportPadding.bottom, equals(220.0));
        },
      );

      test(
        'TEST L: Viewport padding dynamically updates when telemetry expands/collapses',
        () {
          final adapter = MapboxTripMapAdapter();

          // Collapsed telemetry
          adapter.setViewportPadding(
            const EdgeInsets.only(bottom: 120, top: 80),
          );
          expect(adapter.viewportPadding.bottom, equals(120.0));

          // Expanded telemetry
          adapter.setViewportPadding(
            const EdgeInsets.only(bottom: 230, top: 80),
          );
          expect(adapter.viewportPadding.bottom, equals(230.0));

          // Collapsed again
          adapter.setViewportPadding(
            const EdgeInsets.only(bottom: 120, top: 80),
          );
          expect(adapter.viewportPadding.bottom, equals(120.0));
        },
      );
    },
  );
}

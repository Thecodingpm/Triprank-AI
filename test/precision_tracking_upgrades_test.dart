import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/driving_analytics_engine.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/gps/gps_service.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/scoring/driver_style_classifier.dart';
import 'package:trip_pulse_ai/features/maps/data/route_map_matching_service.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_detection_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/zero_to_sixty_tracker.dart';
import 'package:trip_pulse_ai/features/trip_recording/data/active_trip_checkpoint_service.dart';

void main() {
  group('Precision Tracking Upgrades', () {
    test('GpsService.seedPreTripPoints preserves initial mileage and route points', () {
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
    });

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
        tracker.evaluate(speedKmh: 45.0, timestamp: t0.add(const Duration(seconds: 2))),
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

    test('DriverStyleClassifier classifies speed buckets and driver personas', () {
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
    });

    test('ActiveTripCheckpoint round-trips JSON cleanly for crash recovery', () {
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
    });

    test('DrivingAnalyticsEngine ignores single-sample GPS speed glitch on cruise control', () {
      final engine = DrivingAnalyticsEngine()..startTrip();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      // Calm highway cruise at 30 m/s (~108 km/h)
      engine.addGpsPoint(GpsPoint(
        latitude: 37.7749,
        longitude: -122.4194,
        altitude: 10.0,
        speed: 30.0,
        heading: 0.0,
        accuracy: 5.0,
        timestamp: t0,
      ));
      // Single-sample GPS Doppler dip (-5 m/s in 1s -> -5 m/s^2)
      engine.addGpsPoint(GpsPoint(
        latitude: 37.7752,
        longitude: -122.4194,
        altitude: 10.0,
        speed: 25.0,
        heading: 0.0,
        accuracy: 5.0,
        timestamp: t0.add(const Duration(seconds: 1)),
      ));
      // Immediately recovers to 30 m/s
      engine.addGpsPoint(GpsPoint(
        latitude: 37.7755,
        longitude: -122.4194,
        altitude: 10.0,
        speed: 30.0,
        heading: 0.0,
        accuracy: 5.0,
        timestamp: t0.add(const Duration(seconds: 2)),
      ));

      expect(engine.events, isEmpty);
    });

    test('DrivingAnalyticsEngine detects sustained GPS harsh braking with good accuracy', () {
      final engine = DrivingAnalyticsEngine()..startTrip();
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);

      engine.addGpsPoint(GpsPoint(
        latitude: 37.7749,
        longitude: -122.4194,
        altitude: 10.0,
        speed: 25.0,
        heading: 0.0,
        accuracy: 5.0,
        timestamp: t0,
      ));
      engine.addGpsPoint(GpsPoint(
        latitude: 37.7751,
        longitude: -122.4194,
        altitude: 10.0,
        speed: 21.0, // -4.0 m/s^2
        heading: 0.0,
        accuracy: 5.0,
        timestamp: t0.add(const Duration(seconds: 1)),
      ));
      engine.addGpsPoint(GpsPoint(
        latitude: 37.7752,
        longitude: -122.4194,
        altitude: 10.0,
        speed: 17.0, // -4.0 m/s^2 sustained
        heading: 0.0,
        accuracy: 5.0,
        timestamp: t0.add(const Duration(seconds: 2)),
      ));

      expect(
        engine.events.any((e) => e.type == DrivingEventType.harshBraking),
        isTrue,
      );
    });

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
  });
}

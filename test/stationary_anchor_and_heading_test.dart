/// Parked-vehicle position anchoring + compass/GPS heading fusion.
library;

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import 'package:trip_pulse_ai/features/maps/domain/heading_fusion.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_pipeline.dart';

void main() {
  group('GpsQualityPipeline stationary anchor', () {
    final baseTime = DateTime(2026, 6, 1, 12, 0, 0);

    RawGpsSample sample({
      required double lat,
      required double lon,
      required double speedMps,
      required int second,
      double accuracy = 6.0,
    }) {
      return RawGpsSample(
        latitude: lat,
        longitude: lon,
        altitudeMeters: 50.0,
        timestamp: baseTime.add(Duration(seconds: second)),
        horizontalAccuracyMeters: accuracy,
        speedMps: speedMps,
        headingDegrees: 0.0,
        speedAccuracyMps: null,
      );
    }

    test('parked GPS noise never moves the emitted position', () {
      final pipeline = GpsQualityPipeline();
      final random = math.Random(42);
      const centerLat = 37.7749;
      const centerLon = -122.4194;

      CleanGpsSample? first;
      for (var i = 0; i < 60; i++) {
        final clean = pipeline.process(
          sample(
            lat: centerLat + (random.nextDouble() - 0.5) * 0.00008,
            lon: centerLon + (random.nextDouble() - 0.5) * 0.00008,
            speedMps: 0.1,
            second: i,
          ),
        );
        if (clean.isRejected) continue;
        first ??= clean;
        expect(clean.latitude, first.latitude);
        expect(clean.longitude, first.longitude);
      }
      expect(first, isNotNull);
    });

    test('anchor releases and the position follows once driving starts', () {
      final pipeline = GpsQualityPipeline();
      const centerLat = 37.7749;
      const centerLon = -122.4194;

      CleanGpsSample? first;
      for (var i = 0; i < 5; i++) {
        final clean = pipeline.process(
          sample(lat: centerLat, lon: centerLon, speedMps: 0.0, second: i),
        );
        first ??= clean;
      }

      CleanGpsSample? last;
      for (var i = 0; i < 12; i++) {
        last = pipeline.process(
          sample(
            lat: centerLat + (i + 1) * 0.0001, // ~11 m per second north
            lon: centerLon,
            speedMps: 11.0,
            second: 5 + i,
            accuracy: 5.0,
          ),
        );
      }

      expect(last!.isStationaryLocked, isFalse);
      // Raw position moved ~130 m; the filtered output must clearly follow.
      expect(last.latitude, greaterThan(first!.latitude + 0.0002));
    });
  });

  group('HeadingFusion', () {
    test('uses the compass when standing still', () {
      final f = HeadingFusion()
        ..compassDeg = 123
        ..gpsCourseDeg = 270
        ..speedKmh = 0;
      expect(f.heading, closeTo(123, 1e-9));
    });

    test('uses GPS course at driving speed', () {
      final f = HeadingFusion()
        ..compassDeg = 123
        ..gpsCourseDeg = 270
        ..speedKmh = 50;
      expect(f.heading, closeTo(270, 1e-9));
    });

    test('blends along the shortest arc across north', () {
      final f = HeadingFusion()
        ..compassDeg = 350
        ..gpsCourseDeg = 10
        ..speedKmh = 8.5; // halfway between 5 and 12 km/h is 8.5
      expect(shortestAngleDelta(f.heading!, 0).abs(), lessThan(0.01));
    });

    test('falls back to whichever source exists', () {
      expect(HeadingFusion().heading, isNull);
      expect((HeadingFusion()..compassDeg = 45).heading, closeTo(45, 1e-9));
      expect((HeadingFusion()..gpsCourseDeg = 200).heading, closeTo(200, 1e-9));
    });
  });

  group('angle helpers', () {
    test('CircularSmoother crosses 359 -> 1 without swinging through 180', () {
      final s = CircularSmoother();
      s.update(359, 1.0);
      final v = s.update(1, 0.5);
      expect(shortestAngleDelta(v, 0).abs(), lessThan(0.01));
    });

    test('shortestAngleDelta wraps correctly', () {
      expect(shortestAngleDelta(350, 10), closeTo(20, 1e-9));
      expect(shortestAngleDelta(10, 350), closeTo(-20, 1e-9));
      expect(shortestAngleDelta(0, 180).abs(), closeTo(180, 1e-9));
    });

    test('cardinalLabel names real compass directions', () {
      expect(cardinalLabel(0), 'N');
      expect(cardinalLabel(44), 'NE');
      expect(cardinalLabel(90), 'E');
      expect(cardinalLabel(181), 'S');
      expect(cardinalLabel(225), 'SW');
      expect(cardinalLabel(270), 'W');
      expect(cardinalLabel(359), 'N');
      expect(cardinalLabel(22, eightPoint: false), 'NNE');
    });
  });
}

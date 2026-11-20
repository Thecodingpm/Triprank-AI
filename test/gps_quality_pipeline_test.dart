/// Chunk 6 — GPS Quality Pipeline Unit Tests (Tests A–Q + Benchmarks)
///
/// Pure Dart unit tests for [GpsQualityPipeline], [GpsQualityConfig],
/// and [GpsQualityModels].
library;

import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';

import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_pipeline.dart';

void main() {
  group('GpsQualityPipeline — Tests A to Q', () {
    late GpsQualityPipeline pipeline;
    late DateTime baseTime;

    setUp(() {
      pipeline = GpsQualityPipeline();
      baseTime = DateTime(2026, 6, 1, 12, 0, 0);
    });

    RawGpsSample makeSample({
      required double lat,
      required double lon,
      double? speedMps,
      double? headingDegrees,
      double accuracy = 5.0,
      double? speedAccuracyMps,
      int offsetSeconds = 0,
      double altitudeMeters = 50.0,
    }) {
      return RawGpsSample(
        latitude: lat,
        longitude: lon,
        altitudeMeters: altitudeMeters,
        timestamp: baseTime.add(Duration(seconds: offsetSeconds)),
        horizontalAccuracyMeters: accuracy,
        speedMps: speedMps,
        headingDegrees: headingDegrees,
        speedAccuracyMps: speedAccuracyMps,
      );
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Test A: Stationary vehicle jitter rejection
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test A: Stationary vehicle jitter rejection — distance remains ~0',
      () {
        // Car is parked at lat: 37.7749, lon: -122.4194
        // GPS jitters randomly ±2 to 6 meters around this point with low speed
        final random = math.Random(42);
        const centerLat = 37.7749;
        const centerLon = -122.4194;

        CleanGpsSample? lastSample;
        for (int i = 0; i < 60; i++) {
          // Offset by tiny fraction of a degree (~few meters)
          final dLat = (random.nextDouble() - 0.5) * 0.00008;
          final dLon = (random.nextDouble() - 0.5) * 0.00008;

          final raw = makeSample(
            lat: centerLat + dLat,
            lon: centerLon + dLon,
            speedMps: 0.1, // ~0.36 km/h, well below stationary threshold
            headingDegrees: 0.0,
            accuracy: 6.0,
            offsetSeconds: i,
          );

          lastSample = pipeline.process(raw);
        }

        expect(lastSample, isNotNull);
        expect(lastSample!.isStationary, isTrue);
        // Total accumulated distance should be tightly constrained by deadband
        expect(pipeline.totalDistanceMeters, lessThan(15.0));
        expect(pipeline.movingTimeSeconds, equals(0));
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test B: Sudden teleport / jump rejection
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test B: Sudden teleport jump rejected with impossibleTeleport reason',
      () {
        // Driving normally at 50 km/h (13.88 m/s) heading North
        // 1 deg lat is ~111,000m -> 13.88m is ~0.000125 deg
        final p1 = pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 13.88,
            headingDegrees: 0.0,
            offsetSeconds: 0,
          ),
        );
        expect(p1.quality, equals(GpsQuality.excellent));

        final p2 = pipeline.process(
          makeSample(
            lat: 37.775025,
            lon: -122.4194,
            speedMps: 13.88,
            headingDegrees: 0.0,
            offsetSeconds: 1,
          ),
        );
        expect(p2.quality, equals(GpsQuality.excellent));
        final distanceBeforeJump = pipeline.totalDistanceMeters;

        // Teleport: Jump 25 km away in 1 second! Implied speed = 90,000 km/h > 500 km/h
        final teleportSample = pipeline.process(
          makeSample(
            lat: 38.0000,
            lon: -122.4194,
            speedMps: 13.88,
            headingDegrees: 0.0,
            offsetSeconds: 2,
          ),
        );

        expect(teleportSample.quality, equals(GpsQuality.rejected));
        expect(
          teleportSample.rejectionReason,
          equals(GpsRejectionReason.impossibleTeleport),
        );
        // Crucial: Total distance MUST NOT have added the 25km
        expect(pipeline.totalDistanceMeters, equals(distanceBeforeJump));
        expect(
          pipeline.rejectionCounts[GpsRejectionReason.impossibleTeleport],
          equals(1),
        );
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test C: High accuracy degradation / rejection
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test C: High accuracy degradation and rejection above maxAcceptedAccuracy',
      () {
        // 1. Excellent accuracy (<10m)
        final pGood = pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            accuracy: 4.5,
            offsetSeconds: 0,
          ),
        );
        expect(pGood.quality, equals(GpsQuality.excellent));

        // 2. Degraded accuracy (22m: between 20m and 35m)
        final pDegraded = pipeline.process(
          makeSample(
            lat: 37.7750,
            lon: -122.4194,
            accuracy: 25.0,
            offsetSeconds: 1,
          ),
        );
        expect(pDegraded.quality, equals(GpsQuality.degraded));

        // 3. Poor accuracy (45m: between 35m and 65m)
        final pPoor = pipeline.process(
          makeSample(
            lat: 37.7751,
            lon: -122.4194,
            accuracy: 50.0,
            offsetSeconds: 2,
          ),
        );
        expect(pPoor.quality, equals(GpsQuality.poor));

        // 4. Unacceptable accuracy (> 65m)
        final pRejected = pipeline.process(
          makeSample(
            lat: 37.7752,
            lon: -122.4194,
            accuracy: 85.0,
            offsetSeconds: 3,
          ),
        );
        expect(pRejected.quality, equals(GpsQuality.rejected));
        expect(
          pRejected.rejectionReason,
          equals(GpsRejectionReason.accuracyTooLow),
        );
        expect(
          pipeline.rejectionCounts[GpsRejectionReason.accuracyTooLow],
          equals(1),
        );
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test D: Tunnel entry and exit (GPS outage)
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test D: Tunnel exit after 45s gap resets filter and plausibly credits distance',
      () {
        // Drive at 90 km/h (25 m/s)
        pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 25.0,
            offsetSeconds: 0,
          ),
        );

        // 45 seconds later, exits tunnel 1125m ahead (implies 25 m/s = 90 km/h)
        // 1125m North is approx 0.0101 degrees latitude
        final tunnelExit = pipeline.process(
          makeSample(
            lat: 37.7749 + 0.0101,
            lon: -122.4194,
            speedMps: 25.0,
            offsetSeconds: 45,
          ),
        );

        // Because gap > 15s, it triggers a clean filter reset, not a teleport rejection
        expect(tunnelExit.quality, isNot(equals(GpsQuality.rejected)));
        expect(pipeline.totalDistanceMeters, greaterThan(1000.0));
        expect(pipeline.totalDistanceMeters, lessThan(1300.0));
        expect(pipeline.gapCount, equals(1));
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test E: Top speed spike rejection vs consistent confirmation
    // ─────────────────────────────────────────────────────────────────────────
    test('Test E: Single speed spike rejected; 3 consistent samples confirmed', () {
      // Driving at 50 km/h (13.89 m/s)
      for (int i = 0; i < 5; i++) {
        pipeline.process(
          makeSample(
            lat: 37.7749 + (i * 0.000125),
            lon: -122.4194,
            speedMps: 13.89, // 50 km/h
            offsetSeconds: i,
          ),
        );
      }
      expect(pipeline.confirmedTopSpeedKmh, closeTo(50.0, 1.0));

      // Single erroneous spike: 180 km/h (50 m/s) for 1 second
      pipeline.process(
        makeSample(
          lat: 37.7756,
          lon: -122.4194,
          speedMps: 50.0, // 180 km/h spike
          offsetSeconds: 5,
        ),
      );

      // Top speed must NOT be updated to 180 km/h because it lacks consistency window (3)
      expect(pipeline.confirmedTopSpeedKmh, closeTo(50.0, 1.0));

      // Now accelerate to highway speed: 120 km/h (33.33 m/s) consistently for 3 seconds
      pipeline.process(
        makeSample(
          lat: 37.7759,
          lon: -122.4194,
          speedMps: 33.33,
          offsetSeconds: 6,
        ),
      );
      pipeline.process(
        makeSample(
          lat: 37.7762,
          lon: -122.4194,
          speedMps: 33.33,
          offsetSeconds: 7,
        ),
      );
      pipeline.process(
        makeSample(
          lat: 37.7765,
          lon: -122.4194,
          speedMps: 33.33,
          offsetSeconds: 8,
        ),
      );

      // Now top speed of ~120 km/h should be confirmed!
      expect(pipeline.confirmedTopSpeedKmh, closeTo(120.0, 1.5));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test F: Red light / stop-and-go
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test F: Red light suppresses drift; resume movement clears deadband',
      () {
        // 1. Move at 40 km/h for 4s
        for (int i = 0; i < 4; i++) {
          pipeline.process(
            makeSample(
              lat: 37.7749 + (i * 0.0001),
              lon: -122.4194,
              speedMps: 11.11, // 40 km/h
              offsetSeconds: i,
            ),
          );
        }
        final distAfterMove = pipeline.totalDistanceMeters;
        expect(distAfterMove, greaterThan(15.0));

        // 2. Stop at red light for 30s with jitter
        final stopLat = 37.7749 + (3 * 0.0001);
        for (int i = 4; i <= 34; i++) {
          pipeline.process(
            makeSample(
              lat: stopLat + ((i % 3) * 0.00001), // tiny jitter
              lon: -122.4194,
              speedMps: 0.0,
              offsetSeconds: i,
            ),
          );
        }

        // Distance should barely change (stationary deadband in effect)
        expect(pipeline.totalDistanceMeters, closeTo(distAfterMove, 5.0));

        // 3. Green light: accelerate to 35 km/h (9.72 m/s)
        for (int i = 35; i <= 40; i++) {
          pipeline.process(
            makeSample(
              lat: stopLat + ((i - 34) * 0.00009),
              lon: -122.4194,
              speedMps: 9.72,
              offsetSeconds: i,
            ),
          );
        }

        expect(pipeline.totalDistanceMeters, greaterThan(distAfterMove + 25.0));
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test G: Sharp turn heading preservation & wrap-around
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test G: 90-degree turn preserved in route and heading wrap-around 359->1',
      () {
        // Moving North at 359°
        final p1 = pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 10.0,
            headingDegrees: 359.0,
            offsetSeconds: 0,
          ),
        );
        expect(p1.headingDegrees, closeTo(359.0, 0.1));

        // Wrap-around across 0°: next sample heading is 1°
        final p2 = pipeline.process(
          makeSample(
            lat: 37.7750,
            lon: -122.4194,
            speedMps: 10.0,
            headingDegrees: 1.0,
            offsetSeconds: 1,
          ),
        );
        expect(p2.headingDegrees, closeTo(1.0, 0.1));

        // Sharp 90° right turn to East (heading 90°)
        final p3 = pipeline.process(
          makeSample(
            lat: 37.7750,
            lon: -122.4190,
            speedMps: 10.0,
            headingDegrees: 90.0,
            offsetSeconds: 2,
          ),
        );

        // Corner point should be marked for route persistence
        expect(p3.persistToRoute, isTrue);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test H: Route sampling / compression check
    // ─────────────────────────────────────────────────────────────────────────
    test('Test H: Route compression reduces point count on straight path', () {
      // Drive straight for 60 seconds at 15 m/s (54 km/h) = 900 meters total
      int persistedCount = 0;
      for (int i = 0; i < 60; i++) {
        final sample = pipeline.process(
          makeSample(
            lat: 37.7749 + (i * 0.000135),
            lon: -122.4194,
            speedMps: 15.0,
            headingDegrees: 0.0,
            offsetSeconds: i,
          ),
        );
        if (sample.persistToRoute) {
          persistedCount++;
        }
      }

      // Raw points: 60
      // routeMinDistanceMeters is 25m, each second moves ~15m
      // So roughly every 2 seconds we persist a point (~25-40 points instead of 60)
      expect(persistedCount, lessThan(45));
      expect(persistedCount, greaterThan(15));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test I: Kalman filtering smooths noisy lateral jitter
    // ─────────────────────────────────────────────────────────────────────────
    test('Test I: Kalman filter reduces lateral jitter variance', () {
      final rawLons = <double>[];
      final filteredLons = <double>[];

      // Drive North, but raw longitude jitters alternating +0.00008, -0.00008
      for (int i = 0; i < 20; i++) {
        final jitter = (i % 2 == 0) ? 0.00008 : -0.00008;
        final rawLon = -122.4194 + jitter;
        rawLons.add(rawLon);

        final sample = pipeline.process(
          makeSample(
            lat: 37.7749 + (i * 0.0001),
            lon: rawLon,
            speedMps: 10.0,
            offsetSeconds: i,
          ),
        );

        filteredLons.add(sample.longitude);
      }

      // Variance of filtered longitude should be smaller than raw longitude
      double calcVariance(List<double> values) {
        final mean = values.reduce((a, b) => a + b) / values.length;
        return values
                .map((x) => math.pow(x - mean, 2))
                .reduce((a, b) => a + b) /
            values.length;
      }

      final rawVar = calcVariance(rawLons);
      final filteredVar = calcVariance(filteredLons);

      expect(filteredVar, lessThan(rawVar));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test J: Speed hierarchy
    // ─────────────────────────────────────────────────────────────────────────
    test('Test J: Speed hierarchy (platform -> derived -> previous)', () {
      // 1. Platform speed provided: uses platform speed
      final p1 = pipeline.process(
        makeSample(
          lat: 37.7749,
          lon: -122.4194,
          speedMps: 15.0, // 54 km/h
          offsetSeconds: 0,
        ),
      );
      expect(p1.trustedSpeedKmh, closeTo(54.0, 0.5));

      // 2. Platform speed is null: derives speed from displacement
      // 15m in 1s = 15 m/s = 54 km/h
      final p2 = pipeline.process(
        makeSample(
          lat: 37.7749 + 0.000135,
          lon: -122.4194,
          speedMps: null,
          offsetSeconds: 1,
        ),
      );
      expect(p2.trustedSpeedKmh, closeTo(54.0, 5.0));
      expect(p2.rawSpeedMps, isNull);

      // 3. Implausible leap with speedMps=null: falls back to previous
      final p3 = pipeline.process(
        makeSample(
          lat: 37.7755,
          lon: -122.4194,
          speedMps: null,
          offsetSeconds: 2,
        ),
      );
      expect(p3.trustedSpeedKmh, isNotNull);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test K: Negative speed and invalid timestamp handling
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test K: Negative speed treated as null; stale timestamp rejected',
      () {
        // Negative speed (-1.0 from platform)
        final p1 = pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: -1.0,
            offsetSeconds: 5,
          ),
        );
        expect(p1.trustedSpeedKmh, greaterThanOrEqualTo(0.0));

        // Stale timestamp: time moves backwards
        final pStale = pipeline.process(
          makeSample(
            lat: 37.7750,
            lon: -122.4194,
            speedMps: 10.0,
            offsetSeconds: 2, // earlier than offset 5!
          ),
        );
        expect(pStale.quality, equals(GpsQuality.rejected));
        expect(
          pStale.rejectionReason,
          equals(GpsRejectionReason.staleTimestamp),
        );
        expect(
          pipeline.rejectionCounts[GpsRejectionReason.staleTimestamp],
          equals(1),
        );
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test L: Route corner heading delta test
    // ─────────────────────────────────────────────────────────────────────────
    test('Test L: Heading delta >= 25 deg marks persistToRoute true', () {
      pipeline.process(
        makeSample(
          lat: 37.7749,
          lon: -122.4194,
          speedMps: 10.0,
          headingDegrees: 0.0,
          offsetSeconds: 0,
        ),
      );

      // Small movement (6m) with 30° turn
      final cornerSample = pipeline.process(
        makeSample(
          lat: 37.77495,
          lon: -122.41935,
          speedMps: 10.0,
          headingDegrees: 30.0,
          offsetSeconds: 1,
        ),
      );

      expect(cornerSample.persistToRoute, isTrue);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test M: Stationary deadband reset on movement
    // ─────────────────────────────────────────────────────────────────────────
    test('Test M: Moving faster than threshold exits stationary state', () {
      // Establish stationary
      for (int i = 0; i < 5; i++) {
        pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 0.0,
            offsetSeconds: i,
          ),
        );
      }

      // Accelerate to 20 km/h (5.55 m/s)
      final movingSample = pipeline.process(
        makeSample(
          lat: 37.7751,
          lon: -122.4194,
          speedMps: 5.55,
          offsetSeconds: 6,
        ),
      );

      expect(movingSample.isStationary, isFalse);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test N: Average moving speed and moving time calculation
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test N: Moving time and average moving speed exclude stationary time',
      () {
        // Move for 10 seconds at 10 m/s (36 km/h) = 100 meters (11 points = 10 intervals)
        for (int i = 0; i <= 10; i++) {
          pipeline.process(
            makeSample(
              lat: 37.7749 + (i * 0.00009),
              lon: -122.4194,
              speedMps: 10.0, // 36 km/h
              offsetSeconds: i,
            ),
          );
        }

        // Stop for 10 seconds
        final stopLat = 37.7749 + (10 * 0.00009);
        for (int i = 11; i <= 20; i++) {
          pipeline.process(
            makeSample(
              lat: stopLat,
              lon: -122.4194,
              speedMps: 0.0,
              offsetSeconds: i,
            ),
          );
        }

        // Moving time should be ~10 seconds, not 20 seconds
        expect(pipeline.movingTimeSeconds, equals(10));
        // Average moving speed should be close to 36 km/h
        expect(pipeline.averageMovingSpeedKmh, closeTo(36.0, 5.0));
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test O: Diagnostics counters test
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test O: Diagnostics counters record all rejections and passes correctly',
      () {
        // 1 good
        pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            accuracy: 5.0,
            offsetSeconds: 0,
          ),
        );

        // 1 accuracy too low
        pipeline.process(
          makeSample(
            lat: 37.7750,
            lon: -122.4194,
            accuracy: 100.0,
            offsetSeconds: 1,
          ),
        );

        // 1 teleport jump
        pipeline.process(
          makeSample(
            lat: 38.5000,
            lon: -122.4194,
            accuracy: 5.0,
            offsetSeconds: 2,
          ),
        );

        expect(pipeline.acceptedCount, equals(1));
        expect(pipeline.rejectedCount, equals(2));
        expect(
          pipeline.rejectionCounts[GpsRejectionReason.accuracyTooLow],
          equals(1),
        );
        expect(
          pipeline.rejectionCounts[GpsRejectionReason.impossibleTeleport],
          equals(1),
        );
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test P: Performance benchmark (10,000 points)
    // ─────────────────────────────────────────────────────────────────────────
    test('Test P: Process 10,000 points in under 1000ms', () {
      final stopwatch = Stopwatch()..start();

      for (int i = 0; i < 10000; i++) {
        pipeline.process(
          makeSample(
            lat: 37.7749 + (i * 0.00001),
            lon: -122.4194,
            speedMps: 12.0,
            headingDegrees: 45.0,
            accuracy: 5.0,
            offsetSeconds: i,
          ),
        );
      }

      stopwatch.stop();
      // Must process 10,000 points well within 1 second (typically < 100ms)
      expect(stopwatch.elapsedMilliseconds, lessThan(1000));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test Q: RemoteConfig overrides & config immutability
    // ─────────────────────────────────────────────────────────────────────────
    test(
      'Test Q: GpsQualityConfig applyRemoteOverrides updates target fields',
      () {
        const config = GpsQualityConfig.defaults;
        expect(config.maxAcceptedAccuracyMeters, equals(65.0));
        expect(config.maxPlausibleSpeedKmh, equals(280.0));

        final updated = config.applyRemoteOverrides(
          maxAccuracyM: 40.0,
          maxPlausibleSpeedKmh: 220.0,
          stationaryDeadbandM: 20.0,
          topSpeedConfidenceMin: 0.75,
        );

        expect(updated.maxAcceptedAccuracyMeters, equals(40.0));
        expect(updated.maxPlausibleSpeedKmh, equals(220.0));
        expect(updated.stationaryDistanceDeadbandMeters, equals(20.0));
        expect(updated.topSpeedMinimumConfidence, equals(0.75));
        // Untouched field retains default
        expect(updated.preferredAccuracyMeters, equals(20.0));
        expect(updated.maxTeleportImpliedSpeedKmh, equals(500.0));
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // Test R: Short pull-away from a stop credits the unlock-proving samples
    // ─────────────────────────────────────────────────────────────────────────
    test('Test R: Short ~12m pull-away from a stop is not discarded by the '
        'stationary-lock exit transition', () {
      const lonPerMeter = 1 / 111320.0;
      // 1. Establish a genuine stationary lock first.
      for (int i = 0; i < 3; i++) {
        pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 0.0,
            offsetSeconds: i,
          ),
        );
      }
      expect(pipeline.isStationaryLocked, isTrue);

      // 2. Pull away ~2 m/s (7.2 km/h) for 6 one-second fixes (~12m).
      for (int i = 1; i <= 6; i++) {
        pipeline.process(
          makeSample(
            lat: 37.7749,
            lon: -122.4194 + (i * 2.0 * lonPerMeter),
            speedMps: 2.0,
            offsetSeconds: 3 + i,
          ),
        );
      }

      // The samples that proved this was real movement (building towards
      // stationaryLockExitSamples) must be credited, not discarded — only
      // genuine jitter that never leads to an exit should be thrown away.
      expect(pipeline.hasExitedStationaryLock, isTrue);
      expect(pipeline.totalDistanceMeters, greaterThan(4.0));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // Test S: A single multipath-style lateral spike doesn't snap the live
    // position off the road (e.g. into a building) while driving.
    // ─────────────────────────────────────────────────────────────────────────
    test('Test S: One-off lateral GPS spike while driving stays close to the '
        'real road instead of snapping onto the bad fix', () {
      const lonPerMeter = 1 / 111320.0;
      const latPerMeter = 1 / 110540.0;
      double? peakLateralOffsetM;

      // Driving straight at 40 km/h (11.1 m/s). On sample 5, a single
      // reflection (e.g. off a building) pushes the raw fix ~18m sideways
      // for one reading only, then GPS recovers on the next sample.
      for (int i = 0; i <= 10; i++) {
        final forwardMeters = i * 11.1;
        var lon = -122.4194;
        if (i == 5) lon += 18.0 * lonPerMeter;
        final clean = pipeline.process(
          makeSample(
            lat: 37.7749 + forwardMeters * latPerMeter,
            lon: lon,
            speedMps: 11.1,
            headingDegrees: 0.0,
            accuracy: 6.0,
            offsetSeconds: i,
          ),
        );
        final offset = (clean.longitude - (-122.4194)).abs() / lonPerMeter;
        if (peakLateralOffsetM == null || offset > peakLateralOffsetM) {
          peakLateralOffsetM = offset;
        }
      }

      // A typical single-lane road is ~3-3.5m wide; a two-way street is
      // rarely much over 10m kerb-to-kerb. Snapping the displayed position
      // anywhere near a building means staying well inside that.
      expect(peakLateralOffsetM, lessThan(10.0));
    });
  });
}

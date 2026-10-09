import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trips/data/route_codec.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

void main() {
  group('TripRank V2 — Chunk 2: Route Codec & Storage Tests', () {
    // ── Helper to generate realistic driving route points ─────────────────
    List<GpsPoint> generateSyntheticRoute(
      int count, {
      double startLat = 37.774929,
      double startLng = -122.419416,
    }) {
      final points = <GpsPoint>[];
      final baseTime = DateTime(2026, 9, 28, 10, 0, 0);

      double lat = startLat;
      double lng = startLng;
      double alt = 25.0;
      double spd = 12.5;
      double hdg = 45.0;

      for (int i = 0; i < count; i++) {
        // Approximate ~10m delta per second at ~36 km/h
        lat += 0.00009 * math.cos(hdg * math.pi / 180);
        lng += 0.00009 * math.sin(hdg * math.pi / 180);
        alt += (i % 20 == 0) ? 0.5 : -0.2;
        spd = 10.0 + (i % 15) * 0.8;
        hdg = (hdg + 0.5) % 360;

        points.add(
          GpsPoint(
            latitude: lat,
            longitude: lng,
            altitude: alt,
            speed: spd,
            heading: hdg,
            accuracy: 4.2,
            timestamp: baseTime.add(Duration(seconds: i)),
          ),
        );
      }
      return points;
    }

    // ── TEST A: Legacy JSON route decodes correctly ──────────────────────
    test('TEST A: Legacy JSON route decodes correctly', () {
      final points = generateSyntheticRoute(5);
      final legacyJson = jsonEncode(points.map((p) => p.toMap()).toList());

      final decoded = RouteCodecRegistry.decode(legacyJson, version: 1);
      expect(decoded.length, 5);
      expect(decoded.first.latitude, closeTo(points.first.latitude, 0.00001));
      expect(decoded.first.longitude, closeTo(points.first.longitude, 0.00001));
      expect(decoded.first.speed, closeTo(points.first.speed, 0.1));
      expect(decoded.first.heading, closeTo(points.first.heading, 1.0));
    });

    // ── TEST B: V2 compressed route decodes correctly ────────────────────
    test('TEST B: V2 compressed route decodes correctly', () {
      final points = generateSyntheticRoute(10);
      final encoded = RouteCodecRegistry.encode(points, version: 2);
      expect(encoded.contains('"v":2'), isTrue);
      expect(encoded.contains('"poly":'), isTrue);

      final decoded = RouteCodecRegistry.decode(encoded, version: 2);
      expect(decoded.length, 10);
      expect(decoded[0].latitude, closeTo(points[0].latitude, 0.0001));
      expect(decoded[0].longitude, closeTo(points[0].longitude, 0.0001));
      expect(decoded[0].speed, closeTo(points[0].speed, 0.2));
      expect(decoded[0].timestamp, points[0].timestamp);
    });

    // ── TEST C: New route encode -> decode roundtrip ─────────────────────
    test('TEST C: Route encode -> decode roundtrip preserves all points', () {
      final points = generateSyntheticRoute(50);
      final encoded = RouteCodecRegistry.encode(points);
      final decoded = RouteCodecRegistry.decode(encoded);

      expect(decoded.length, points.length);
      for (int i = 0; i < points.length; i++) {
        expect(decoded[i].latitude, closeTo(points[i].latitude, 0.00002));
        expect(decoded[i].longitude, closeTo(points[i].longitude, 0.00002));
        expect(decoded[i].speed, closeTo(points[i].speed, 0.2));
        expect(
          decoded[i].timestamp.millisecondsSinceEpoch,
          points[i].timestamp.millisecondsSinceEpoch,
        );
      }
    });

    // ── TEST D: Empty route ──────────────────────────────────────────────
    test('TEST D: Empty route encodes and decodes gracefully', () {
      final emptyEncoded = RouteCodecRegistry.encode([]);
      final emptyDecoded = RouteCodecRegistry.decode(emptyEncoded);
      expect(emptyDecoded, isEmpty);

      // Raw empty string & null
      expect(RouteCodecRegistry.decode(''), isEmpty);
      expect(RouteCodecRegistry.decode(null), isEmpty);
    });

    // ── TEST E: Single-point route ───────────────────────────────────────
    test('TEST E: Single-point route encodes and decodes safely', () {
      final singlePoint = [
        GpsPoint(
          latitude: 40.712776,
          longitude: -74.005974,
          altitude: 10.0,
          speed: 0.0,
          heading: 180.0,
          accuracy: 3.0,
          timestamp: DateTime(2026, 9, 28, 11, 0, 0),
        ),
      ];

      final encoded = RouteCodecRegistry.encode(singlePoint);
      final decoded = RouteCodecRegistry.decode(encoded);

      expect(decoded.length, 1);
      expect(decoded.first.latitude, closeTo(40.712776, 0.00002));
      expect(decoded.first.longitude, closeTo(-74.005974, 0.00002));
      expect(decoded.first.speed, closeTo(0.0, 0.1));
    });

    // ── TEST F: 10,000-point route benchmark & stress test ───────────────
    test('TEST F: 10,000-point route roundtrip & performance', () {
      final points = generateSyntheticRoute(10000);

      final encodeWatch = Stopwatch()..start();
      final encoded = RouteCodecRegistry.encode(points);
      encodeWatch.stop();

      final decodeWatch = Stopwatch()..start();
      final decoded = RouteCodecRegistry.decode(encoded);
      decodeWatch.stop();

      expect(decoded.length, 10000);
      expect(
        encodeWatch.elapsedMilliseconds,
        lessThan(2000),
        reason: '10,000 points encoding should finish in under 2 seconds',
      );
      expect(
        decodeWatch.elapsedMilliseconds,
        lessThan(2000),
        reason: '10,000 points decoding should finish in under 2 seconds',
      );
    });

    // ── TEST G: Negative coordinates ─────────────────────────────────────
    test('TEST G: Negative coordinates (Southern & Western hemispheres)', () {
      // Sydney, Australia (South, East)
      final sydneyPoints = [
        GpsPoint(
          latitude: -33.868820,
          longitude: 151.209296,
          altitude: 15.0,
          speed: 15.0,
          heading: 90.0,
          accuracy: 5.0,
          timestamp: DateTime.now(),
        ),
        GpsPoint(
          latitude: -33.869500,
          longitude: 151.210500,
          altitude: 16.0,
          speed: 16.0,
          heading: 95.0,
          accuracy: 4.0,
          timestamp: DateTime.now().add(const Duration(seconds: 1)),
        ),
      ];

      final encodedSydney = RouteCodecRegistry.encode(sydneyPoints);
      final decodedSydney = RouteCodecRegistry.decode(encodedSydney);

      expect(decodedSydney.length, 2);
      expect(decodedSydney[0].latitude, closeTo(-33.868820, 0.00002));
      expect(decodedSydney[0].longitude, closeTo(151.209296, 0.00002));
      expect(decodedSydney[1].latitude, closeTo(-33.869500, 0.00002));

      // Rio de Janeiro, Brazil (South, West - both negative)
      final rioPoints = [
        GpsPoint(
          latitude: -22.906847,
          longitude: -43.172896,
          altitude: 5.0,
          speed: 10.0,
          heading: 270.0,
          accuracy: 4.0,
          timestamp: DateTime.now(),
        ),
      ];

      final encodedRio = RouteCodecRegistry.encode(rioPoints);
      final decodedRio = RouteCodecRegistry.decode(encodedRio);
      expect(decodedRio.length, 1);
      expect(decodedRio[0].latitude, closeTo(-22.906847, 0.00002));
      expect(decodedRio[0].longitude, closeTo(-43.172896, 0.00002));
    });

    // ── TEST H: International coordinates near antimeridian (±180°) ──────
    test('TEST H: Coordinates near longitude ±180°', () {
      final fijiPoints = [
        GpsPoint(
          latitude: -16.5,
          longitude: 179.9,
          altitude: 0.0,
          speed: 20.0,
          heading: 90.0,
          accuracy: 5.0,
          timestamp: DateTime.now(),
        ),
        GpsPoint(
          latitude: -16.5,
          longitude: -179.9,
          altitude: 0.0,
          speed: 20.0,
          heading: 90.0,
          accuracy: 5.0,
          timestamp: DateTime.now().add(const Duration(seconds: 1)),
        ),
      ];

      final encoded = RouteCodecRegistry.encode(fijiPoints);
      final decoded = RouteCodecRegistry.decode(encoded);

      expect(decoded.length, 2);
      expect(decoded[0].longitude, closeTo(179.9, 0.00002));
      expect(decoded[1].longitude, closeTo(-179.9, 0.00002));
    });

    // ── STEP 15 & 16: Size and Precision Benchmarks ──────────────────────
    test('STEP 15 & 16: Size compression and coordinate precision benchmarks', () {
      final sizes = [100, 1000, 5000, 10000];

      for (final n in sizes) {
        final points = generateSyntheticRoute(n);

        // Legacy JSON
        final legacyWatch = Stopwatch()..start();
        final legacyJson = jsonEncode(points.map((p) => p.toMap()).toList());
        legacyWatch.stop();

        // V2 Compressed
        final compWatch = Stopwatch()..start();
        final compressed = RouteCodecRegistry.encode(points, version: 2);
        compWatch.stop();

        final legacyBytes = utf8.encode(legacyJson).length;
        final compBytes = utf8.encode(compressed).length;
        final ratio = ((legacyBytes - compBytes) / legacyBytes) * 100;

        final decodeWatch = Stopwatch()..start();
        final decoded = RouteCodecRegistry.decode(compressed);
        decodeWatch.stop();

        // Calculate max coordinate error in meters
        double maxErrorMeters = 0.0;
        for (int i = 0; i < points.length; i++) {
          final latDiff = (points[i].latitude - decoded[i].latitude).abs();
          final lngDiff = (points[i].longitude - decoded[i].longitude).abs();
          // ~111,000 meters per degree latitude
          final errorMeters = math.sqrt(
            math.pow(latDiff * 111000, 2) +
                math.pow(
                  lngDiff *
                      111000 *
                      math.cos(points[i].latitude * math.pi / 180),
                  2,
                ),
          );
          if (errorMeters > maxErrorMeters) {
            maxErrorMeters = errorMeters;
          }
        }

        // Print benchmark entry
        // ignore: avoid_print
        print(
          '[Benchmark $n pts] Legacy: $legacyBytes B | Compressed: $compBytes B | Reduction: ${ratio.toStringAsFixed(1)}% | Max Pos Error: ${maxErrorMeters.toStringAsFixed(3)}m | Enc: ${compWatch.elapsedMilliseconds}ms | Dec: ${decodeWatch.elapsedMilliseconds}ms',
        );

        // Confirm significant compression (>70%) and sub-meter to ~1m precision
        expect(ratio, greaterThan(70.0));
        expect(
          maxErrorMeters,
          lessThan(1.5),
          reason: 'Precision must remain ~1m class for 5-decimal polyline',
        );
      }
    });

    // ── STEP 18: SQLite Database Migration Simulation (Schema v3 -> v4) ──
    test('STEP 18: Incremental SQLite Migration Simulation (v3 -> v4)', () {
      // 1. Prepare v3 row (representing existing production trip in SQLite)
      final legacyPoints = generateSyntheticRoute(50);
      final legacyJson = jsonEncode(
        legacyPoints.map((p) => p.toMap()).toList(),
      );

      final legacyV3Row = <String, dynamic>{
        'id': 'legacy-trip-001',
        'name': 'Legacy Personal Trip',
        'startTime': 1727500000000,
        'endTime': 1727503600000,
        'status': TripStatus.completed.index,
        'route': legacyJson,
        'events': '[]',
        'analytics': null,
        'startAddress': '123 Market St',
        'endAddress': '456 Mission St',
        'notes': 'Great drive',
        'category': 'personal',
        'purpose': null,
      };

      final legacyBizV3Row = <String, dynamic>{
        'id': 'legacy-biz-002',
        'name': 'Client Consultation',
        'startTime': 1727510000000,
        'endTime': 1727517200000,
        'status': TripStatus.completed.index,
        'route': legacyJson,
        'events': '[]',
        'analytics': null,
        'startAddress': 'Office',
        'endAddress': 'Client HQ',
        'notes': 'Deductible',
        'category': 'business',
        'purpose': 'Consulting',
      };

      // 2. Simulate incremental onUpgrade to Version 4:
      // Adds routeCompressionVersion (default 1), vehicleId (null), syncStatus ('LOCAL_SAVED'), schemaVersion (1)
      Map<String, dynamic> migrateV3ToV4(Map<String, dynamic> v3Row) {
        final row = Map<String, dynamic>.from(v3Row);
        row['routeCompressionVersion'] = 1;
        row['vehicleId'] = null;
        row['syncStatus'] = 'LOCAL_SAVED';
        row['schemaVersion'] = 1;
        return row;
      }

      final migratedLegacyRow = migrateV3ToV4(legacyV3Row);
      final migratedBizRow = migrateV3ToV4(legacyBizV3Row);

      // Verify legacy personal trip deserializes correctly via Trip.fromMap
      final parsedLegacyTrip = Trip.fromMap(migratedLegacyRow);
      expect(parsedLegacyTrip.id, 'legacy-trip-001');
      expect(parsedLegacyTrip.route.length, 50);
      expect(
        parsedLegacyTrip.route.first.latitude,
        closeTo(legacyPoints.first.latitude, 0.0001),
      );
      expect(parsedLegacyTrip.category, 'personal');
      expect(parsedLegacyTrip.routeCompressionVersion, 1);
      expect(parsedLegacyTrip.syncStatus, 'LOCAL_SAVED');
      expect(parsedLegacyTrip.schemaVersion, 1);

      // Verify business trip metadata preserved
      final parsedBizTrip = Trip.fromMap(migratedBizRow);
      expect(parsedBizTrip.category, 'business');
      expect(parsedBizTrip.purpose, 'Consulting');
      expect(parsedBizTrip.isBusiness, isTrue);

      // 3. New V2 trip write and readback
      final v2Points = generateSyntheticRoute(100);
      final newV2Trip = Trip(
        id: 'new-v2-trip-003',
        name: 'New Compressed V2 Drive',
        startTime: DateTime.now(),
        endTime: DateTime.now().add(const Duration(minutes: 30)),
        status: TripStatus.completed,
        route: v2Points,
        events: const [],
        category: 'business',
        purpose: 'Site Inspection',
        routeCompressionVersion: 2,
        vehicleId: 'veh_model_s',
        syncStatus: 'LOCAL_SAVED',
        schemaVersion: 2,
      );

      final v4LocalMap = newV2Trip.toLocalMap();
      expect(v4LocalMap['routeCompressionVersion'], 2);
      expect(v4LocalMap['vehicleId'], 'veh_model_s');
      expect(v4LocalMap['syncStatus'], 'LOCAL_SAVED');
      expect(v4LocalMap['schemaVersion'], 2);
      expect((v4LocalMap['route'] as String).contains('"poly":'), isTrue);

      // Read back via Trip.fromMap
      final parsedV2Trip = Trip.fromMap(v4LocalMap);
      expect(parsedV2Trip.route.length, 100);
      expect(
        parsedV2Trip.route.first.latitude,
        closeTo(v2Points.first.latitude, 0.0001),
      );
      expect(parsedV2Trip.routeCompressionVersion, 2);

      // Verify cloud compatibility map (Step 19)
      final cloudMap = newV2Trip.toCloudMap();
      final cloudRoute = jsonDecode(cloudMap['route'] as String) as List;
      expect(cloudRoute.length, 100);
      expect(
        cloudRoute.first['latitude'],
        closeTo(v2Points.first.latitude, 0.0001),
      );

      // Verify Trip Summary optimization (Step 11)
      final summaryTrip = Trip.fromMap(v4LocalMap, includeRoute: false);
      expect(summaryTrip.route, isEmpty);
      expect(summaryTrip.name, 'New Compressed V2 Drive');
    });
  });
}

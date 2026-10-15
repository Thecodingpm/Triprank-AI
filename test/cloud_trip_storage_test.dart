import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/data/cloud_trip_metadata_dto.dart';
import 'package:trip_pulse_ai/features/trips/data/cloud_trip_sync_service.dart';
import 'package:trip_pulse_ai/features/trips/data/route_codec.dart';

/// In-memory mock adapter simulating Firebase Storage and Cloud Firestore.
class InMemoryCloudTripStorageAdapter implements CloudTripStorageAdapter {
  final Map<String, Uint8List> storageFiles = {};
  final Map<String, Map<String, dynamic>> firestoreDocs = {};

  bool failRouteUpload = false;
  bool failMetadataWrite = false;
  int routeUploadCount = 0;
  int routeDownloadCount = 0;
  int metadataWriteCount = 0;
  int metadataReadCount = 0;
  int routeDeleteCount = 0;
  int metadataDeleteCount = 0;

  String _docKey(String userId, String tripId) => '$userId/$tripId';

  @override
  Future<void> uploadRouteData({
    required String path,
    required Uint8List data,
    required String contentType,
    required Map<String, String> metadata,
  }) async {
    if (failRouteUpload) {
      throw Exception('Simulated Firebase Storage network failure');
    }
    routeUploadCount++;
    storageFiles[path] = data;
  }

  @override
  Future<Uint8List?> downloadRouteData({
    required String path,
    required int maxSizeBytes,
  }) async {
    routeDownloadCount++;
    return storageFiles[path];
  }

  @override
  Future<void> deleteRouteData({required String path}) async {
    routeDeleteCount++;
    storageFiles.remove(path);
  }

  @override
  Future<void> writeTripMetadata({
    required String userId,
    required String tripId,
    required Map<String, dynamic> data,
  }) async {
    if (failMetadataWrite) {
      throw Exception('Simulated Cloud Firestore write error');
    }
    metadataWriteCount++;
    firestoreDocs[_docKey(userId, tripId)] = Map<String, dynamic>.from(data);
  }

  @override
  Future<void> deleteTripMetadata({
    required String userId,
    required String tripId,
  }) async {
    metadataDeleteCount++;
    firestoreDocs.remove(_docKey(userId, tripId));
  }

  @override
  Future<Map<String, dynamic>?> getTripMetadata({
    required String userId,
    required String tripId,
  }) async {
    metadataReadCount++;
    return firestoreDocs[_docKey(userId, tripId)];
  }

  @override
  Future<List<Map<String, dynamic>>> getTripMetadataList({
    required String userId,
    int? limit,
  }) async {
    metadataReadCount++;
    final prefix = '$userId/';
    final matching = firestoreDocs.entries
        .where((e) => e.key.startsWith(prefix))
        .map((e) => e.value)
        .toList();
    if (limit != null && matching.length > limit) {
      return matching.sublist(0, limit);
    }
    return matching;
  }
}

List<GpsPoint> _generateRoute(
  int count, {
  double startLat = 37.7749,
  double startLng = -122.4194,
}) {
  final baseTime = DateTime(2026, 9, 28, 10, 0, 0);
  return List.generate(count, (i) {
    return GpsPoint(
      latitude: startLat + (i * 0.0001),
      longitude: startLng + (i * 0.0001),
      altitude: 15.0 + (i % 10),
      speed: 12.5 + (i % 5),
      heading: (i * 2.0) % 360,
      accuracy: 4.0,
      timestamp: baseTime.add(Duration(seconds: i)),
    );
  });
}

Trip _createSampleTrip({
  required String id,
  required int pointCount,
  String category = 'personal',
  String? purpose,
}) {
  final route = _generateRoute(pointCount);
  return Trip(
    id: id,
    name: 'Test Drive $id',
    startTime: route.first.timestamp,
    endTime: route.last.timestamp,
    status: TripStatus.completed,
    route: route,
    events: [
      DrivingEvent(
        id: 'evt_$id',
        type: DrivingEventType.harshBraking,
        timestamp: route.first.timestamp.add(const Duration(seconds: 10)),
        intensity: 0.65,
        latitude: route.first.latitude,
        longitude: route.first.longitude,
      ),
    ],
    analytics: TripAnalytics(
      totalDistanceKm: (pointCount * 11.1) / 1000.0,
      totalDuration: Duration(seconds: pointCount),
      maxSpeedKmh: 65.0,
      avgSpeedKmh: 42.0,
      overallScore: 92.5,
      brakingScore: 90.0,
      accelerationScore: 95.0,
      corneringScore: 92.0,
      speedScore: 94.0,
      focusScore: 98.0,
      smoothnessScore: 90.0,
      stabilityScore: 90.0,
      harshBrakingCount: 1,
      harshAccelerationCount: 0,
      sharpTurnCount: 0,
      suddenStopCount: 0,
      highGForceCount: 0,
      speedingCount: 0,
      phoneUsageCount: 0,
      fuelEfficiencyEstimate: 7.2,
      grade: 'A',
    ),
    category: category,
    purpose: purpose,
    routeCompressionVersion: 2,
    syncStatus: 'LOCAL_SAVED',
    schemaVersion: 2,
  );
}

void main() {
  const testUserId = 'user_abc_123';

  late InMemoryCloudTripStorageAdapter adapter;
  late CloudTripSyncService syncService;

  setUp(() {
    adapter = InMemoryCloudTripStorageAdapter();
    syncService = CloudTripSyncService(
      adapter: adapter,
      currentUserIdProvider: () => testUserId,
    );
  });

  group('TripRank V2 — Chunk 3: Cloud Trip Storage Separation Tests', () {
    test(
      'TEST A: V2 trip uploads route to Storage then metadata to Firestore',
      () async {
        final trip = _createSampleTrip(id: 'trip_001', pointCount: 150);

        final result = await syncService.uploadTrip(trip: trip);

        expect(result.isSuccess, isTrue);
        expect(result.status, equals(CloudSyncResultStatus.success));

        final expectedStoragePath =
            'users/$testUserId/trips/trip_001/route.polyline';
        expect(result.routeStoragePath, equals(expectedStoragePath));

        // 1. Verify Storage contains the compressed route
        expect(adapter.storageFiles.containsKey(expectedStoragePath), isTrue);
        final storedBytes = adapter.storageFiles[expectedStoragePath]!;
        final decodedRouteString = utf8.decode(storedBytes);
        final decodedRoute = RouteCodecRegistry.decode(decodedRouteString);
        expect(decodedRoute.length, equals(150));

        // 2. Verify Firestore contains only lightweight metadata
        final docKey = '$testUserId/trip_001';
        expect(adapter.firestoreDocs.containsKey(docKey), isTrue);
        final metadataDoc = adapter.firestoreDocs[docKey]!;
        expect(metadataDoc['id'], equals('trip_001'));
        expect(metadataDoc['routeStoragePath'], equals(expectedStoragePath));
        expect(metadataDoc['routeFormatVersion'], equals(2));
        // CRITICAL: Firestore must NOT contain raw routePoints array
        expect(metadataDoc.containsKey('routePoints'), isFalse);
      },
    );

    test(
      'TEST B: Route upload failure does not mark trip synced and writes no metadata',
      () async {
        adapter.failRouteUpload = true;
        final trip = _createSampleTrip(id: 'trip_002', pointCount: 50);

        final result = await syncService.uploadTrip(trip: trip);

        expect(result.isSuccess, isFalse);
        expect(result.status, equals(CloudSyncResultStatus.routeUploadFailed));
        // Verify Firestore metadata write was aborted
        expect(adapter.firestoreDocs.isEmpty, isTrue);
        expect(adapter.metadataWriteCount, equals(0));
      },
    );

    test(
      'TEST C: Metadata failure preserves uploaded route in Storage for future retry',
      () async {
        adapter.failMetadataWrite = true;
        final trip = _createSampleTrip(id: 'trip_003', pointCount: 80);

        final result = await syncService.uploadTrip(trip: trip);

        expect(result.isSuccess, isFalse);
        expect(
          result.status,
          equals(CloudSyncResultStatus.metadataWriteFailed),
        );

        // Verify route was uploaded and preserved in Storage
        final expectedPath = 'users/$testUserId/trips/trip_003/route.polyline';
        expect(adapter.storageFiles.containsKey(expectedPath), isTrue);
        expect(adapter.routeUploadCount, equals(1));
      },
    );

    test(
      'TEST D: Retry is idempotent and does not create duplicate entries',
      () async {
        final trip = _createSampleTrip(id: 'trip_004', pointCount: 120);

        // First upload
        final result1 = await syncService.uploadTrip(trip: trip);
        expect(result1.isSuccess, isTrue);

        // Immediate retry / duplicate sync
        final result2 = await syncService.uploadTrip(trip: trip);
        expect(result2.isSuccess, isTrue);

        // Verify still only 1 file in storage and 1 doc in firestore
        expect(adapter.storageFiles.length, equals(1));
        expect(adapter.firestoreDocs.length, equals(1));
      },
    );

    test(
      'TEST E: Legacy cloud trip still loads from embedded routePoints in Firestore',
      () async {
        final legacyPoints = _generateRoute(25);
        final legacyJson = jsonEncode(
          legacyPoints.map((p) => p.toMap()).toList(),
        );

        final legacyFirestoreData = {
          'id': 'legacy_trip_999',
          'userId': testUserId,
          'startTime': DateTime(2025, 6, 1).millisecondsSinceEpoch,
          'status': 'completed',
          'distance': 1500.0,
          'routePoints': legacyJson, // embedded legacy route
          'schemaVersion': 1,
        };

        adapter.firestoreDocs['$testUserId/legacy_trip_999'] =
            legacyFirestoreData;

        final cloudDto = await syncService.fetchTripMetadata('legacy_trip_999');
        expect(cloudDto, isNotNull);
        expect(cloudDto!.routeStoragePath, isNull);
        expect(cloudDto.legacyRoutePayload, isNotNull);

        // Decode legacy embedded route
        final points = RouteCodecRegistry.decode(cloudDto.legacyRoutePayload!);
        expect(points.length, equals(25));
        expect(points.first.latitude, closeTo(37.7749, 0.0001));
      },
    );

    test(
      'TEST F: V2 cloud trip loads metadata and resolves route from routeStoragePath',
      () async {
        final trip = _createSampleTrip(id: 'trip_005', pointCount: 200);
        await syncService.uploadTrip(trip: trip);

        final cloudDto = await syncService.fetchTripMetadata('trip_005');
        expect(cloudDto, isNotNull);
        expect(cloudDto!.routeStoragePath, isNotNull);

        final downloadedPoints = await syncService.downloadRoute(
          cloudDto.routeStoragePath!,
        );
        expect(downloadedPoints.length, equals(200));
        expect(
          downloadedPoints[100].speed,
          closeTo(trip.route[100].speed, 0.01),
        );
      },
    );

    test(
      'TEST G: Trip History loads metadata list without downloading routes from Storage',
      () async {
        // Seed 5 trips
        for (int i = 1; i <= 5; i++) {
          final trip = _createSampleTrip(id: 'bulk_trip_$i', pointCount: 100);
          await syncService.uploadTrip(trip: trip);
        }

        adapter.routeDownloadCount = 0;

        // Simulate Trip History query
        final historyList = await syncService.fetchTripMetadataList(limit: 20);

        expect(historyList.length, equals(5));
        // CRITICAL: zero route downloads occurred during history list fetch!
        expect(adapter.routeDownloadCount, equals(0));
      },
    );

    test(
      'TEST H: Lazy loading only downloads route when needed (details/replay)',
      () async {
        final trip = _createSampleTrip(id: 'lazy_trip_01', pointCount: 300);
        await syncService.uploadTrip(trip: trip);

        adapter.routeDownloadCount = 0;

        // Fetch metadata only
        final metadata = await syncService.fetchTripMetadata('lazy_trip_01');
        expect(metadata, isNotNull);
        expect(adapter.routeDownloadCount, equals(0));

        // User opens Details / Replay -> trigger download
        final route = await syncService.downloadRoute(
          metadata!.routeStoragePath!,
        );
        expect(route.length, equals(300));
        expect(adapter.routeDownloadCount, equals(1));
      },
    );

    test(
      'TEST I: Delete removes Firestore metadata and Storage object safely',
      () async {
        final trip = _createSampleTrip(id: 'delete_me', pointCount: 60);
        await syncService.uploadTrip(trip: trip);

        final expectedStoragePath =
            'users/$testUserId/trips/delete_me/route.polyline';
        expect(adapter.storageFiles.containsKey(expectedStoragePath), isTrue);
        expect(
          adapter.firestoreDocs.containsKey('$testUserId/delete_me'),
          isTrue,
        );

        await syncService.deleteTripFromCloud('delete_me');

        expect(adapter.storageFiles.containsKey(expectedStoragePath), isFalse);
        expect(
          adapter.firestoreDocs.containsKey('$testUserId/delete_me'),
          isFalse,
        );

        // Repeat delete (idempotent / already deleted) should not throw
        await syncService.deleteTripFromCloud('delete_me');
      },
    );

    test(
      'TEST J & STEP 19: 10,000-point trip roundtrip and cloud separation',
      () async {
        final largeTrip = _createSampleTrip(
          id: 'heavy_trip_10k',
          pointCount: 10000,
        );

        final uploadResult = await syncService.uploadTrip(trip: largeTrip);
        expect(uploadResult.isSuccess, isTrue);

        final storagePath = uploadResult.routeStoragePath!;
        final storageBytes = adapter.storageFiles[storagePath]!;

        // Download and decode route
        final downloadedRoute = await syncService.downloadRoute(storagePath);
        expect(downloadedRoute.length, equals(10000));

        // Precision check across first, middle, and last points
        expect(
          downloadedRoute.first.latitude,
          closeTo(largeTrip.route.first.latitude, 0.0001),
        );
        expect(
          downloadedRoute[5000].latitude,
          closeTo(largeTrip.route[5000].latitude, 0.0001),
        );
        expect(
          downloadedRoute.last.latitude,
          closeTo(largeTrip.route.last.latitude, 0.0001),
        );

        // Check speed and timestamp retention
        expect(
          downloadedRoute[5000].speed,
          closeTo(largeTrip.route[5000].speed, 0.01),
        );
        expect(
          downloadedRoute[5000].timestamp
              .difference(largeTrip.route[5000].timestamp)
              .inMilliseconds
              .abs(),
          lessThanOrEqualTo(1000),
        );

        // ignore: avoid_print
        print(
          '[Chunk 3 Benchmark] 10k Route in Firebase Storage: ${storageBytes.length} bytes (${(storageBytes.length / 1024).toStringAsFixed(1)} KB)',
        );
      },
    );

    test(
      'STEP 20: Firestore metadata size benchmark remains well under 5-10 KB',
      () async {
        // Create a trip with full events and analytics
        final trip = _createSampleTrip(id: 'meta_size_test', pointCount: 500);
        final dto = CloudTripMetadataDto.fromTrip(
          trip: trip,
          userId: testUserId,
          routeStoragePath:
              'users/$testUserId/trips/meta_size_test/route.polyline',
        );

        final firestoreMap = dto.toFirestore();
        final serializedJson = jsonEncode(firestoreMap);
        final sizeBytes = utf8.encode(serializedJson).length;

        // ignore: avoid_print
        print(
          '[Chunk 3 Benchmark] Firestore Trip Metadata Document Size: $sizeBytes bytes (${(sizeBytes / 1024).toStringAsFixed(2)} KB)',
        );

        // MUST be strictly less than 10 KB (target 1-5 KB)
        expect(sizeBytes, lessThan(10 * 1024));
        expect(sizeBytes, lessThan(5 * 1024));
      },
    );
  });
}

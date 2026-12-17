import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/data/cloud_trip_metadata_dto.dart';
import 'package:trip_pulse_ai/features/trips/data/route_codec.dart';
import 'package:trip_pulse_ai/features/trips/data/s3_cloud_trip_storage_adapter.dart';

/// Route bytes currently live in S3 (Firebase Storage's free quota is
/// exhausted). Trip metadata stays on Firestore either way. Flip this back
/// to false once Firebase Storage is viable again — no other code needs to
/// change.
const bool routeStorageOnS3 = true;

/// Result status for trip cloud synchronization.
enum CloudSyncResultStatus {
  success,
  unauthenticated,
  routeUploadFailed,
  metadataWriteFailed,
  failed,
}

class CloudSyncResult {
  final CloudSyncResultStatus status;
  final String? routeStoragePath;
  final String? errorMessage;

  const CloudSyncResult({
    required this.status,
    this.routeStoragePath,
    this.errorMessage,
  });

  bool get isSuccess => status == CloudSyncResultStatus.success;
}

/// Abstract storage adapter allowing clean unit testing and dependency injection
/// without coupling business logic to Firebase platform channels.
abstract class CloudTripStorageAdapter {
  Future<void> uploadRouteData({
    required String path,
    required Uint8List data,
    required String contentType,
    required Map<String, String> metadata,
  });

  Future<Uint8List?> downloadRouteData({
    required String path,
    required int maxSizeBytes,
  });

  Future<void> deleteRouteData({required String path});

  Future<void> writeTripMetadata({
    required String userId,
    required String tripId,
    required Map<String, dynamic> data,
  });

  Future<void> deleteTripMetadata({
    required String userId,
    required String tripId,
  });

  Future<Map<String, dynamic>?> getTripMetadata({
    required String userId,
    required String tripId,
  });

  Future<List<Map<String, dynamic>>> getTripMetadataList({
    required String userId,
    int? limit,
  });
}

/// Production implementation using official Firebase Storage & Cloud Firestore SDKs.
class FirebaseCloudTripStorageAdapter implements CloudTripStorageAdapter {
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  FirebaseCloudTripStorageAdapter({
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance;

  @override
  Future<void> uploadRouteData({
    required String path,
    required Uint8List data,
    required String contentType,
    required Map<String, String> metadata,
  }) async {
    final settable = SettableMetadata(
      contentType: contentType,
      customMetadata: metadata,
    );
    try {
      final ref = _storage.ref(path);
      await ref.putData(data, settable);
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found' ||
          e.message?.contains('bucket') == true) {
        // Fallback: Try with .appspot.com bucket if .firebasestorage.app returned object-not-found
        try {
          final fallbackStorage = FirebaseStorage.instanceFor(
            bucket: 'gs://triprank-46696.appspot.com',
          );
          final ref2 = fallbackStorage.ref(path);
          await ref2.putData(data, settable);
          return;
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<Uint8List?> downloadRouteData({
    required String path,
    required int maxSizeBytes,
  }) async {
    try {
      final ref = _storage.ref(path);
      return await ref.getData(maxSizeBytes);
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found') {
        try {
          final fallbackStorage = FirebaseStorage.instanceFor(
            bucket: 'gs://triprank-46696.appspot.com',
          );
          return await fallbackStorage.ref(path).getData(maxSizeBytes);
        } catch (_) {}
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> deleteRouteData({required String path}) async {
    try {
      await _storage.ref(path).delete();
    } catch (_) {
      // Graceful ignore if already deleted
    }
  }

  @override
  Future<void> writeTripMetadata({
    required String userId,
    required String tripId,
    required Map<String, dynamic> data,
  }) async {
    await _firestore
        .collection('users')
        .doc(userId)
        .collection('trips')
        .doc(tripId)
        .set(data, SetOptions(merge: true));
  }

  @override
  Future<void> deleteTripMetadata({
    required String userId,
    required String tripId,
  }) async {
    await _firestore
        .collection('users')
        .doc(userId)
        .collection('trips')
        .doc(tripId)
        .delete();
  }

  @override
  Future<Map<String, dynamic>?> getTripMetadata({
    required String userId,
    required String tripId,
  }) async {
    final doc = await _firestore
        .collection('users')
        .doc(userId)
        .collection('trips')
        .doc(tripId)
        .get();
    return doc.data();
  }

  @override
  Future<List<Map<String, dynamic>>> getTripMetadataList({
    required String userId,
    int? limit,
  }) async {
    Query<Map<String, dynamic>> query = _firestore
        .collection('users')
        .doc(userId)
        .collection('trips')
        .orderBy('startTime', descending: true);

    if (limit != null) {
      query = query.limit(limit);
    }

    final snapshot = await query.get();
    return snapshot.docs.map((d) => {...d.data(), 'id': d.id}).toList();
  }
}

/// Service managing separated cloud storage for trips:
/// - Firestore: Lightweight metadata documents (`users/{uid}/trips/{tripId}`)
/// - Firebase Storage: Compressed route polyline files (`users/{uid}/trips/{tripId}/route.polyline`)
class CloudTripSyncService {
  final CloudTripStorageAdapter _adapter;
  final String? Function()? _currentUserIdProvider;

  CloudTripSyncService({
    CloudTripStorageAdapter? adapter,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
    FirebaseAuth? auth,
    String? Function()? currentUserIdProvider,
  }) : _adapter =
           adapter ??
           (routeStorageOnS3
               ? S3CloudTripStorageAdapter(
                   metadataDelegate: FirebaseCloudTripStorageAdapter(
                     firestore: firestore,
                     storage: storage,
                   ),
                 )
               : FirebaseCloudTripStorageAdapter(
                   firestore: firestore,
                   storage: storage,
                 )),
       _currentUserIdProvider =
           currentUserIdProvider ??
           (() => (auth ?? FirebaseAuth.instance).currentUser?.uid);

  String? get currentUserId => _currentUserIdProvider?.call();

  CloudTripSyncService scopedTo(String? ownerId) => CloudTripSyncService(
    adapter: _adapter,
    currentUserIdProvider: () => currentUserId == ownerId ? ownerId : null,
  );

  /// Builds the deterministic Firebase Storage path for a trip's route.
  static String buildRouteStoragePath(String userId, String tripId) {
    return 'users/$userId/trips/$tripId/route.polyline';
  }

  /// Uploads a trip to the cloud following the safe two-phase commit flow:
  /// 1. Upload compressed route to Firebase Storage
  /// 2. Write lightweight metadata document to Cloud Firestore
  ///
  /// Safe, idempotent, and never stores raw route arrays in Firestore.
  Future<CloudSyncResult> uploadTrip({
    required Trip trip,
    String? compressedRoutePayload,
  }) async {
    final uid = currentUserId;
    if (uid == null) {
      _log('cloud_route_upload_failed', {
        'reason': 'unauthenticated',
        'tripId': trip.id,
      });
      return const CloudSyncResult(
        status: CloudSyncResultStatus.unauthenticated,
        errorMessage: 'User is not authenticated',
      );
    }

    final storagePath = buildRouteStoragePath(uid, trip.id);

    // 1. Obtain compressed route payload
    final routeString =
        compressedRoutePayload ??
        RouteCodecRegistry.encode(trip.route, version: 2);

    // 2. Upload route to Firebase Storage
    _log('cloud_route_upload_started', {
      'tripId': trip.id,
      'path': storagePath,
    });
    try {
      final routeBytes = utf8.encode(routeString);
      await _adapter.uploadRouteData(
        path: storagePath,
        data: Uint8List.fromList(routeBytes),
        contentType: 'text/plain; charset=utf-8',
        metadata: {
          'tripId': trip.id,
          'routeFormatVersion': '2',
          'schemaVersion': '2',
          'uploadedAt': DateTime.now().toIso8601String(),
        },
      );
      _log('cloud_route_upload_success', {
        'tripId': trip.id,
        'bytes': routeBytes.length,
      });
    } catch (e, stack) {
      _log('cloud_route_upload_failed', {
        'tripId': trip.id,
        'error': e.toString(),
        'stack': stack.toString(),
      });
      return CloudSyncResult(
        status: CloudSyncResultStatus.routeUploadFailed,
        errorMessage: 'Route storage upload failed: $e',
      );
    }

    // 3. Write Firestore metadata document (points to routeStoragePath)
    try {
      final dto = CloudTripMetadataDto.fromTrip(
        trip: trip,
        userId: uid,
        routeStoragePath: storagePath,
      );

      final firestoreData = dto.toFirestore();

      await _adapter.writeTripMetadata(
        userId: uid,
        tripId: trip.id,
        data: firestoreData,
      );

      _log('cloud_trip_sync_success', {'tripId': trip.id, 'path': storagePath});
      return CloudSyncResult(
        status: CloudSyncResultStatus.success,
        routeStoragePath: storagePath,
      );
    } catch (e, stack) {
      _log('cloud_metadata_write_failed', {
        'tripId': trip.id,
        'error': e.toString(),
        'stack': stack.toString(),
      });
      return CloudSyncResult(
        status: CloudSyncResultStatus.metadataWriteFailed,
        routeStoragePath: storagePath,
        errorMessage: 'Route sync failed: $e',
      );
    }
  }

  /// Lazily downloads and decodes a route from Firebase Storage on demand.
  ///
  /// Returns empty list gracefully if download fails or device is offline.
  Future<List<GpsPoint>> downloadRoute(String routeStoragePath) async {
    try {
      final data = await _adapter.downloadRouteData(
        path: routeStoragePath,
        maxSizeBytes: 5 * 1024 * 1024, // 5MB limit
      );
      if (data == null || data.isEmpty) {
        return const [];
      }
      final routeString = utf8.decode(data);
      return RouteCodecRegistry.decode(routeString);
    } catch (e) {
      _log('cloud_route_download_failed', {
        'path': routeStoragePath,
        'error': e.toString(),
      });
      return const [];
    }
  }

  /// Deletes both Firestore metadata document and Firebase Storage route file.
  ///
  /// Fully idempotent and resilient to partial missing objects.
  Future<void> deleteTripFromCloud(String tripId) async {
    final uid = currentUserId;
    if (uid == null) return;

    try {
      await _adapter.deleteTripMetadata(userId: uid, tripId: tripId);
    } catch (e) {
      debugPrint('Cloud delete metadata notice: $e');
    }

    final storagePath = buildRouteStoragePath(uid, tripId);
    try {
      await _adapter.deleteRouteData(path: storagePath);
    } catch (e) {
      debugPrint('Cloud delete storage notice: $e');
    }
  }

  /// Fetches metadata-only list of all user trips from Firestore.
  ///
  /// Does NOT download route files from Storage, maintaining fast response times
  /// and low bandwidth consumption.
  Future<List<CloudTripMetadataDto>> fetchTripMetadataList({int? limit}) async {
    final uid = currentUserId;
    if (uid == null) return const [];

    try {
      final list = await _adapter.getTripMetadataList(
        userId: uid,
        limit: limit,
      );
      return list
          .map(
            (data) => CloudTripMetadataDto.fromFirestore(
              data,
              data['id'] as String? ?? '',
            ),
          )
          .toList();
    } catch (e) {
      debugPrint('Error fetching cloud trip metadata list: $e');
      rethrow;
    }
  }

  /// Fetches a single trip's metadata from Firestore.
  Future<CloudTripMetadataDto?> fetchTripMetadata(String tripId) async {
    final uid = currentUserId;
    if (uid == null) return null;

    try {
      final data = await _adapter.getTripMetadata(userId: uid, tripId: tripId);
      if (data == null) return null;
      return CloudTripMetadataDto.fromFirestore(data, tripId);
    } catch (e) {
      debugPrint('Error fetching single cloud trip metadata: $e');
      return null;
    }
  }

  /// Structured logging helper for cloud sync telemetry.
  void _log(String eventName, Map<String, dynamic> params) {
    debugPrint('[CloudTripSync] $eventName: ${jsonEncode(params)}');
  }
}

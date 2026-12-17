import 'dart:convert';
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:trip_pulse_ai/features/trips/data/cloud_trip_sync_service.dart';

final RegExp _tripIdPattern = RegExp(
  r'^users/[^/]+/trips/([^/]+)/route\.polyline$',
);

/// Extracts the trip id from a `users/{uid}/trips/{tripId}/route.polyline`
/// storage path (the only shape [CloudTripSyncService.buildRouteStoragePath]
/// produces). The uid itself is deliberately discarded here — the server
/// derives it from the caller's auth token instead of trusting the path.
String tripIdFromRouteStoragePath(String path) {
  final match = _tripIdPattern.firstMatch(path);
  if (match == null) {
    throw ArgumentError('Unexpected route storage path: $path');
  }
  return match.group(1)!;
}

/// Signs upload/download/delete URLs for trip routes. This is a standalone
/// AWS Lambda (not a Firebase Cloud Function) specifically so this never
/// depends on Firebase's paid plan — it verifies the caller's Firebase Auth
/// ID token directly against Google's public keys, with no Firebase service
/// account or billing involved. See aws-lambda/trip-route-storage/.
const String _signerEndpoint =
    'https://bjlt3lfywtephkwynhfdand7tm0dbldq.lambda-url.ap-southeast-2.on.aws/';

/// Route bytes live in S3 (Firebase Storage's free quota is exhausted). The
/// phone never holds AWS credentials: the signer above hands back a
/// short-lived upload/download/delete URL scoped to the caller's own uid
/// (taken from their Firebase Auth token, never trusted from the client),
/// and this adapter does a plain HTTP PUT/GET/DELETE straight to S3 with it.
///
/// Trip metadata (Firestore) is untouched — delegated to [_metadataDelegate]
/// so only the route bytes move, not the rest of the sync pipeline.
class S3CloudTripStorageAdapter implements CloudTripStorageAdapter {
  final FirebaseAuth _auth;
  final http.Client _client;
  final Uri _signerUri;
  final CloudTripStorageAdapter _metadataDelegate;

  S3CloudTripStorageAdapter({
    FirebaseAuth? auth,
    http.Client? client,
    Uri? signerUri,
    CloudTripStorageAdapter? metadataDelegate,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _client = client ?? http.Client(),
       _signerUri = signerUri ?? Uri.parse(_signerEndpoint),
       _metadataDelegate =
           metadataDelegate ?? FirebaseCloudTripStorageAdapter();

  Future<Map<String, dynamic>> _call(String action, String tripId) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in.');
    final token = await user.getIdToken();
    final response = await _client.post(
      _signerUri,
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode({'action': action, 'tripId': tripId}),
    );
    if (response.statusCode != 200) {
      throw Exception('Route signer failed: ${response.statusCode}');
    }
    return Map<String, dynamic>.from(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  @override
  Future<void> uploadRouteData({
    required String path,
    required Uint8List data,
    required String contentType,
    required Map<String, String> metadata,
  }) async {
    final res = await _call('uploadUrl', tripIdFromRouteStoragePath(path));
    final response = await _client.put(
      Uri.parse(res['uploadUrl'] as String),
      headers: {'Content-Type': 'text/plain; charset=utf-8'},
      body: data,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('S3 route upload failed: ${response.statusCode}');
    }
  }

  @override
  Future<Uint8List?> downloadRouteData({
    required String path,
    required int maxSizeBytes,
  }) async {
    final res = await _call('downloadUrl', tripIdFromRouteStoragePath(path));
    final response = await _client.get(Uri.parse(res['downloadUrl'] as String));
    if (response.statusCode == 200) {
      if (response.bodyBytes.length > maxSizeBytes) return null;
      return response.bodyBytes;
    }
    if (response.statusCode != 404) {
      throw Exception('S3 route download failed: ${response.statusCode}');
    }
    // Not in S3 — this trip predates the AWS cutover, so its route still
    // lives wherever it was originally uploaded (Firebase Storage).
    return _metadataDelegate.downloadRouteData(
      path: path,
      maxSizeBytes: maxSizeBytes,
    );
  }

  @override
  Future<void> deleteRouteData({required String path}) async {
    final res = await _call('deleteUrl', tripIdFromRouteStoragePath(path));
    final response = await _client.delete(
      Uri.parse(res['deleteUrl'] as String),
    );
    // S3 DELETE is idempotent — a missing key still returns 204, so only a
    // genuine error status is worth surfacing.
    if (response.statusCode >= 300 && response.statusCode != 404) {
      throw Exception('S3 route delete failed: ${response.statusCode}');
    }
    // Also clean up if this is a pre-cutover trip stored on Firebase; a
    // no-op (gracefully ignored) if it was never there.
    await _metadataDelegate.deleteRouteData(path: path);
  }

  @override
  Future<void> writeTripMetadata({
    required String userId,
    required String tripId,
    required Map<String, dynamic> data,
  }) => _metadataDelegate.writeTripMetadata(
    userId: userId,
    tripId: tripId,
    data: data,
  );

  @override
  Future<void> deleteTripMetadata({
    required String userId,
    required String tripId,
  }) => _metadataDelegate.deleteTripMetadata(userId: userId, tripId: tripId);

  @override
  Future<Map<String, dynamic>?> getTripMetadata({
    required String userId,
    required String tripId,
  }) => _metadataDelegate.getTripMetadata(userId: userId, tripId: tripId);

  @override
  Future<List<Map<String, dynamic>>> getTripMetadataList({
    required String userId,
    int? limit,
  }) => _metadataDelegate.getTripMetadataList(userId: userId, limit: limit);
}

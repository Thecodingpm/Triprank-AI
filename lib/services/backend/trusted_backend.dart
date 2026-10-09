import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Firebase callable protocol, using the existing HTTP dependency.
/// Sensitive operations always require a Firebase ID token and server approval.
class TrustedBackend {
  Future<Map<String, dynamic>> call(
    String function,
    Map<String, dynamic> data,
  ) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Sign in before continuing.');
    final token = await user.getIdToken();
    final project = Firebase.app().options.projectId;
    final response =
        await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 20),
          ),
        ).post<Map<String, dynamic>>(
          'https://us-central1-$project.cloudfunctions.net/$function',
          data: {'data': data},
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        );
    if (FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw StateError('Account changed during this request.');
    }
    final result = response.data?['result'] ?? response.data?['data'];
    if (result is! Map) {
      throw StateError('The server could not complete this request.');
    }
    return Map<String, dynamic>.from(result);
  }
}

final trustedBackendProvider = Provider<TrustedBackend>(
  (ref) => TrustedBackend(),
);

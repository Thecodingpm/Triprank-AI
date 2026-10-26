import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class BackendException implements Exception {
  final String message;
  final int? statusCode;
  final String? code;
  final Object? originalError;

  const BackendException({
    required this.message,
    this.statusCode,
    this.code,
    this.originalError,
  });

  @override
  String toString() => message;
}

String userFriendlyErrorMessage(Object error) {
  if (error is BackendException) {
    return error.message;
  }

  // Firebase/Firestore SDK errors (FirebaseException covers every Firebase
  // plugin, not just Firestore) carry raw internal text like
  // "[cloud_firestore/unknown] An error occurred while parsing query
  // arguments, this is most likely an error with this SDK." — that must
  // never reach the UI verbatim. Map by code to something a user can act
  // on, with a safe generic fallback for codes not special-cased below.
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'You don\'t have permission to do that.';
      case 'unavailable':
      case 'deadline-exceeded':
      case 'unauthenticated':
        return 'Connection issue. Please try again.';
      case 'not-found':
        return 'Not found.';
      case 'resource-exhausted':
        return 'Too many requests. Please try again in a moment.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }

  final raw = error.toString();
  final cleaned = raw
      .replaceFirst(RegExp(r'^(Exception|StateError|Bad state):\s*'), '')
      .trim();

  if (cleaned.contains('Too much contention') ||
      cleaned.contains('ABORTED') ||
      cleaned.contains('Firestore transaction commit failed')) {
    return 'Drive Together is busy updating. Please try again.';
  }

  // Strip Dio developer traces, Mozilla URLs, and raw status descriptions
  if (cleaned.contains('DioException') ||
      cleaned.contains('developer.mozilla.org') ||
      cleaned.contains('RequestOptions') ||
      cleaned.contains('validateStatus') ||
      cleaned.contains('status code of 404') ||
      cleaned.contains('HTTP status code: 404')) {
    return 'Drive Together service is temporarily unavailable. Please try again shortly.';
  }
  if (cleaned.contains('SocketException') ||
      cleaned.contains('Failed host lookup') ||
      cleaned.contains('Network is unreachable')) {
    return 'Network unavailable. Please check your internet connection.';
  }
  if (cleaned.contains('TimeoutException') || cleaned.contains('timed out')) {
    return 'Connection timed out. Please try again.';
  }

  return cleaned.isNotEmpty
      ? cleaned
      : 'Couldn\'t create the Drive Together lobby. Please try again.';
}

enum BackendServiceTarget { cloudflare, firebaseFunctions }

const String defaultCloudflareWorkerUrl =
    'https://triprank-backend.ahmadmuaaz292.workers.dev/drive-together';

/// Trusted backend client using Firebase ID token authentication.
/// Supports both Cloudflare Worker (triprank-backend) and Firebase Cloud Functions.
class TrustedBackend {
  final Dio _dio;
  final FirebaseAuth? _auth;
  final String? _projectId;
  final BackendServiceTarget target;
  final String? customWorkerUrl;

  TrustedBackend({
    Dio? dio,
    FirebaseAuth? auth,
    String? projectId,
    this.target = BackendServiceTarget.cloudflare,
    this.customWorkerUrl,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 15),
               sendTimeout: const Duration(seconds: 15),
               receiveTimeout: const Duration(seconds: 20),
             ),
           ),
       _auth = auth,
       _projectId = projectId;

  String resolveUrl(String function, String project) {
    if (target == BackendServiceTarget.cloudflare) {
      if (customWorkerUrl != null && customWorkerUrl!.isNotEmpty) {
        return customWorkerUrl!;
      }
      if (function == 'driveTogether') {
        return defaultCloudflareWorkerUrl;
      }
      return 'https://triprank-backend.ahmadmuaaz292.workers.dev/$function';
    }
    return 'https://us-central1-$project.cloudfunctions.net/$function';
  }

  Future<Map<String, dynamic>> call(
    String function,
    Map<String, dynamic> data,
  ) async {
    final auth = _auth ?? FirebaseAuth.instance;
    final user = auth.currentUser;
    if (user == null) {
      throw const BackendException(
        message: 'Sign in before continuing.',
        statusCode: 401,
        code: 'unauthenticated',
      );
    }

    final String token;
    try {
      token = await user.getIdToken() ?? '';
    } catch (e) {
      throw BackendException(
        message: 'Could not authenticate your request. Please sign in again.',
        code: 'auth_token_failed',
        originalError: e,
      );
    }

    final project = _projectId ?? Firebase.app().options.projectId;
    final url = resolveUrl(function, project);

    final Response<Map<String, dynamic>> response;
    try {
      response = await _dio.post<Map<String, dynamic>>(
        url,
        data: {'data': data},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    } catch (e) {
      throw BackendException(
        message: 'Unexpected network error. Please try again.',
        originalError: e,
      );
    }

    if (auth.currentUser?.uid != user.uid) {
      throw const BackendException(
        message: 'Account changed during this request.',
        code: 'account_changed',
      );
    }

    final result = response.data?['result'] ?? response.data?['data'];
    if (result is! Map) {
      throw const BackendException(
        message: 'The server could not complete this request.',
        code: 'invalid_response',
      );
    }

    return Map<String, dynamic>.from(result);
  }

  BackendException _mapDioError(DioException e) {
    final status = e.response?.statusCode;
    final serverMessage = _extractServerErrorMessage(e.response?.data);
    final serverCode = _extractServerErrorCode(e.response?.data);

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return BackendException(
        message:
            'Connection timed out. Please check your network and try again.',
        statusCode: 408,
        code: 'timeout',
        originalError: e,
      );
    }

    if (e.type == DioExceptionType.connectionError) {
      return BackendException(
        message: 'Network unavailable. Please check your internet connection.',
        code: 'network_unavailable',
        originalError: e,
      );
    }

    if (status != null) {
      if (status == 401) {
        return BackendException(
          message:
              serverMessage ??
              'Your session has expired. Please sign in again.',
          statusCode: 401,
          code: 'unauthenticated',
          originalError: e,
        );
      }
      if (status == 403) {
        return BackendException(
          message: serverMessage ?? 'Permission denied for this operation.',
          statusCode: 403,
          code: 'permission_denied',
          originalError: e,
        );
      }
      if (status == 404) {
        final sessionMissing =
            serverMessage?.toLowerCase().contains('session') == true;
        return BackendException(
          message: sessionMissing
              ? 'This Drive Together session is no longer available.'
              : 'Drive Together service is temporarily unavailable. Please try again shortly.',
          statusCode: 404,
          code: sessionMissing ? 'session_not_found' : 'not_found',
          originalError: e,
        );
      }
      if (status == 409) {
        final contention =
            serverCode == 'TEMPORARY_CONTENTION' ||
            serverMessage?.contains('Too much contention') == true ||
            serverMessage?.contains('ABORTED') == true ||
            serverMessage?.contains('transaction commit failed') == true;
        return BackendException(
          message: contention
              ? 'Drive Together is busy updating. Please try again.'
              : serverMessage ??
                    'You already have an active Drive Together session.',
          statusCode: 409,
          code: contention ? 'temporary_contention' : 'conflict',
          originalError: e,
        );
      }
      if (status >= 500 && status <= 599) {
        return BackendException(
          message:
              serverMessage ??
              'Drive Together server error. Please try again shortly.',
          statusCode: status,
          code: 'server_error',
          originalError: e,
        );
      }

      if (serverMessage != null && serverMessage.isNotEmpty) {
        return BackendException(
          message: serverMessage,
          statusCode: status,
          code: 'server_message',
          originalError: e,
        );
      }
    }

    return BackendException(
      message:
          serverMessage ??
          'Couldn\'t connect to Drive Together service. Please try again.',
      statusCode: status,
      code: 'http_error',
      originalError: e,
    );
  }

  String? _extractServerErrorMessage(dynamic data) {
    if (data is Map) {
      final error = data['error'];
      if (error is Map) {
        final msg = error['message'];
        if (msg is String && msg.trim().isNotEmpty) return msg.trim();
      }
      final msg = data['message'];
      if (msg is String && msg.trim().isNotEmpty) return msg.trim();
    }
    return null;
  }

  String? _extractServerErrorCode(dynamic data) {
    if (data is Map) {
      final error = data['error'];
      if (error is Map) {
        final code = error['status'] ?? error['code'];
        if (code is String && code.trim().isNotEmpty) return code.trim();
      }
    }
    return null;
  }
}

final trustedBackendProvider = Provider<TrustedBackend>(
  (ref) => TrustedBackend(),
);

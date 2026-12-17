// ignore_for_file: prefer_library_prefixes
library;

/// Platform-bridge service that:
///   1. Asks the OS for activity-recognition permission (Android 10+ / iOS).
///   2. Subscribes to OS-native vehicle detection events via an [EventChannel].
///   3. Normalises every raw event into a [DriveActivityEvent] and exposes it
///      as a [Stream].
///
/// This service only EMITS events.  It does NOT start or stop trips.
/// Consuming code (Chunk 5 FSM) decides what to do with each event.
///
/// The service is guarded by the Remote Config flag [_kFeatureFlag].
/// When the flag is disabled it emits nothing and the legacy
/// [AutoDriveDetector] (GPS-only path) remains active.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'drive_activity_event.dart';

/// Remote Config key that enables/disables native activity detection.
/// When false (default) the legacy [AutoDriveDetector] handles detection.
const String kNativeActivityDetectFlag = 'native_activity_detect';

/// MethodChannel name — must match native implementations exactly.
const String _kMethodChannel = 'com.trippulse.triprank/activity_detection';

/// EventChannel name — must match native implementations exactly.
const String _kEventChannel =
    'com.trippulse.triprank/activity_detection_events';

class NativeDriveActivityService {
  NativeDriveActivityService._();

  static final NativeDriveActivityService _instance =
      NativeDriveActivityService._();

  static NativeDriveActivityService get instance => _instance;

  // ---------------------------------------------------------------------------
  // Channels
  // ---------------------------------------------------------------------------

  static const MethodChannel _methodChannel = MethodChannel(_kMethodChannel);
  static const EventChannel _eventChannel = EventChannel(_kEventChannel);

  // ---------------------------------------------------------------------------
  // State
  // ---------------------------------------------------------------------------

  StreamSubscription<dynamic>? _nativeSub;
  final StreamController<DriveActivityEvent> _controller =
      StreamController<DriveActivityEvent>.broadcast();

  bool _isRunning = false;

  /// Public stream of normalised drive-activity events.
  Stream<DriveActivityEvent> get events => _controller.stream;

  bool get isRunning => _isRunning;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  /// Start listening to native activity events.
  ///
  /// Call this only when the Remote Config flag is enabled.
  /// Safe to call multiple times – idempotent.
  Future<void> start() async {
    if (_isRunning) return;

    // Request OS permission for activity recognition (Android 10+ / iOS).
    final granted = await _requestPermission();
    if (!granted) {
      debugPrint('[NativeActivity] Permission denied – cannot start.');
      return;
    }

    // Tell native layer to begin activity recognition.
    try {
      await _methodChannel.invokeMethod<void>('startActivityRecognition');
    } on MissingPluginException catch (e) {
      debugPrint('[NativeActivity] startActivityRecognition missing: $e');
      return;
    } on PlatformException catch (e) {
      debugPrint('[NativeActivity] startActivityRecognition failed: $e');
      return;
    }

    // Subscribe to native event stream.
    _nativeSub = _eventChannel.receiveBroadcastStream().listen(
      _onNativeEvent,
      onError: _onNativeError,
    );

    _isRunning = true;
    debugPrint('[NativeActivity] Service started.');
  }

  /// Stop listening to native activity events.
  ///
  /// Safe to call even if not running – idempotent.
  Future<void> stop() async {
    if (!_isRunning) return;
    _isRunning = false;

    await _nativeSub?.cancel();
    _nativeSub = null;

    try {
      await _methodChannel.invokeMethod<void>('stopActivityRecognition');
    } on MissingPluginException catch (e) {
      debugPrint('[NativeActivity] stopActivityRecognition missing: $e');
    } on PlatformException catch (e) {
      debugPrint('[NativeActivity] stopActivityRecognition failed: $e');
    }

    debugPrint('[NativeActivity] Service stopped.');
  }

  /// Release all resources permanently.  Do not call [start] after this.
  Future<void> dispose() async {
    await stop();
    await _controller.close();
  }

  // ---------------------------------------------------------------------------
  // Low-power 150m wake geofence (terminated-app background wake-up)
  // ---------------------------------------------------------------------------

  /// Plants a 150 m circular geofence at the user's current parked location so
  /// exiting the area wakes drive detection even if the app is backgrounded.
  Future<void> plantWakeGeofence() async {
    try {
      await _methodChannel.invokeMethod<void>('plantWakeGeofence');
      debugPrint('[NativeActivity] Wake geofence planted.');
    } on MissingPluginException catch (e) {
      debugPrint('[NativeActivity] plantWakeGeofence unavailable: $e');
    } on PlatformException catch (e) {
      debugPrint('[NativeActivity] plantWakeGeofence failed: $e');
    }
  }

  /// Clears the wake geofence when a trip starts so it does not fire mid-drive.
  Future<void> clearWakeGeofence() async {
    try {
      await _methodChannel.invokeMethod<void>('clearWakeGeofence');
      debugPrint('[NativeActivity] Wake geofence cleared.');
    } on MissingPluginException catch (e) {
      debugPrint('[NativeActivity] clearWakeGeofence unavailable: $e');
    } on PlatformException catch (e) {
      debugPrint('[NativeActivity] clearWakeGeofence failed: $e');
    }
  }

  // ---------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------

  Future<bool> _requestPermission() async {
    try {
      final result = await _methodChannel.invokeMethod<bool>(
        'requestActivityPermission',
      );
      return result ?? false;
    } on MissingPluginException catch (e) {
      debugPrint('[NativeActivity] Permission channel unavailable: $e');
      return false;
    } on PlatformException catch (e) {
      debugPrint('[NativeActivity] Permission request error: $e');
      return false;
    }
  }

  void _onNativeEvent(dynamic raw) {
    if (raw is! Map) {
      debugPrint('[NativeActivity] Unexpected event format: $raw');
      return;
    }
    try {
      final event = DriveActivityEvent.fromMap(Map<Object?, Object?>.from(raw));
      debugPrint('[NativeActivity] Event received: $event');
      _controller.add(event);
    } catch (e) {
      debugPrint('[NativeActivity] Failed to parse event: $e  raw=$raw');
    }
  }

  void _onNativeError(Object error) {
    debugPrint('[NativeActivity] EventChannel error: $error');
  }
}

// ---------------------------------------------------------------------------
// Riverpod provider
// ---------------------------------------------------------------------------

/// Provider exposing the singleton [NativeDriveActivityService].
///
/// The provider does NOT automatically start the service.
/// Callers must check the Remote Config flag then call [start] themselves.
final nativeDriveActivityServiceProvider = Provider<NativeDriveActivityService>(
  (ref) {
    final service = NativeDriveActivityService.instance;
    ref.onDispose(service.dispose);
    return service;
  },
);

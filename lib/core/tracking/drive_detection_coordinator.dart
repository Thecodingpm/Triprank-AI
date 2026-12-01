library;

/// Chunk 4 + 5 — Drive Detection Coordinator
///
/// Single Riverpod entry-point that:
///   1. Reads Remote Config flags.
///   2. If [kNativeActivityDetectFlag] == true: starts native activity service.
///   3. If [AutoTripRemoteConfigKeys.fsmEnabled] == true: wires the FSM.
///   4. Falls back to legacy [AutoDriveDetector] when both flags are false.

import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tracking/auto_drive_detector.dart';
import '../tracking/drive_activity_event.dart';
import '../tracking/native_drive_activity_service.dart';
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_detection_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_lifecycle_controller.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart'
    show RecordingState, TripRecordingState, tripRecordingProvider;

export '../tracking/drive_activity_event.dart';
export '../tracking/native_drive_activity_service.dart'
    show kNativeActivityDetectFlag;

class DriveDetectionCoordinator {
  DriveDetectionCoordinator(this._ref) {
    _init();
  }

  final Ref _ref;

  bool _nativeActive = false;
  bool _fsmActive = false;

  /// Subscription used to watch trip recording state changes so we can
  /// plant/clear the wake geofence at the right moments.
  ProviderSubscription<TripRecordingState>? _recordingStateSub;

  Stream<DriveActivityEvent> get nativeEvents =>
      _ref.read(nativeDriveActivityServiceProvider).events;

  bool get isNativeActive => _nativeActive;
  bool get isFsmActive => _fsmActive;

  // ---------------------------------------------------------------------------
  // Init
  // ---------------------------------------------------------------------------

  Future<void> _init() async {
    try {
      final rc = FirebaseRemoteConfig.instance;
      // remoteConfigServiceProvider (which would otherwise own these
      // defaults) is never read anywhere in the app, so setting defaults
      // there has no effect on this singleton — register them here,
      // directly before the only fetch that actually runs. Without a
      // default, an unset/not-yet-fetched key resolves to the SDK's own
      // bool default (false), which is what silently kept this whole tier
      // off regardless of what the code intended.
      await rc.setDefaults({
        kNativeActivityDetectFlag: true,
        AutoTripRemoteConfigKeys.fsmEnabled: true,
      });
      // The SDK default minimumFetchInterval is 12h, and nothing else in
      // the app configures it (RemoteConfigService, which would otherwise
      // own this, is dead code — see remote_config_service.dart). Without
      // this, a changed flag could take up to 12h to reach a device that
      // already has a cached value.
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 15),
          minimumFetchInterval: Duration.zero,
        ),
      );
      await rc.fetchAndActivate();
      await _evaluate(rc);
    } catch (e) {
      debugPrint(
        '[DriveCoordinator] Remote Config error – legacy fallback: $e',
      );
    }
  }

  /// Re-checks the user's auto-detect preference and starts/stops the
  /// native tier accordingly. [_init] only runs once at app startup, so
  /// this must also be called right after the user flips "Auto-Detect
  /// Drives" in Settings — otherwise turning it on mid-session silently
  /// enables only the legacy GPS-polling path (which cannot survive the
  /// app being backgrounded without the screen on, let alone fully
  /// force-quit) until the next cold start.
  Future<void> refresh() async {
    try {
      await _evaluate(FirebaseRemoteConfig.instance);
    } catch (e) {
      debugPrint('[DriveCoordinator] refresh error: $e');
    }
  }

  Future<void> _evaluate(FirebaseRemoteConfig rc) async {
    // The native tier (motion-sensor activity recognition + a wake
    // geofence that survives full termination) must never start without
    // the user's own opt-in: it requests Motion & Fitness / Activity
    // Recognition and "Always" location, which only happens through the
    // prominent-disclosure flow in Settings / onboarding. Remote Config
    // only controls whether the CAPABILITY exists, not consent.
    final prefs = await SharedPreferences.getInstance();
    final userOptedIn =
        prefs.getBool(AutoDriveDetector.prefKeyAutoDetectDrives) ?? false;

    if (!userOptedIn) {
      if (_nativeActive) {
        await _ref.read(nativeDriveActivityServiceProvider).stop();
        _recordingStateSub?.close();
        _recordingStateSub = null;
        _nativeActive = false;
        _fsmActive = false;
        debugPrint('[DriveCoordinator] User opted out — native tier stopped.');
      }
      return;
    }

    final nativeEnabled = rc.getBool(kNativeActivityDetectFlag);
    final fsmEnabled = rc.getBool(AutoTripRemoteConfigKeys.fsmEnabled);
    debugPrint(
      '[DriveCoordinator] optedIn=true native=$nativeEnabled fsm=$fsmEnabled',
    );

    if (nativeEnabled && !_nativeActive) {
      await _enableNative();
      if (fsmEnabled && !_fsmActive) {
        await _enableFsm(rc);
      }
    }
    // When native is false: AutoDriveDetector (already enabled by the
    // Settings toggle itself) continues as the fallback.
  }

  Future<void> _enableNative() async {
    _ref.read(autoDriveDetectorProvider).stopForNativeHandoff();
    await _ref.read(nativeDriveActivityServiceProvider).start();
    _nativeActive = true;
    debugPrint('[DriveCoordinator] Native activity detection ACTIVE.');
  }

  Future<void> _enableFsm(FirebaseRemoteConfig rc) async {
    // Read optional Remote Config overrides — fall back to defaults if absent.
    final config = AutoTripDetectionConfig.fromRemoteValues(
      minSpeedKmh: _rcDouble(rc, AutoTripRemoteConfigKeys.minSpeedKmh),
      verifySeconds: _rcInt(rc, AutoTripRemoteConfigKeys.verifySeconds),
      stopSeconds: _rcInt(rc, AutoTripRemoteConfigKeys.stopSeconds),
      finishSeconds: _rcInt(rc, AutoTripRemoteConfigKeys.finishSeconds),
    );

    final controller = AutoTripLifecycleController(ref: _ref, config: config);
    // Wire native event stream directly into the FSM.
    controller.start(nativeEvents);

    // -------------------------------------------------------------------------
    // Automatic 150m wake geofence
    // Plant a wake geofence immediately (we are idle, parked).
    // Keep it in sync whenever recording state changes:
    //   idle/saving → plant (car is parked, arm the geofence)
    //   recording   → clear (car is moving, geofence not needed)
    // -------------------------------------------------------------------------
    final nativeService = _ref.read(nativeDriveActivityServiceProvider);

    // Plant now if not already recording.
    final currentState = _ref.read(tripRecordingProvider);
    if (currentState.status != RecordingState.recording) {
      await nativeService.plantWakeGeofence();
    }

    // Watch future state transitions.
    _recordingStateSub = _ref.listen<TripRecordingState>(
      tripRecordingProvider,
      (previous, next) async {
        final wasRecording = previous?.status == RecordingState.recording;
        final isRecording = next.status == RecordingState.recording;

        if (!wasRecording && isRecording) {
          // Trip just started — clear geofence (car moving, no need for it).
          await nativeService.clearWakeGeofence();
          debugPrint(
            '[DriveCoordinator] Trip started — wake geofence cleared.',
          );
        } else if (wasRecording && !isRecording) {
          // Trip just ended / idle — plant geofence (car parked).
          await nativeService.plantWakeGeofence();
          debugPrint('[DriveCoordinator] Trip ended — wake geofence planted.');
        }
      },
      fireImmediately: false,
    );

    _fsmActive = true;
    debugPrint(
      '[DriveCoordinator] Auto-trip FSM ACTIVE + wake geofence armed.',
    );
  }

  double? _rcDouble(FirebaseRemoteConfig rc, String key) {
    try {
      final v = rc.getDouble(key);
      return v == 0.0 ? null : v;
    } catch (_) {
      return null;
    }
  }

  int? _rcInt(FirebaseRemoteConfig rc, String key) {
    try {
      final v = rc.getInt(key);
      return v == 0 ? null : v;
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() async {
    _recordingStateSub?.close();
    _recordingStateSub = null;
    if (_nativeActive) {
      await _ref.read(nativeDriveActivityServiceProvider).stop();
    }
  }
}

// ---------------------------------------------------------------------------
// Riverpod provider
// ---------------------------------------------------------------------------

final driveDetectionCoordinatorProvider = Provider<DriveDetectionCoordinator>((
  ref,
) {
  final coordinator = DriveDetectionCoordinator(ref);
  ref.onDispose(coordinator.dispose);
  return coordinator;
});

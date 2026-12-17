library;

/// Chunk 4 + 5 — Drive Detection Coordinator
///
/// Single Riverpod entry-point that:
///   1. Immediately wires detection from local defaults / cached config so
///      background & terminated-app wakes are never delayed behind network calls.
///   2. Refreshes Remote Config asynchronously in the background.
///   3. Re-arms the wake geofence whenever verification fails/times out OR
///      when a recording ends or is discarded.
///   4. Falls back to legacy [AutoDriveDetector] when native flags are false.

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
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_state.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart'
    show RecordingState, TripRecordingState, tripRecordingProvider;

export '../tracking/drive_activity_event.dart';
export '../tracking/native_drive_activity_service.dart'
    show kNativeActivityDetectFlag;

class DriveDetectionCoordinator {
  DriveDetectionCoordinator(
    this._ref, {
    bool autoInit = true,
    @visibleForTesting AutoTripLifecycleController? fsmControllerOverride,
  }) : _fsmControllerOverride = fsmControllerOverride {
    if (autoInit) {
      unawaited(_init());
    }
  }

  final Ref _ref;
  final AutoTripLifecycleController? _fsmControllerOverride;

  bool _nativeActive = false;
  bool _fsmActive = false;
  bool _disposed = false;

  AutoTripLifecycleController? _fsmController;
  NativeDriveActivityService? _activeNativeService;
  StreamSubscription<AutoTripDecision>? _decisionSub;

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
      // Register defaults immediately before evaluation so cold starts and
      // terminated-app background wakes start detection immediately without
      // waiting up to 15s for a network fetch during Wi-Fi→cellular handoff.
      await rc.setDefaults({
        kNativeActivityDetectFlag: true,
        AutoTripRemoteConfigKeys.fsmEnabled: true,
      });
      await _evaluate(rc);
      unawaited(_refreshRemoteConfig(rc));
    } catch (e) {
      debugPrint(
        '[DriveCoordinator] Remote Config error – legacy fallback: $e',
      );
    }
  }

  Future<void> _refreshRemoteConfig(FirebaseRemoteConfig rc) async {
    try {
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 15),
          minimumFetchInterval: Duration.zero,
        ),
      );
      await rc.fetchAndActivate();
      if (!_disposed) {
        await _evaluate(rc);
      }
    } catch (e) {
      debugPrint('[DriveCoordinator] Remote Config async refresh skipped: $e');
    }
  }

  /// Re-checks the user's auto-detect preference and starts/stops the
  /// native tier accordingly.
  Future<void> refresh() async {
    try {
      await _evaluate(FirebaseRemoteConfig.instance);
    } catch (e) {
      debugPrint('[DriveCoordinator] refresh error: $e');
    }
  }

  Future<void> _evaluate(FirebaseRemoteConfig rc) async {
    await evaluateWithFlags(
      nativeEnabled: rc.getBool(kNativeActivityDetectFlag),
      fsmEnabled: rc.getBool(AutoTripRemoteConfigKeys.fsmEnabled),
      minSpeedKmh: _rcDouble(rc, AutoTripRemoteConfigKeys.minSpeedKmh),
      verifySeconds: _rcInt(rc, AutoTripRemoteConfigKeys.verifySeconds),
      stopSeconds: _rcInt(rc, AutoTripRemoteConfigKeys.stopSeconds),
      finishSeconds: _rcInt(rc, AutoTripRemoteConfigKeys.finishSeconds),
    );
  }

  @visibleForTesting
  Future<void> evaluateWithFlags({
    required bool nativeEnabled,
    required bool fsmEnabled,
    double? minSpeedKmh,
    int? verifySeconds,
    int? stopSeconds,
    int? finishSeconds,
  }) async {
    if (_disposed) return;

    // The native tier (motion-sensor activity recognition + a wake geofence
    // that survives full termination) must never start without the user's own
    // opt-in.
    final prefs = await SharedPreferences.getInstance();
    final userOptedIn =
        prefs.getBool(AutoDriveDetector.prefKeyAutoDetectDrives) ?? false;

    if (!userOptedIn || !nativeEnabled) {
      await _stopNativeAndFsm();
      debugPrint(
        '[DriveCoordinator] Detection paused '
        '(optedIn=$userOptedIn nativeEnabled=$nativeEnabled).',
      );
      return;
    }

    debugPrint(
      '[DriveCoordinator] optedIn=true native=$nativeEnabled fsm=$fsmEnabled',
    );

    if (!_nativeActive) {
      await _enableNative();
    }
    if (fsmEnabled && !_fsmActive) {
      final config = AutoTripDetectionConfig.fromRemoteValues(
        minSpeedKmh: minSpeedKmh,
        verifySeconds: verifySeconds,
        stopSeconds: stopSeconds,
        finishSeconds: finishSeconds,
      );
      await _enableFsm(config);
    } else if (!fsmEnabled && _fsmActive) {
      await _stopFsmOnly();
    }
  }

  Future<void> _enableNative() async {
    _ref.read(autoDriveDetectorProvider).stopForNativeHandoff();
    final service = _ref.read(nativeDriveActivityServiceProvider);
    _activeNativeService = service;
    await service.start();
    _nativeActive = true;
    debugPrint('[DriveCoordinator] Native activity detection ACTIVE.');
  }

  Future<void> _enableFsm(AutoTripDetectionConfig config) async {
    final controller =
        _fsmControllerOverride ??
        AutoTripLifecycleController(ref: _ref, config: config);
    _fsmController = controller;
    controller.start(nativeEvents);

    final nativeService = _ref.read(nativeDriveActivityServiceProvider);

    // Plant now if not already recording.
    final currentState = _ref.read(tripRecordingProvider);
    if (currentState.status != RecordingState.recording) {
      await nativeService.plantWakeGeofence();
    }

    // Re-arm wake geofence whenever FSM returns to idle after verification
    // failure/timeout, short-trip discard, or finalization (in addition to
    // RecordingState transitions below).
    _decisionSub?.cancel();
    _decisionSub = controller.decisions.listen((decision) {
      if (_disposed) return;
      final returnedToIdle =
          decision.toState == AutoTripFsmState.idle &&
          (decision.event == AutoTripLifecycleEvent.cancelGpsVerification ||
              decision.event == AutoTripLifecycleEvent.discardShortTrip ||
              decision.event == AutoTripLifecycleEvent.finalizeTrip);
      if (returnedToIdle &&
          _ref.read(tripRecordingProvider).status != RecordingState.recording) {
        unawaited(nativeService.plantWakeGeofence());
        debugPrint(
          '[DriveCoordinator] FSM idle (${decision.event.name}) — wake geofence re-armed.',
        );
      }
    });

    // Keep wake geofence in sync with recording state transitions.
    _recordingStateSub?.close();
    _recordingStateSub = _ref.listen<TripRecordingState>(
      tripRecordingProvider,
      (previous, next) async {
        final wasRecording = previous?.status == RecordingState.recording;
        final isRecording = next.status == RecordingState.recording;

        if (!wasRecording && isRecording) {
          await nativeService.clearWakeGeofence();
          debugPrint(
            '[DriveCoordinator] Trip started — wake geofence cleared.',
          );
        } else if (wasRecording && !isRecording) {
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

  Future<void> _stopFsmOnly() async {
    await _decisionSub?.cancel();
    _decisionSub = null;
    _recordingStateSub?.close();
    _recordingStateSub = null;
    await _fsmController?.dispose();
    _fsmController = null;
    _fsmActive = false;
  }

  Future<void> _stopNativeAndFsm() async {
    final service = _activeNativeService;
    _activeNativeService = null;
    await _stopFsmOnly();
    if (_nativeActive) {
      _nativeActive = false;
      await (service ?? NativeDriveActivityService.instance).stop();
    }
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
    _disposed = true;
    await _stopNativeAndFsm();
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

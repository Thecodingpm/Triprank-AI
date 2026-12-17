library;

/// Chunk 5 — Auto Trip Lifecycle Controller (FSM)
///
/// This is the brain of the auto-trip system. It:
///   1. Consumes [DriveActivityEvent] from the native platform layer.
///   2. Manages the GPS verification window (PROBABLE_DRIVE).
///   3. Calls into [TripRecordingViewModel] to start/stop trips.
///   4. Manages TEMPORARY_STOP and FINISH_CANDIDATE timers.
///   5. Enforces cooldown periods and duplicate-event guards.
///   6. Emits [AutoTripDecision] events for logging and debugging.
///
/// ## Architectural guarantees
///   - Manual trips bypass this controller completely.
///   - One trip is started at most per verification cycle.
///   - All timers and subscriptions are cancelled on dispose.
///   - FSM is idempotent — duplicate native events are ignored.
///   - Works fully offline (no Firebase dependency during detection).
///
/// ## Passenger / Bus limitation
///   The phone cannot reliably distinguish driver from passenger or
///   a car from a bus/train. This is a known platform limitation.
///   Future heuristics (road matching, BT car kit) can be added later.

import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/tracking/drive_activity_event.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';

import 'auto_trip_detection_config.dart';
import 'auto_trip_state.dart';
import 'gps_verification_session.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Controller
// ─────────────────────────────────────────────────────────────────────────────

class AutoTripLifecycleController {
  AutoTripLifecycleController({
    required Ref ref,
    AutoTripDetectionConfig config = AutoTripDetectionConfig.defaults,
  }) : _ref = ref,
       _config = config;

  final Ref _ref;
  final AutoTripDetectionConfig _config;

  // ── Observable state ────────────────────────────────────────────────────────
  AutoTripFsmState _state = AutoTripFsmState.idle;
  AutoTripFsmState get currentState => _state;

  final _decisionController = StreamController<AutoTripDecision>.broadcast();

  /// Stream of lifecycle decisions for logging / UI badges.
  Stream<AutoTripDecision> get decisions => _decisionController.stream;

  // ── Subscriptions / timers ──────────────────────────────────────────────────
  StreamSubscription<DriveActivityEvent>? _activitySub;
  StreamSubscription<GpsPoint>? _activeGpsSub;
  GpsVerificationSession? _verifySession;

  Timer? _stopDelayTimer; // ACTIVE → TEMPORARY_STOP delay
  Timer? _finishTimer; // TEMPORARY_STOP → FINISH_CANDIDATE delay
  Timer? _finalizeTimer; // FINISH_CANDIDATE → finalize delay
  Timer? _cooldownTimer; // post-trip cooldown
  Timer? _gpsLossTimer; // GPS silence during active recording

  bool _inCooldown = false;
  bool _disposed = false;
  bool _finalizing = false; // guard against concurrent _doFinalizeTrip calls

  // ─────────────────────────────────────────────────────────────────────────
  // Startup
  // ─────────────────────────────────────────────────────────────────────────

  /// Start consuming [DriveActivityEvent]s from [activityStream].
  void start(Stream<DriveActivityEvent> activityStream) {
    _activitySub?.cancel();
    _activitySub = activityStream.listen(
      _onActivityEvent,
      onError: (Object e) {
        debugPrint('[AutoTripFSM] Activity stream error: $e');
      },
    );
    debugPrint('[AutoTripFSM] Controller started in state: $_state');
    _logAnalytics('auto_trip_fsm_started');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Native activity events
  // ─────────────────────────────────────────────────────────────────────────

  void _onActivityEvent(DriveActivityEvent event) {
    if (_disposed) return;
    debugPrint('[AutoTripFSM] Event: $event  state=$_state');

    switch (event.type) {
      case DriveActivityType.inVehicle:
        _handleInVehicle(event);
      case DriveActivityType.notInVehicle:
        _handleNotInVehicle(event);
      case DriveActivityType.uncertain:
        _handleUncertain(event);
    }
  }

  void _handleInVehicle(DriveActivityEvent event) {
    switch (_state) {
      case AutoTripFsmState.idle:
        if (_inCooldown) {
          _emit(AutoTripLifecycleEvent.returnToIdle, AutoTripReason.cooldown);
          return;
        }
        // Check no trip is already recording (guard against edge cases)
        final recording = _ref.read(tripRecordingProvider);
        if (recording.status != RecordingState.idle) {
          debugPrint('[AutoTripFSM] Trip already active — ignoring inVehicle');
          return;
        }
        _transitionTo(AutoTripFsmState.probableDrive);
        _emit(
          AutoTripLifecycleEvent.beginGpsVerification,
          AutoTripReason.nativeInVehicle,
          detail: 'confidence=${event.confidence}',
        );
        _logAnalytics('auto_trip_probable_drive');
        _startGpsVerification();

      case AutoTripFsmState.probableDrive:
      case AutoTripFsmState.confirmedDrive:
      case AutoTripFsmState.activeRecording:
        // Duplicate in-vehicle event — idempotent
        _emit(
          AutoTripLifecycleEvent.returnToIdle,
          AutoTripReason.duplicateEvent,
        );
        return;

      case AutoTripFsmState.temporaryStop:
        // Vehicle detected moving again while in temporary stop
        _cancelStopTimers();
        _transitionTo(AutoTripFsmState.activeRecording);
        _emit(
          AutoTripLifecycleEvent.resumeActiveTrip,
          AutoTripReason.resumedMovement,
        );
        _logAnalytics('auto_trip_resumed');

      case AutoTripFsmState.finishCandidate:
        // Movement resumed during finish window
        _cancelStopTimers();
        _transitionTo(AutoTripFsmState.activeRecording);
        _emit(
          AutoTripLifecycleEvent.resumeActiveTrip,
          AutoTripReason.resumedMovement,
        );
        _logAnalytics('auto_trip_resumed');
    }
  }

  void _handleNotInVehicle(DriveActivityEvent event) {
    switch (_state) {
      case AutoTripFsmState.probableDrive:
        // Activity changed to walking/cycling during verification → false positive
        _verifySession?.cancel();
        _transitionTo(AutoTripFsmState.idle);
        _emit(
          AutoTripLifecycleEvent.cancelGpsVerification,
          AutoTripReason.activityChangedToWalking,
          detail: 'confidence=${event.confidence}',
        );
        _logAnalytics(
          'auto_trip_false_positive',
          params: {'reason': 'activity_changed_walking'},
        );
        _startCooldown();

      case AutoTripFsmState.activeRecording:
        // Native EXIT alone does NOT stop trip (step 17 spec).
        // Just log as evidence.
        debugPrint(
          '[AutoTripFSM] inVehicle EXIT received during active recording — '
          'treating as evidence only (speed check via GPS)',
        );
        _logAnalytics('auto_trip_native_exit_ignored');

      case AutoTripFsmState.temporaryStop:
      case AutoTripFsmState.finishCandidate:
        // Strengthen finish confidence
        debugPrint(
          '[AutoTripFSM] notInVehicle in $_state — strengthening stop evidence',
        );

      case AutoTripFsmState.idle:
      case AutoTripFsmState.confirmedDrive:
        break; // irrelevant
    }
  }

  void _handleUncertain(DriveActivityEvent event) {
    // Uncertain alone doesn't trigger any transition.
    // Logged for debugging.
    debugPrint('[AutoTripFSM] Uncertain activity in state $_state — no action');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // GPS Verification
  // ─────────────────────────────────────────────────────────────────────────

  void _startGpsVerification() {
    _logAnalytics('auto_trip_verification_started');
    _verifySession = GpsVerificationSession(_config);

    _verifySession!.run().then(_onVerificationComplete);
  }

  void _onVerificationComplete(VerificationResult result) {
    if (_disposed) return;
    if (_state != AutoTripFsmState.probableDrive) {
      // FSM moved elsewhere while we were waiting (e.g. manual trip started)
      debugPrint(
        '[AutoTripFSM] Verification completed but state changed '
        '($_state) — discarding result',
      );
      return;
    }

    _verifySession = null;

    debugPrint('[AutoTripFSM] Verification result: $result');

    if (result.isConfirmed) {
      _transitionTo(AutoTripFsmState.confirmedDrive);
      _emit(
        AutoTripLifecycleEvent.beginTripRecording,
        AutoTripReason.gpsSpeedConfirmed,
        detail: result.toString(),
      );
      _logAnalytics(
        'auto_trip_confirmed',
        params: {
          'peak_speed_kmh': result.peakSpeedKmh.round(),
          'displacement_m': result.displacementMeters.round(),
          'buffered_points': result.bufferedSamples.length,
        },
      );
      _beginTripRecording(
        initialBuffer: result.bufferedSamples,
        peakSpeedKmh: result.peakSpeedKmh,
      );
    } else {
      final reason = _mapVerificationOutcome(result.outcome);
      _transitionTo(AutoTripFsmState.idle);
      _emit(
        AutoTripLifecycleEvent.cancelGpsVerification,
        reason,
        detail: result.reason,
      );
      _logAnalytics(
        'auto_trip_verification_failed',
        params: {'reason': result.outcome.name},
      );
      _startCooldown();
    }
  }

  AutoTripReason _mapVerificationOutcome(VerificationOutcome outcome) {
    switch (outcome) {
      case VerificationOutcome.timeout:
        return AutoTripReason.verificationTimeout;
      case VerificationOutcome.permissionDenied:
        return AutoTripReason.permissionRevoked;
      case VerificationOutcome.gpsFailed:
        return AutoTripReason.gpsUnavailable;
      case VerificationOutcome.confirmed:
        return AutoTripReason.gpsSpeedConfirmed;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Trip recording
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _beginTripRecording({
    List<GpsPoint>? initialBuffer,
    double peakSpeedKmh = 0.0,
  }) async {
    final recording = _ref.read(tripRecordingProvider);
    if (recording.status != RecordingState.idle) {
      // A trip is already running (e.g. manual) — abort auto start
      debugPrint('[AutoTripFSM] Trip already recording — aborting auto start');
      _transitionTo(AutoTripFsmState.idle);
      return;
    }

    // Start recording.  Pass isManual=true so the legacy parking timer inside
    // the viewmodel stays disabled — the FSM owns all stop logic.
    // startSource='autoDetected' is stored in the Trip record itself.
    await _ref
        .read(tripRecordingProvider.notifier)
        .startTrip(
          isManual: true,
          startSource: 'autoDetected',
          initialBuffer: initialBuffer,
        );

    _transitionTo(AutoTripFsmState.activeRecording);
    _emit(
      AutoTripLifecycleEvent.beginTripRecording,
      AutoTripReason.gpsSpeedConfirmed,
    );
    _logAnalytics('auto_trip_started');

    final detectedSpeedKmh = peakSpeedKmh > 0
        ? peakSpeedKmh
        : _config.minimumSpeedKmh;
    unawaited(_notifyAutoDriveStarted(detectedSpeedKmh));

    // Monitor the active GPS stream for stop/resume detection
    _startActiveGpsMonitoring();
  }

  Future<void> _notifyAutoDriveStarted(double speedKmh) async {
    try {
      await _ref
          .read(notificationServiceProvider)
          .showAutoDriveStarted(speedMph: speedKmh * 0.621371);
    } catch (e) {
      debugPrint('[AutoTripFSM] Auto-start notification failed: $e');
    }
  }

  void _startActiveGpsMonitoring() {
    _activeGpsSub?.cancel();
    _resetGpsLossTimer();

    final gpsService = _ref.read(gpsServiceProvider);
    _activeGpsSub = gpsService.pointStream.listen(
      _onActiveGpsPoint,
      onError: (Object e) {
        debugPrint('[AutoTripFSM] Active GPS error: $e');
      },
    );
  }

  void _onActiveGpsPoint(GpsPoint point) {
    if (_disposed) return;
    _resetGpsLossTimer(); // reset silence watchdog

    // Self-heal: if the recording viewmodel already ended the trip (e.g. the
    // 2-hour watchdog fired) but the FSM still thinks it's activeRecording,
    // reset to idle so auto-detection can work again.
    final recording = _ref.read(tripRecordingProvider);
    if (_state == AutoTripFsmState.activeRecording &&
        recording.status == RecordingState.idle) {
      _cancelStopTimers();
      _activeGpsSub?.cancel();
      _activeGpsSub = null;
      _gpsLossTimer?.cancel();
      _gpsLossTimer = null;
      _transitionTo(AutoTripFsmState.idle);
      _startCooldown();
      return;
    }

    final speedKmh = point.speedKmh;

    switch (_state) {
      case AutoTripFsmState.activeRecording:
        if (speedKmh < _config.temporaryStopThresholdKmh) {
          // Start stop delay if not already counting
          _stopDelayTimer ??= Timer(_config.temporaryStopDelay, () {
            if (_state == AutoTripFsmState.activeRecording) {
              _transitionTo(AutoTripFsmState.temporaryStop);
              _emit(
                AutoTripLifecycleEvent.markTemporaryStop,
                AutoTripReason.stationaryTimeout,
                detail: 'speed=${speedKmh.toStringAsFixed(1)} km/h',
              );
              _logAnalytics('auto_trip_temporary_stop');
              _startFinishTimer();
            }
          });
        } else if (speedKmh >= _config.resumeSpeedKmh) {
          // Moving — cancel any stop timer
          _stopDelayTimer?.cancel();
          _stopDelayTimer = null;
        }

      case AutoTripFsmState.temporaryStop:
        if (speedKmh >= _config.resumeSpeedKmh) {
          _cancelStopTimers();
          _transitionTo(AutoTripFsmState.activeRecording);
          _emit(
            AutoTripLifecycleEvent.resumeActiveTrip,
            AutoTripReason.resumedMovement,
            detail: 'speed=${speedKmh.toStringAsFixed(1)} km/h',
          );
          _logAnalytics('auto_trip_resumed');
        }

      case AutoTripFsmState.finishCandidate:
        if (speedKmh >= _config.resumeSpeedKmh) {
          _cancelStopTimers();
          _transitionTo(AutoTripFsmState.activeRecording);
          _emit(
            AutoTripLifecycleEvent.resumeActiveTrip,
            AutoTripReason.resumedMovement,
            detail: 'speed=${speedKmh.toStringAsFixed(1)} km/h',
          );
          _logAnalytics('auto_trip_resumed');
        }

      default:
        break;
    }
  }

  void _startFinishTimer() {
    _finishTimer?.cancel();
    _finishTimer = Timer(_config.finishCandidateDelay, () {
      if (_state == AutoTripFsmState.temporaryStop) {
        _transitionTo(AutoTripFsmState.finishCandidate);
        _emit(
          AutoTripLifecycleEvent.finalizeTrip,
          AutoTripReason.stationaryTimeout,
        );
        _logAnalytics('auto_trip_finish_candidate');
        _startFinalizeTimer();
      }
    });
  }

  void _startFinalizeTimer() {
    _finalizeTimer?.cancel();
    _finalizeTimer = Timer(_config.finalizeDelay, () {
      if (_state == AutoTripFsmState.finishCandidate) {
        _doFinalizeTrip(AutoTripReason.finalizeConfirmed);
      }
    });
  }

  Future<void> _doFinalizeTrip(AutoTripReason reason) async {
    if (_state != AutoTripFsmState.finishCandidate &&
        _state != AutoTripFsmState.activeRecording &&
        _state != AutoTripFsmState.temporaryStop) {
      return;
    }
    // Prevent two concurrent finalise calls (e.g. GPS-loss timer + finalize
    // timer firing in close succession before the first await completes).
    if (_finalizing) return;
    _finalizing = true;

    _cancelStopTimers();
    _activeGpsSub?.cancel();
    _activeGpsSub = null;
    _gpsLossTimer?.cancel();
    _gpsLossTimer = null;

    final recording = _ref.read(tripRecordingProvider);

    // Check minimum trip filter for auto-started trips
    final distKm = recording.totalDistanceKm;
    final elapsed = recording.elapsed;
    final isShortTrip =
        distKm * 1000 < _config.minimumAutoTripDistanceMeters ||
        elapsed < _config.minimumAutoTripDuration;

    if (isShortTrip && recording.currentTrip != null) {
      debugPrint(
        '[AutoTripFSM] Short auto trip filtered '
        '(${(distKm * 1000).toStringAsFixed(0)} m, '
        '${elapsed.inSeconds}s)',
      );
      await _ref.read(tripRecordingProvider.notifier).discardTrip();
      _transitionTo(AutoTripFsmState.idle);
      _emit(
        AutoTripLifecycleEvent.discardShortTrip,
        reason,
        detail: 'dist=${(distKm * 1000).toStringAsFixed(0)} m',
      );
      _logAnalytics(
        'auto_trip_false_positive',
        params: {'reason': 'short_trip_filtered'},
      );
    } else {
      await _ref.read(tripRecordingProvider.notifier).stopTrip();
      _transitionTo(AutoTripFsmState.idle);
      _emit(AutoTripLifecycleEvent.finalizeTrip, reason);
      _logAnalytics(
        'auto_trip_completed',
        params: {
          'distance_km': distKm.toStringAsFixed(2),
          'duration_s': elapsed.inSeconds,
        },
      );
    }

    _finalizing = false;
    _startCooldown();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // GPS loss handling
  // ─────────────────────────────────────────────────────────────────────────

  void _resetGpsLossTimer() {
    _gpsLossTimer?.cancel();
    _gpsLossTimer = Timer(_config.gpsLossGrace, () {
      if (_state == AutoTripFsmState.activeRecording ||
          _state == AutoTripFsmState.temporaryStop) {
        debugPrint(
          '[AutoTripFSM] GPS silence exceeded grace period — finalising',
        );
        _transitionTo(AutoTripFsmState.finishCandidate);
        _doFinalizeTrip(AutoTripReason.gpsLoss);
      }
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Manual stop override (called by UI)
  // ─────────────────────────────────────────────────────────────────────────

  /// Called when the user manually stops a trip.
  ///
  /// Finalises immediately and starts cooldown.
  /// The actual trip save is performed by [TripRecordingViewModel.stopTrip].
  void onManualStop() {
    if (_state == AutoTripFsmState.idle) return;

    _cancelStopTimers();
    _verifySession?.cancel();
    _activeGpsSub?.cancel();
    _activeGpsSub = null;
    _gpsLossTimer?.cancel();
    _gpsLossTimer = null;

    _transitionTo(AutoTripFsmState.idle);
    _emit(AutoTripLifecycleEvent.finalizeTrip, AutoTripReason.manualStop);
    _logAnalytics('auto_trip_completed', params: {'trigger': 'manual_stop'});
    _startCooldown();
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Cooldown
  // ─────────────────────────────────────────────────────────────────────────

  void _startCooldown() {
    _inCooldown = true;
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer(_config.restartCooldown, () {
      _inCooldown = false;
      debugPrint('[AutoTripFSM] Cooldown expired — ready for detection');
    });
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────────────

  void _cancelStopTimers() {
    _stopDelayTimer?.cancel();
    _stopDelayTimer = null;
    _finishTimer?.cancel();
    _finishTimer = null;
    _finalizeTimer?.cancel();
    _finalizeTimer = null;
  }

  void _transitionTo(AutoTripFsmState next) {
    debugPrint('[AutoTripFSM] $_state → $next');
    _state = next;
  }

  void _emit(
    AutoTripLifecycleEvent event,
    AutoTripReason reason, {
    String? detail,
  }) {
    final decision = AutoTripDecision(
      event: event,
      reason: reason,
      fromState: _state,
      toState: _state, // already transitioned before emit
      detail: detail,
    );
    debugPrint('[AutoTripFSM] $decision');
    if (!_decisionController.isClosed) {
      _decisionController.add(decision);
    }
  }

  void _logAnalytics(String eventName, {Map<String, Object>? params}) {
    FirebaseAnalytics.instance
        .logEvent(name: eventName, parameters: params)
        .catchError((Object _) {}); // Never let analytics crash detection
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Dispose
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    _disposed = true;
    _activitySub?.cancel();
    _activeGpsSub?.cancel();
    _verifySession?.cancel();
    _cancelStopTimers();
    _cooldownTimer?.cancel();
    _gpsLossTimer?.cancel();
    await _decisionController.close();
    debugPrint('[AutoTripFSM] Disposed');
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Riverpod provider
// ─────────────────────────────────────────────────────────────────────────────

final autoTripLifecycleControllerProvider =
    Provider<AutoTripLifecycleController>((ref) {
      final controller = AutoTripLifecycleController(ref: ref);
      ref.onDispose(controller.dispose);
      return controller;
    });

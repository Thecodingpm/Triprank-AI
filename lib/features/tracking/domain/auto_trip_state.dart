library;

/// Chunk 5 — Automatic Trip State Machine
///
/// Explicit FSM states and lifecycle output events for the auto-trip system.

// ─────────────────────────────────────────────────────────────────────────────
// States
// ─────────────────────────────────────────────────────────────────────────────

/// All possible states of the auto-trip FSM.
///
/// Manual trips bypass this machine entirely and live only in
/// [TripRecordingState].
enum AutoTripFsmState {
  /// No active or pending detection.
  /// The native activity service is running at low power.
  idle,

  /// An inVehicle activity event was received.
  /// A short GPS verification window is open — NO trip record exists yet.
  probableDrive,

  /// GPS verification succeeded. Trip initialisation is in progress.
  /// Transitional — moves to [activeRecording] once the viewmodel confirms.
  confirmedDrive,

  /// A trip is actively being recorded.
  activeRecording,

  /// The vehicle has been stationary for a short period (e.g. red light).
  /// The trip is NOT ended. A resume timer is running.
  temporaryStop,

  /// The vehicle has been stopped long enough to be a parking candidate.
  /// A finalise timer is counting down. Movement still cancels it.
  finishCandidate,
}

// ─────────────────────────────────────────────────────────────────────────────
// Output (lifecycle) events emitted by the FSM
// ─────────────────────────────────────────────────────────────────────────────

/// Reason codes that accompany [AutoTripLifecycleEvent]s for debugging.
enum AutoTripReason {
  nativeInVehicle,
  gpsSpeedConfirmed,
  verificationTimeout,
  verificationGpsFailed,
  activityChangedToWalking,
  activityChangedToStill,
  stationaryTimeout,
  manualStop,
  manualStart,
  gpsUnavailable,
  permissionRevoked,
  duplicateEvent,
  cooldown,
  fsmDisabled,
  gpsLoss,
  nativeExitEvent,
  shortTripFiltered,
  resumedMovement,
  finalizeConfirmed,
  appRestart,
}

/// Events the FSM emits to signal lifecycle decisions.
///
/// Consumers (e.g. [DriveDetectionCoordinator]) act on these.
enum AutoTripLifecycleEvent {
  /// Start a temporary bounded GPS stream to verify probable drive.
  beginGpsVerification,

  /// Abort the verification GPS stream without starting a trip.
  cancelGpsVerification,

  /// Call [TripRecordingViewModel.startTrip] with source = autoDetected.
  beginTripRecording,

  /// Mark the current trip as temporarily stopped (e.g. traffic light).
  markTemporaryStop,

  /// Resume active recording from TEMPORARY_STOP.
  resumeActiveTrip,

  /// Finalise the current trip — call [TripRecordingViewModel.stopTrip].
  finalizeTrip,

  /// Discard an auto-started trip that was too short.
  discardShortTrip,

  /// Return to idle — start cooldown timer.
  returnToIdle,
}

/// Emitted by the FSM on each decision point.
class AutoTripDecision {
  const AutoTripDecision({
    required this.event,
    required this.reason,
    required this.fromState,
    required this.toState,
    this.detail,
  });

  final AutoTripLifecycleEvent event;
  final AutoTripReason reason;
  final AutoTripFsmState fromState;
  final AutoTripFsmState toState;

  /// Optional free-form detail string (never contains raw coordinates).
  final String? detail;

  @override
  String toString() =>
      '[AutoTrip] $fromState → $toState  '
      'event=$event reason=$reason'
      '${detail != null ? '  ($detail)' : ''}';
}

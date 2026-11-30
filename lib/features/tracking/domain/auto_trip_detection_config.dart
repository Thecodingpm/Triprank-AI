library;

/// Chunk 5 — Automatic Trip State Machine
///
/// Central configuration for all auto-trip detection thresholds.
/// No magic numbers should exist outside this file.
///
/// All durations and distances are tunable via Remote Config overrides
/// (see [AutoTripDetectionConfig.fromRemoteConfig]).
/// Defaults work correctly without any network access.

class AutoTripDetectionConfig {
  const AutoTripDetectionConfig({
    this.gpsVerificationWindow = const Duration(seconds: 45),
    this.minimumVerificationSamples = 3,
    this.minimumSpeedKmh = 15.0,
    this.minimumConsecutiveSpeedSamples = 2,
    this.cityMinimumSpeedKmh = 10.0,
    this.cityMinimumDisplacementMeters = 40.0,
    this.cityMinimumElapsedBeforeConfirm = const Duration(seconds: 15),
    this.cityMinimumMovingSamples = 3,
    this.preTripBufferMaxAge = const Duration(seconds: 120),
    this.maxAccuracyMeters = 30.0,
    this.minimumDisplacementMeters = 50.0,
    this.minimumElapsedBeforeConfirm = const Duration(seconds: 10),
    this.temporaryStopThresholdKmh = 5.0,
    this.temporaryStopDelay = const Duration(seconds: 60),
    this.resumeSpeedKmh = 12.0,
    this.finishCandidateDelay = const Duration(minutes: 4),
    this.finalizeDelay = const Duration(seconds: 30),
    this.restartCooldown = const Duration(minutes: 3),
    this.minimumAutoTripDistanceMeters = 150.0,
    this.minimumAutoTripDuration = const Duration(minutes: 1),
    this.gpsLossGrace = const Duration(minutes: 3),
  });

  /// How long the GPS verification window lasts before timing out.
  final Duration gpsVerificationWindow;

  /// Minimum number of GPS samples needed during verification.
  final int minimumVerificationSamples;

  /// Minimum speed (km/h) required during verification to confirm driving.
  final double minimumSpeedKmh;

  /// Number of consecutive samples that must exceed [minimumSpeedKmh].
  final int minimumConsecutiveSpeedSamples;

  /// City-tier minimum speed (km/h) for stop-and-go urban driving.
  final double cityMinimumSpeedKmh;

  /// City-tier minimum total displacement (m) during verification.
  final double cityMinimumDisplacementMeters;

  /// City-tier minimum elapsed time before confirming stop-and-go driving.
  final Duration cityMinimumElapsedBeforeConfirm;

  /// City-tier minimum non-consecutive samples exceeding [cityMinimumSpeedKmh].
  final int cityMinimumMovingSamples;

  /// Maximum age of GPS points retained in the pre-trip rolling buffer.
  final Duration preTripBufferMaxAge;

  /// Maximum horizontal accuracy (m) for a GPS sample to count.
  final double maxAccuracyMeters;

  /// Minimum total displacement (m) during the verification window.
  final double minimumDisplacementMeters;

  /// Minimum elapsed time of movement before confirming.
  final Duration minimumElapsedBeforeConfirm;

  /// Speed below which a trip is considered stopped (km/h).
  final double temporaryStopThresholdKmh;

  /// How long the vehicle must be stopped before TEMPORARY_STOP is declared.
  final Duration temporaryStopDelay;

  /// Speed above which the vehicle is considered resumed (km/h).
  final double resumeSpeedKmh;

  /// How long the vehicle must be in TEMPORARY_STOP before moving to FINISH_CANDIDATE.
  final Duration finishCandidateDelay;

  /// Additional wait in FINISH_CANDIDATE before actually finalising.
  final Duration finalizeDelay;

  /// Cooldown after any trip end (manual stop, false positive, auto-complete)
  /// before native events can restart detection.
  final Duration restartCooldown;

  /// Minimum distance (m) an auto-started trip must cover before being saved.
  /// Trips shorter than this are silently discarded to avoid false positives.
  final double minimumAutoTripDistanceMeters;

  /// Minimum duration an auto-started trip must last before being saved.
  final Duration minimumAutoTripDuration;

  /// How long GPS signal can be absent during an active trip before finalising.
  final Duration gpsLossGrace;

  /// Default production configuration.
  static const defaults = AutoTripDetectionConfig();

  /// Override with numeric values sourced from Firebase Remote Config.
  /// Falls back to [defaults] for any key that is missing or invalid.
  static AutoTripDetectionConfig fromRemoteValues({
    double? minSpeedKmh,
    int? verifySeconds,
    int? stopSeconds,
    int? finishSeconds,
  }) {
    return AutoTripDetectionConfig(
      minimumSpeedKmh: minSpeedKmh ?? defaults.minimumSpeedKmh,
      gpsVerificationWindow: verifySeconds != null
          ? Duration(seconds: verifySeconds)
          : defaults.gpsVerificationWindow,
      temporaryStopDelay: stopSeconds != null
          ? Duration(seconds: stopSeconds)
          : defaults.temporaryStopDelay,
      finishCandidateDelay: finishSeconds != null
          ? Duration(seconds: finishSeconds)
          : defaults.finishCandidateDelay,
    );
  }
}

/// Remote Config keys for optional overrides.
class AutoTripRemoteConfigKeys {
  static const minSpeedKmh = 'auto_trip_min_speed_kmh';
  static const verifySeconds = 'auto_trip_verify_seconds';
  static const stopSeconds = 'auto_trip_stop_seconds';
  static const finishSeconds = 'auto_trip_finish_seconds';
  static const fsmEnabled = 'auto_trip_fsm_enabled';
}

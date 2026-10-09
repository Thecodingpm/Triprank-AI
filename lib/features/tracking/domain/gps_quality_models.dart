library;

/// Chunk 6 — GPS Quality Pipeline: Data Models
///
/// Defines three clean data types:
///   [RawGpsSample]   — normalised platform position with all available fields
///   [CleanGpsSample] — validated, filtered, annotated output of the pipeline
///   [TopSpeedObservation] — evidence record for a top-speed candidate

import 'package:equatable/equatable.dart';
import 'gps_quality_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RAW GPS SAMPLE
// ─────────────────────────────────────────────────────────────────────────────

/// Normalised raw GPS position as reported by the platform (Geolocator).
///
/// Only fields actually available from Geolocator are included.
/// Fields unavailable on a given platform arrive as `null`.
class RawGpsSample extends Equatable {
  final double latitude;
  final double longitude;
  final double altitudeMeters;
  final DateTime timestamp;

  /// Horizontal position accuracy in metres (1σ). Available on both platforms.
  final double horizontalAccuracyMeters;

  /// Platform-reported speed in m/s. May be negative (platform bug) → clamp.
  final double? speedMps;

  /// Platform speed-accuracy in m/s (Android only; null on iOS).
  final double? speedAccuracyMps;

  /// Compass bearing, degrees 0–360. Unreliable at very low speeds.
  final double? headingDegrees;

  /// Altitude accuracy (metres). Android only; null on iOS.
  final double? altitudeAccuracyMeters;

  const RawGpsSample({
    required this.latitude,
    required this.longitude,
    required this.altitudeMeters,
    required this.timestamp,
    required this.horizontalAccuracyMeters,
    this.speedMps,
    this.speedAccuracyMps,
    this.headingDegrees,
    this.altitudeAccuracyMeters,
  });

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    altitudeMeters,
    timestamp,
    horizontalAccuracyMeters,
    speedMps,
    speedAccuracyMps,
    headingDegrees,
    altitudeAccuracyMeters,
  ];
}

// ─────────────────────────────────────────────────────────────────────────────
// CLEAN GPS SAMPLE
// ─────────────────────────────────────────────────────────────────────────────

/// Validated, filtered and annotated GPS sample emitted by [GpsQualityPipeline].
///
/// Raw coordinates are preserved for debugging without polluting persistence.
/// Consumers should use [latitude]/[longitude] (Kalman-filtered) and
/// [trustedSpeedMps] for metrics, [displaySpeedMps] for UI display.
class CleanGpsSample extends Equatable {
  // ── Filtered position ──────────────────────────────────────────────────────
  final double latitude;
  final double longitude;
  final double altitudeMeters;
  final DateTime timestamp;

  // ── Raw position (debug/diagnostics only) ─────────────────────────────────
  final double rawLatitude;
  final double rawLongitude;

  // ── Speed hierarchy ────────────────────────────────────────────────────────
  /// Raw speed from platform (m/s). May be null if unavailable.
  final double? rawSpeedMps;

  /// Best trusted speed estimate (m/s) after hierarchy + validation.
  ///   1. Platform speed (if available and plausible)
  ///   2. Derived from clean position delta/time
  ///   3. Previous stable speed if current sample temporarily unreliable
  final double trustedSpeedMps;

  /// EMA-smoothed speed for UI display (m/s). Not used for metrics.
  final double displaySpeedMps;

  // ── Distance ───────────────────────────────────────────────────────────────
  /// Clean distance contributed by this point (metres). Zero if stationary/noise.
  final double distanceIncrementMeters;

  // ── Heading ────────────────────────────────────────────────────────────────
  /// Stabilised heading (degrees 0–360). Held from last valid heading when
  /// speed is below heading-minimum threshold.
  final double headingDegrees;

  // ── Quality metadata ───────────────────────────────────────────────────────
  final double horizontalAccuracyMeters;
  final GpsQuality quality;

  /// Confidence in [trustedSpeedMps] [0–1].
  final double speedConfidence;

  /// True when vehicle is detected as stationary — distance is zeroed.
  final bool isStationary;

  /// True when stationary lock is engaged — display speed is strictly 0 km/h.
  final bool isStationaryLocked;

  /// True when a GPS gap was detected before this sample.
  final bool afterGpsGap;

  /// Non-null only when the raw sample was rejected.
  final GpsRejectionReason rejectionReason;

  /// True if this point should be persisted to route geometry.
  final bool persistToRoute;

  const CleanGpsSample({
    required this.latitude,
    required this.longitude,
    required this.altitudeMeters,
    required this.timestamp,
    required this.rawLatitude,
    required this.rawLongitude,
    this.rawSpeedMps,
    required this.trustedSpeedMps,
    required this.displaySpeedMps,
    required this.distanceIncrementMeters,
    required this.headingDegrees,
    required this.horizontalAccuracyMeters,
    required this.quality,
    required this.speedConfidence,
    required this.isStationary,
    this.isStationaryLocked = false,
    this.afterGpsGap = false,
    this.rejectionReason = GpsRejectionReason.none,
    required this.persistToRoute,
  });

  bool get isRejected => rejectionReason != GpsRejectionReason.none;

  double get trustedSpeedKmh => trustedSpeedMps * 3.6;
  double get displaySpeedKmh => displaySpeedMps * 3.6;

  @override
  List<Object?> get props => [
    latitude,
    longitude,
    timestamp,
    trustedSpeedMps,
    distanceIncrementMeters,
    headingDegrees,
    quality,
    rejectionReason,
  ];
}

// ─────────────────────────────────────────────────────────────────────────────
// TOP SPEED OBSERVATION
// ─────────────────────────────────────────────────────────────────────────────

/// Evidence record for a confirmed top-speed candidate.
///
/// A candidate is only promoted to confirmed top speed when
/// [confidence] >= [GpsQualityConfig.topSpeedMinimumConfidence].
class TopSpeedObservation extends Equatable {
  final double speedKmh;
  final DateTime timestamp;

  /// Number of consecutive readings that supported this speed.
  final int supportingSampleCount;

  /// Composite confidence score [0–1].
  final double confidence;

  /// Whether this observation has been confirmed as the session top speed.
  final bool isConfirmed;

  const TopSpeedObservation({
    required this.speedKmh,
    required this.timestamp,
    required this.supportingSampleCount,
    required this.confidence,
    required this.isConfirmed,
  });

  @override
  List<Object?> get props => [
    speedKmh,
    timestamp,
    supportingSampleCount,
    confidence,
    isConfirmed,
  ];
}

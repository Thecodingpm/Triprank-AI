import 'dart:math' as math;

import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';

/// Freshness state of a friend's live presence coordinate.
enum PresenceFreshness {
  /// Fresh presence received within the last 15 seconds.
  fresh,

  /// Aging presence received between 15 and 60 seconds ago.
  aging,

  /// Stale presence older than 60 seconds (or missing).
  stale,
}

/// Centralized constants for Drive Together destination progress and arrival detection.
abstract final class DriveTogetherArrivalConstants {
  /// Radius in metres around destination to consider candidate arrival (~100m).
  static const double arrivalRadiusMeters = 100.0;

  /// Speed threshold below which the vehicle is considered stopped/parking (~7.0 km/h).
  static const double lowMovementSpeedKmh = 7.0;

  /// Minimum sustained duration in seconds required to confirm arrival (15 seconds).
  static const Duration sustainedArrivalDuration = Duration(seconds: 15);

  /// Maximum acceptable GPS horizontal accuracy before rejecting sample as noisy (35m).
  static const double maxGpsAccuracyMeters = 35.0;

  /// Maximum acceptable sample age before rejecting sample as stale (10 seconds).
  static const Duration maxGpsSampleAge = Duration(seconds: 10);

  /// Presence freshness boundaries
  static const Duration freshThreshold = Duration(seconds: 15);
  static const Duration staleThreshold = Duration(seconds: 60);
}

/// Calculates geodesic distance between two latitude/longitude points in metres
/// using the standard Haversine spherical formula.
double calculateDistanceMeters(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  if (lat1.isNaN || lon1.isNaN || lat2.isNaN || lon2.isNaN) return 0.0;
  const earthRadiusMeters = 6371000.0;
  final dLat = (lat2 - lat1) * math.pi / 180.0;
  final dLon = (lon2 - lon1) * math.pi / 180.0;
  final rLat1 = lat1 * math.pi / 180.0;
  final rLat2 = lat2 * math.pi / 180.0;

  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rLat1) *
          math.cos(rLat2) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusMeters * c;
}

/// Evaluates presence freshness based on timestamp against [now].
PresenceFreshness evaluatePresenceFreshness(DateTime? updatedAt, DateTime now) {
  if (updatedAt == null) return PresenceFreshness.stale;
  final age = now.difference(updatedAt);
  if (age < Duration.zero) return PresenceFreshness.fresh;
  if (age <= DriveTogetherArrivalConstants.freshThreshold) {
    return PresenceFreshness.fresh;
  }
  if (age <= DriveTogetherArrivalConstants.staleThreshold) {
    return PresenceFreshness.aging;
  }
  return PresenceFreshness.stale;
}

/// Derived progress state for a session participant.
///
/// Computed client-side without expensive repetitive Firestore writes.
class DriveTogetherParticipantProgress {
  final String userId;
  final DriveTogetherParticipantState state;

  /// Approximate remaining straight-line distance to destination in metres.
  /// Null if session is Just Drive (no destination), participant is already
  /// arrived, or their location presence is stale/unavailable.
  final double? distanceMeters;

  final bool isArrived;
  final PresenceFreshness freshness;
  final DateTime? lastSeenAt;
  final double? speedKmh;

  const DriveTogetherParticipantProgress({
    required this.userId,
    required this.state,
    this.distanceMeters,
    required this.isArrived,
    required this.freshness,
    this.lastSeenAt,
    this.speedKmh,
  });

  /// User-facing formatted distance string (e.g. '1.2 km', '850 m', '0.8 mi').
  String formatDistance({bool isMetric = true}) {
    if (isArrived) return 'Arrived';
    if (distanceMeters == null) {
      return freshness == PresenceFreshness.stale ? 'Offline' : '--';
    }
    final meters = distanceMeters!;
    if (isMetric) {
      if (meters >= 1000) {
        return '${(meters / 1000).toStringAsFixed(1)} km';
      }
      return '${meters.round()} m';
    } else {
      final miles = meters * 0.000621371;
      return '${miles.toStringAsFixed(1)} mi';
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriveTogetherParticipantProgress &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          state == other.state &&
          distanceMeters == other.distanceMeters &&
          isArrived == other.isArrived &&
          freshness == other.freshness;

  @override
  int get hashCode =>
      Object.hash(userId, state, distanceMeters, isArrived, freshness);
}

/// Derives progress for all participants in a session using current presence data.
List<DriveTogetherParticipantProgress> deriveGroupProgress({
  required DriveTogetherSession session,
  required List<DriveTogetherParticipant> participants,
  required List<FriendPresence> presenceList,
  required DateTime now,
}) {
  final destination = session.destination;
  final presenceByUid = {
    for (final p in presenceList) p.uid: p,
  };

  final result = <DriveTogetherParticipantProgress>[];

  for (final participant in participants) {
    if (!participant.isGroupActive) continue;

    final presence = presenceByUid[participant.userId];
    final isArrived = participant.state == DriveTogetherParticipantState.arrived;
    final freshness = evaluatePresenceFreshness(presence?.updatedAt, now);

    double? distance;
    if (destination != null && !isArrived && freshness != PresenceFreshness.stale && presence != null) {
      distance = calculateDistanceMeters(
        presence.latitude,
        presence.longitude,
        destination.latitude,
        destination.longitude,
      );
    }

    result.add(
      DriveTogetherParticipantProgress(
        userId: participant.userId,
        state: participant.state,
        distanceMeters: distance,
        isArrived: isArrived,
        freshness: freshness,
        lastSeenAt: presence?.updatedAt,
        speedKmh: presence?.speedKmh,
      ),
    );
  }

  return result;
}

/// Conservative, clean-GPS arrival detector.
///
/// Prevents false triggers from transient GPS hops, noisy multi-path samples,
/// or highway fly-bys by requiring sustained proximity and low speed.
class DriveTogetherArrivalDetector {
  final double arrivalRadiusMeters;
  final double lowMovementSpeedKmh;
  final Duration sustainedArrivalDuration;
  final double maxGpsAccuracyMeters;
  final Duration maxGpsSampleAge;

  DateTime? _candidateStartTime;
  bool _hasConfirmedArrival = false;

  DriveTogetherArrivalDetector({
    this.arrivalRadiusMeters = DriveTogetherArrivalConstants.arrivalRadiusMeters,
    this.lowMovementSpeedKmh = DriveTogetherArrivalConstants.lowMovementSpeedKmh,
    this.sustainedArrivalDuration = DriveTogetherArrivalConstants.sustainedArrivalDuration,
    this.maxGpsAccuracyMeters = DriveTogetherArrivalConstants.maxGpsAccuracyMeters,
    this.maxGpsSampleAge = DriveTogetherArrivalConstants.maxGpsSampleAge,
  });

  bool get hasConfirmedArrival => _hasConfirmedArrival;
  DateTime? get candidateStartTime => _candidateStartTime;

  /// Resets detector state (e.g. when session ends or restarts).
  void reset() {
    _candidateStartTime = null;
    _hasConfirmedArrival = false;
  }

  /// Evaluates an incoming clean GPS sample.
  ///
  /// Returns `true` exactly when sustained arrival criteria have been fulfilled.
  bool evaluateSample({
    required double latitude,
    required double longitude,
    required double speedKmh,
    double? accuracyMeters,
    DateTime? sampleTimestamp,
    required DriveTogetherDestination? destination,
    required DateTime now,
  }) {
    if (_hasConfirmedArrival) return false;
    if (destination == null) {
      _candidateStartTime = null;
      return false;
    }

    // 1. Reject invalid coordinates
    if (!DriveTogetherDestination.isValidCoordinate(latitude, longitude)) {
      _candidateStartTime = null;
      return false;
    }

    // 2. Reject noisy GPS fixes if accuracy metric is present
    if (accuracyMeters != null && (accuracyMeters.isNaN || accuracyMeters > maxGpsAccuracyMeters)) {
      _candidateStartTime = null;
      return false;
    }

    // 3. Reject stale samples
    if (sampleTimestamp != null) {
      final sampleAge = now.difference(sampleTimestamp);
      if (sampleAge > maxGpsSampleAge || sampleAge < -const Duration(seconds: 2)) {
        _candidateStartTime = null;
        return false;
      }
    }

    // 4. Calculate straight-line distance
    final distance = calculateDistanceMeters(
      latitude,
      longitude,
      destination.latitude,
      destination.longitude,
    );

    // 5. Must be within arrival radius
    if (distance > arrivalRadiusMeters) {
      _candidateStartTime = null;
      return false;
    }

    // 6. Must be stopped or moving slowly (parking/idling)
    if (speedKmh > lowMovementSpeedKmh) {
      _candidateStartTime = null;
      return false;
    }

    // Proximity + low speed condition satisfied
    if (_candidateStartTime == null) {
      _candidateStartTime = now;
      return false;
    }

    final sustainedDuration = now.difference(_candidateStartTime!);
    if (sustainedDuration >= sustainedArrivalDuration) {
      _hasConfirmedArrival = true;
      return true;
    }

    return false;
  }
}

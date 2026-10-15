import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';

/// Centralized eligibility rules for Drive Together social highlights.
/// Prevents short, partial, or trivial drives (e.g. driving 200m with 0 brakes)
/// from unfairly receiving driving quality awards.
abstract final class DriveTogetherRecapEligibility {
  /// Minimum distance required to qualify for driving highlights (1.0 km).
  static const double minDistanceKm = 1.0;

  /// Minimum trip duration required to qualify for driving highlights (2 minutes).
  static const Duration minDuration = Duration(minutes: 2);

  /// Checks if a participant result meets minimum telemetry requirements.
  static bool isEligible(DriveTogetherParticipantResult result) {
    if (!result.hasValidTrip) return false;
    if (result.distanceKm < minDistanceKm) return false;
    if (result.duration < minDuration) return false;
    final index = result.driverIndex;
    if (index == null || index.isNaN || index <= 0) return false;
    return true;
  }
}

/// A derived, privacy-safe participant summary for a completed Drive Together session.
class DriveTogetherParticipantResult {
  final String userId;
  final String? tripId;
  final String displayName;
  final String avatarId;
  final double? driverIndex; // 0 - 100 canonical score
  final double distanceKm;
  final Duration duration;
  final double averageSpeedKmh;
  final int hardBrakingCount;
  final int hardAccelerationCount;
  final int hardCornerCount;
  final DriveTogetherParticipantState state;
  final bool isArrived;
  final bool isFinished;
  final bool hasValidTrip;

  const DriveTogetherParticipantResult({
    required this.userId,
    this.tripId,
    required this.displayName,
    this.avatarId = 'img1',
    this.driverIndex,
    this.distanceKm = 0.0,
    this.duration = Duration.zero,
    this.averageSpeedKmh = 0.0,
    this.hardBrakingCount = 0,
    this.hardAccelerationCount = 0,
    this.hardCornerCount = 0,
    required this.state,
    required this.isArrived,
    required this.isFinished,
    required this.hasValidTrip,
  });

  /// Total harsh driving events count.
  int get totalHarshEvents =>
      hardBrakingCount + hardAccelerationCount + hardCornerCount;

  /// Normalized harsh event rate per 10 km (fair comparison across different distances).
  double get harshEventsPer10Km =>
      distanceKm > 0 ? (totalHarshEvents / distanceKm) * 10.0 : 0.0;

  /// Normalized hard braking event rate per 10 km.
  double get hardBrakesPer10Km =>
      distanceKm > 0 ? (hardBrakingCount / distanceKm) * 10.0 : 0.0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DriveTogetherParticipantResult &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          tripId == other.tripId &&
          displayName == other.displayName &&
          avatarId == other.avatarId &&
          driverIndex == other.driverIndex &&
          distanceKm == other.distanceKm &&
          duration == other.duration &&
          state == other.state &&
          hasValidTrip == other.hasValidTrip;

  @override
  int get hashCode => Object.hash(
        userId,
        tripId,
        displayName,
        avatarId,
        driverIndex,
        distanceKm,
        duration,
        state,
        hasValidTrip,
      );
}

/// The types of quality highlights recognized after a Drive Together session.
/// Drive Together is social convoy driving, NEVER racing: no top speed or fastest
/// arrival highlights are permitted.
enum DriveTogetherHighlightType {
  bestDriverIndex,
  smoothestDrive,
  fewestHardBrakes,
}

/// Represents an earned quality achievement in the session recap.
class DriveTogetherHighlight {
  final DriveTogetherHighlightType type;
  final String title;
  final String description;
  final List<String> winnerUserIds;
  final List<String> winnerNames;
  final String metricValueLabel;

  const DriveTogetherHighlight({
    required this.type,
    required this.title,
    required this.description,
    required this.winnerUserIds,
    required this.winnerNames,
    required this.metricValueLabel,
  });

  bool get isTie => winnerUserIds.length > 1;

  String get formattedWinners =>
      winnerNames.isEmpty ? 'Unknown' : winnerNames.join(' & ');
}

/// Derives driving quality highlights deterministically from participants.
List<DriveTogetherHighlight> deriveDriveTogetherHighlights(
  List<DriveTogetherParticipantResult> results,
) {
  final eligible =
      results.where(DriveTogetherRecapEligibility.isEligible).toList();
  if (eligible.isEmpty) return const [];

  final highlights = <DriveTogetherHighlight>[];

  // 1. Best Driver Index (highest canonical driver score)
  double maxIndex = -1.0;
  for (final p in eligible) {
    final idx = p.driverIndex!;
    if (idx > maxIndex) maxIndex = idx;
  }
  if (maxIndex > 0) {
    final winners = eligible
        .where((p) => (p.driverIndex! - maxIndex).abs() < 0.01)
        .toList();
    highlights.add(
      DriveTogetherHighlight(
        type: DriveTogetherHighlightType.bestDriverIndex,
        title: 'Best Driver Index',
        description: winners.length > 1
            ? 'Tied for highest overall driving quality'
            : 'Highest overall driving quality across the convoy',
        winnerUserIds: winners.map((w) => w.userId).toList(),
        winnerNames: winners.map((w) => w.displayName).toList(),
        metricValueLabel: '${maxIndex.round()} pts',
      ),
    );
  }

  // 2. Smoothest Drive (lowest normalized harsh events per 10 km)
  double minHarshRate = double.infinity;
  for (final p in eligible) {
    final rate = p.harshEventsPer10Km;
    if (rate < minHarshRate) minHarshRate = rate;
  }
  if (minHarshRate.isFinite) {
    final winners = eligible
        .where((p) => (p.harshEventsPer10Km - minHarshRate).abs() < 0.05)
        .toList();
    highlights.add(
      DriveTogetherHighlight(
        type: DriveTogetherHighlightType.smoothestDrive,
        title: 'Smoothest Drive',
        description: winners.length > 1
            ? 'Tied for fewest harsh maneuvers per 10 km'
            : 'Fewest harsh maneuvers per 10 km driven',
        winnerUserIds: winners.map((w) => w.userId).toList(),
        winnerNames: winners.map((w) => w.displayName).toList(),
        metricValueLabel: minHarshRate == 0
            ? '0 harsh events'
            : '${minHarshRate.toStringAsFixed(1)} / 10km',
      ),
    );
  }

  // 3. Fewest Hard Brakes (lowest normalized hard brakes per 10 km)
  double minBrakesRate = double.infinity;
  for (final p in eligible) {
    final rate = p.hardBrakesPer10Km;
    if (rate < minBrakesRate) minBrakesRate = rate;
  }
  if (minBrakesRate.isFinite) {
    final winners = eligible
        .where((p) => (p.hardBrakesPer10Km - minBrakesRate).abs() < 0.05)
        .toList();
    highlights.add(
      DriveTogetherHighlight(
        type: DriveTogetherHighlightType.fewestHardBrakes,
        title: 'Fewest Hard Brakes',
        description: winners.length > 1
            ? 'Tied for the most controlled, gradual braking'
            : 'Most controlled, gradual braking throughout the drive',
        winnerUserIds: winners.map((w) => w.userId).toList(),
        winnerNames: winners.map((w) => w.displayName).toList(),
        metricValueLabel: minBrakesRate == 0
            ? '0 hard brakes'
            : '${minBrakesRate.toStringAsFixed(1)} / 10km',
      ),
    );
  }

  return highlights;
}

/// Complete recap model for a completed or terminated Drive Together session.
class DriveTogetherRecap {
  final DriveTogetherSession session;
  final List<DriveTogetherParticipantResult> results;
  final List<DriveTogetherHighlight> highlights;

  const DriveTogetherRecap({
    required this.session,
    required this.results,
    required this.highlights,
  });

  factory DriveTogetherRecap.derive({
    required DriveTogetherSession session,
    required List<DriveTogetherParticipantResult> results,
  }) {
    return DriveTogetherRecap(
      session: session,
      results: results,
      highlights: deriveDriveTogetherHighlights(results),
    );
  }

  bool get isJustDrive => session.destination == null;

  int get completedParticipantsCount =>
      results.where((r) => r.isFinished || r.isArrived).length;

  double get totalGroupDistanceKm =>
      results.fold(0.0, (sum, r) => sum + r.distanceKm);

  Duration get longestDuration => results.fold(
        Duration.zero,
        (max, r) => r.duration > max ? r.duration : max,
      );

  double? get averageDriverIndex {
    final scored =
        results.where((r) => r.driverIndex != null && r.driverIndex! > 0);
    if (scored.isEmpty) return null;
    final total = scored.fold(0.0, (sum, r) => sum + r.driverIndex!);
    return total / scored.length;
  }
}

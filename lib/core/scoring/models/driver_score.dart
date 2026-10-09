import 'package:equatable/equatable.dart';

// ─── Driver Level ─────────────────────────────────────────────
enum DriverLevel {
  beginner,
  intermediate,
  advanced,
  expert,
  proDriver;

  String get label {
    switch (this) {
      case DriverLevel.beginner:
        return 'Beginner';
      case DriverLevel.intermediate:
        return 'Intermediate';
      case DriverLevel.advanced:
        return 'Advanced';
      case DriverLevel.expert:
        return 'Expert';
      case DriverLevel.proDriver:
        return 'Pro Driver';
    }
  }

  String get emoji {
    switch (this) {
      case DriverLevel.beginner:
        return '🔰';
      case DriverLevel.intermediate:
        return '🚗';
      case DriverLevel.advanced:
        return '🏎️';
      case DriverLevel.expert:
        return '🏅';
      case DriverLevel.proDriver:
        return '🏆';
    }
  }

  /// Minimum overall score threshold for this level.
  double get minScore {
    switch (this) {
      case DriverLevel.beginner:
        return 0;
      case DriverLevel.intermediate:
        return 40;
      case DriverLevel.advanced:
        return 60;
      case DriverLevel.expert:
        return 80;
      case DriverLevel.proDriver:
        return 92;
    }
  }

  /// Resolve a [DriverLevel] from an overall driver score (0-100).
  static DriverLevel fromScore(double score) {
    if (score >= DriverLevel.proDriver.minScore) return DriverLevel.proDriver;
    if (score >= DriverLevel.expert.minScore) return DriverLevel.expert;
    if (score >= DriverLevel.advanced.minScore) return DriverLevel.advanced;
    if (score >= DriverLevel.intermediate.minScore) {
      return DriverLevel.intermediate;
    }
    return DriverLevel.beginner;
  }
}

// ─── Trip Score Breakdown ─────────────────────────────────────
/// Score produced for a single trip using the weighted formula:
///
/// ```
/// TripScore = SmoothDriving × 40%
///           + SafeBraking   × 25%
///           + SmoothAccel   × 20%
///           + Stability     × 15%
/// ```
class TripScore extends Equatable {
  /// Smooth driving component (0-100).
  final double smoothDriving;

  /// Safe braking component (0-100).
  final double safeBraking;

  /// Smooth acceleration component (0-100).
  final double smoothAcceleration;

  /// Stability component (0-100).
  final double stability;

  /// Weighted overall trip score (0-100).
  final double overall;

  /// Grade letter (A+, A, B+, B, C, D, F).
  final String grade;

  /// Level for this single trip.
  final DriverLevel level;

  const TripScore({
    required this.smoothDriving,
    required this.safeBraking,
    required this.smoothAcceleration,
    required this.stability,
    required this.overall,
    required this.grade,
    required this.level,
  });

  static const empty = TripScore(
    smoothDriving: 0,
    safeBraking: 0,
    smoothAcceleration: 0,
    stability: 0,
    overall: 0,
    grade: 'F',
    level: DriverLevel.beginner,
  );

  Map<String, dynamic> toMap() => {
    'smoothDriving': smoothDriving,
    'safeBraking': safeBraking,
    'smoothAcceleration': smoothAcceleration,
    'stability': stability,
    'overall': overall,
    'grade': grade,
    'level': level.index,
  };

  factory TripScore.fromMap(Map<String, dynamic> map) {
    return TripScore(
      smoothDriving: (map['smoothDriving'] as num).toDouble(),
      safeBraking: (map['safeBraking'] as num).toDouble(),
      smoothAcceleration: (map['smoothAcceleration'] as num).toDouble(),
      stability: (map['stability'] as num).toDouble(),
      overall: (map['overall'] as num).toDouble(),
      grade: map['grade'] as String,
      level: DriverLevel.values[map['level'] as int],
    );
  }

  @override
  List<Object?> get props => [
    smoothDriving,
    safeBraking,
    smoothAcceleration,
    stability,
    overall,
    grade,
    level,
  ];
}

// ─── Overall Driver Score ─────────────────────────────────────
/// Aggregated score across all (or recent) trips.
class DriverScore extends Equatable {
  /// Overall driver score (0-100).
  final double overall;

  /// Average smooth driving across trips.
  final double avgSmoothDriving;

  /// Average safe braking across trips.
  final double avgSafeBraking;

  /// Average smooth acceleration across trips.
  final double avgSmoothAcceleration;

  /// Average stability across trips.
  final double avgStability;

  /// Current driver level.
  final DriverLevel level;

  /// Number of trips used to compute the score.
  final int tripCount;

  /// Best single-trip score ever recorded.
  final double bestTripScore;

  /// Worst single-trip score recorded.
  final double worstTripScore;

  /// Score trend: positive = improving, negative = declining.
  final double trend;

  const DriverScore({
    required this.overall,
    required this.avgSmoothDriving,
    required this.avgSafeBraking,
    required this.avgSmoothAcceleration,
    required this.avgStability,
    required this.level,
    required this.tripCount,
    required this.bestTripScore,
    required this.worstTripScore,
    required this.trend,
  });

  static const empty = DriverScore(
    overall: 0,
    avgSmoothDriving: 0,
    avgSafeBraking: 0,
    avgSmoothAcceleration: 0,
    avgStability: 0,
    level: DriverLevel.beginner,
    tripCount: 0,
    bestTripScore: 0,
    worstTripScore: 0,
    trend: 0,
  );

  String get grade => _scoreToGrade(overall);

  Map<String, dynamic> toMap() => {
    'overall': overall,
    'avgSmoothDriving': avgSmoothDriving,
    'avgSafeBraking': avgSafeBraking,
    'avgSmoothAcceleration': avgSmoothAcceleration,
    'avgStability': avgStability,
    'level': level.index,
    'tripCount': tripCount,
    'bestTripScore': bestTripScore,
    'worstTripScore': worstTripScore,
    'trend': trend,
  };

  factory DriverScore.fromMap(Map<String, dynamic> map) {
    return DriverScore(
      overall: (map['overall'] as num).toDouble(),
      avgSmoothDriving: (map['avgSmoothDriving'] as num).toDouble(),
      avgSafeBraking: (map['avgSafeBraking'] as num).toDouble(),
      avgSmoothAcceleration: (map['avgSmoothAcceleration'] as num).toDouble(),
      avgStability: (map['avgStability'] as num).toDouble(),
      level: DriverLevel.values[map['level'] as int],
      tripCount: map['tripCount'] as int,
      bestTripScore: (map['bestTripScore'] as num).toDouble(),
      worstTripScore: (map['worstTripScore'] as num).toDouble(),
      trend: (map['trend'] as num).toDouble(),
    );
  }

  static String _scoreToGrade(double score) {
    if (score >= 95) return 'A+';
    if (score >= 85) return 'A';
    if (score >= 78) return 'B+';
    if (score >= 70) return 'B';
    if (score >= 60) return 'C';
    if (score >= 50) return 'D';
    return 'F';
  }

  @override
  List<Object?> get props => [
    overall,
    avgSmoothDriving,
    avgSafeBraking,
    avgSmoothAcceleration,
    avgStability,
    level,
    tripCount,
    bestTripScore,
    worstTripScore,
    trend,
  ];
}

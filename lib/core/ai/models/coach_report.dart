import 'package:equatable/equatable.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/core/scoring/models/driver_score.dart';

// ─── Trip Feedback Report ─────────────────────────────────
class TripFeedbackReport extends Equatable {
  final String tripId;
  final DateTime tripDate;
  final Duration duration;
  final double distanceKm;
  final double overallScore;
  final String grade;
  final DriverLevel level;
  final List<CoachInsight> insights;
  final List<String> improvementTips;
  final TripScoreBreakdown breakdown;
  final String? routeLabel;
  final String headline;
  final String summary;
  final double avgSpeedKmh;
  final double maxSpeedKmh;

  const TripFeedbackReport({
    required this.tripId,
    required this.tripDate,
    required this.duration,
    required this.distanceKm,
    required this.overallScore,
    required this.grade,
    required this.level,
    required this.insights,
    required this.improvementTips,
    required this.breakdown,
    this.routeLabel,
    this.headline = '',
    this.summary = '',
    this.avgSpeedKmh = 0,
    this.maxSpeedKmh = 0,
  });

  @override
  List<Object?> get props => [tripId, overallScore, headline];
}

class TripScoreBreakdown extends Equatable {
  final double smoothDriving;
  final double safeBraking;
  final double smoothAcceleration;
  final double stability;
  final int totalEvents;
  final int negativeEvents;
  final int positiveEvents;
  final double smoothDrivingPercent;
  final int harshBrakingCount;
  final int harshAccelerationCount;
  final int sharpTurnCount;
  final int suddenStopCount;
  final int speedingCount;
  final int phoneUsageCount;

  const TripScoreBreakdown({
    required this.smoothDriving,
    required this.safeBraking,
    required this.smoothAcceleration,
    required this.stability,
    required this.totalEvents,
    required this.negativeEvents,
    required this.positiveEvents,
    required this.smoothDrivingPercent,
    this.harshBrakingCount = 0,
    this.harshAccelerationCount = 0,
    this.sharpTurnCount = 0,
    this.suddenStopCount = 0,
    this.speedingCount = 0,
    this.phoneUsageCount = 0,
  });

  @override
  List<Object?> get props => [
    smoothDriving,
    safeBraking,
    smoothAcceleration,
    stability,
  ];
}

// ─── Daily Insight ────────────────────────────────────────
class DailyInsightReport extends Equatable {
  final DateTime date;
  final int tripCount;
  final double totalDistanceKm;
  final Duration totalDuration;
  final double averageScore;
  final String averageGrade;
  final double bestTripScore;
  final double worstTripScore;
  final List<CoachInsight> highlights;
  final List<String> dailyTips;
  final DailyComparison? comparison;

  const DailyInsightReport({
    required this.date,
    required this.tripCount,
    required this.totalDistanceKm,
    required this.totalDuration,
    required this.averageScore,
    required this.averageGrade,
    required this.bestTripScore,
    required this.worstTripScore,
    required this.highlights,
    required this.dailyTips,
    this.comparison,
  });

  @override
  List<Object?> get props => [date, tripCount];
}

class DailyComparison extends Equatable {
  final double previousDayAvg;
  final double todayAvg;
  final double delta;
  final bool isImproved;

  const DailyComparison({
    required this.previousDayAvg,
    required this.todayAvg,
    required this.delta,
    required this.isImproved,
  });

  @override
  List<Object?> get props => [previousDayAvg, todayAvg];
}

// ─── Weekly Driving Report ────────────────────────────────
class WeeklyDrivingReport extends Equatable {
  final DateTime weekStart;
  final DateTime weekEnd;
  final int tripCount;
  final double totalDistanceKm;
  final Duration totalDuration;
  final double averageScore;
  final String averageGrade;
  final DriverLevel currentLevel;
  final double bestTripScore;
  final double worstTripScore;
  final double trend;
  final List<DayScoreSummary> dailyScores;
  final WeeklyEventSummary eventSummary;
  final List<CoachInsight> keyInsights;
  final List<String> weeklyTips;
  final WeeklyComparison? comparison;

  const WeeklyDrivingReport({
    required this.weekStart,
    required this.weekEnd,
    required this.tripCount,
    required this.totalDistanceKm,
    required this.totalDuration,
    required this.averageScore,
    required this.averageGrade,
    required this.currentLevel,
    required this.bestTripScore,
    required this.worstTripScore,
    required this.trend,
    required this.dailyScores,
    required this.eventSummary,
    required this.keyInsights,
    required this.weeklyTips,
    this.comparison,
  });

  @override
  List<Object?> get props => [weekStart, weekEnd];
}

class DayScoreSummary extends Equatable {
  final DateTime date;
  final int tripCount;
  final double averageScore;

  const DayScoreSummary({
    required this.date,
    required this.tripCount,
    required this.averageScore,
  });

  @override
  List<Object?> get props => [date];
}

class WeeklyEventSummary extends Equatable {
  final int totalHarshBraking;
  final int totalHarshAcceleration;
  final int totalSharpTurns;
  final int totalSuddenStops;
  final int totalSpeedingEvents;
  final int totalPhoneUsage;
  final String worstCategory;
  final String bestCategory;

  const WeeklyEventSummary({
    required this.totalHarshBraking,
    required this.totalHarshAcceleration,
    required this.totalSharpTurns,
    required this.totalSuddenStops,
    required this.totalSpeedingEvents,
    required this.totalPhoneUsage,
    required this.worstCategory,
    required this.bestCategory,
  });

  int get totalNegativeEvents =>
      totalHarshBraking +
      totalHarshAcceleration +
      totalSharpTurns +
      totalSuddenStops +
      totalSpeedingEvents +
      totalPhoneUsage;

  @override
  List<Object?> get props => [
    totalHarshBraking,
    totalHarshAcceleration,
    totalSharpTurns,
  ];
}

class WeeklyComparison extends Equatable {
  final double previousWeekAvg;
  final double thisWeekAvg;
  final double delta;
  final bool isImproved;
  final int previousWeekTrips;
  final int thisWeekTrips;

  const WeeklyComparison({
    required this.previousWeekAvg,
    required this.thisWeekAvg,
    required this.delta,
    required this.isImproved,
    required this.previousWeekTrips,
    required this.thisWeekTrips,
  });

  @override
  List<Object?> get props => [previousWeekAvg, thisWeekAvg];
}

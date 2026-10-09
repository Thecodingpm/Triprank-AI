import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

enum ReportPeriod { weekly, monthly }

class PeriodReport {
  final ReportPeriod period;
  final DateTime periodStart;
  final DateTime periodEnd;
  final int tripCount;
  final double totalDistanceKm;
  final Duration totalDuration;
  final double averageScore;
  final String averageGrade;
  final double bestScore;
  final double worstScore;
  final double scoreTrend; // delta vs previous period
  final int totalEvents;
  final int harshBrakingTotal;
  final int harshAccelerationTotal;
  final int sharpTurnTotal;
  final int speedingTotal;
  final double avgFuelEfficiency;
  final List<DayScore> dailyScores;
  final List<String> highlights;
  final List<String> improvements;

  const PeriodReport({
    required this.period,
    required this.periodStart,
    required this.periodEnd,
    required this.tripCount,
    required this.totalDistanceKm,
    required this.totalDuration,
    required this.averageScore,
    required this.averageGrade,
    required this.bestScore,
    required this.worstScore,
    required this.scoreTrend,
    required this.totalEvents,
    required this.harshBrakingTotal,
    required this.harshAccelerationTotal,
    required this.sharpTurnTotal,
    required this.speedingTotal,
    required this.avgFuelEfficiency,
    required this.dailyScores,
    required this.highlights,
    required this.improvements,
  });
}

class DayScore {
  final DateTime date;
  final int tripCount;
  final double avgScore;
  final double distanceKm;

  const DayScore({
    required this.date,
    required this.tripCount,
    required this.avgScore,
    required this.distanceKm,
  });
}

class ReportsEngine {
  PeriodReport generateReport({
    required List<Trip> currentPeriodTrips,
    required List<Trip> previousPeriodTrips,
    required ReportPeriod period,
    required DateTime periodStart,
    required DateTime periodEnd,
  }) {
    final completed = currentPeriodTrips
        .where((t) => t.status == TripStatus.completed && t.analytics != null)
        .toList();

    if (completed.isEmpty) {
      return PeriodReport(
        period: period,
        periodStart: periodStart,
        periodEnd: periodEnd,
        tripCount: 0,
        totalDistanceKm: 0,
        totalDuration: Duration.zero,
        averageScore: 0,
        averageGrade: '-',
        bestScore: 0,
        worstScore: 0,
        scoreTrend: 0,
        totalEvents: 0,
        harshBrakingTotal: 0,
        harshAccelerationTotal: 0,
        sharpTurnTotal: 0,
        speedingTotal: 0,
        avgFuelEfficiency: 0,
        dailyScores: [],
        highlights: [
          'No trips this ${period == ReportPeriod.weekly ? 'week' : 'month'}.',
        ],
        improvements: [],
      );
    }

    final analyticsList = completed.map((t) => t.analytics!).toList();
    final scores = analyticsList.map((a) => a.overallScore).toList()..sort();

    final avgScore = scores.reduce((a, b) => a + b) / scores.length;
    final totalDist = analyticsList.fold<double>(
      0,
      (s, a) => s + a.totalDistanceKm,
    );
    final totalDurMs = analyticsList.fold<int>(
      0,
      (s, a) => s + a.totalDuration.inMilliseconds,
    );

    final harshBraking = analyticsList.fold<int>(
      0,
      (s, a) => s + a.harshBrakingCount,
    );
    final harshAccel = analyticsList.fold<int>(
      0,
      (s, a) => s + a.harshAccelerationCount,
    );
    final sharpTurns = analyticsList.fold<int>(
      0,
      (s, a) => s + a.sharpTurnCount,
    );
    final speeding = analyticsList.fold<int>(0, (s, a) => s + a.speedingCount);
    final totalEvents = harshBraking + harshAccel + sharpTurns + speeding;

    final fuelEfficiencies = analyticsList
        .map((a) => a.fuelEfficiencyEstimate)
        .where((e) => e > 0)
        .toList();
    final avgFuel = fuelEfficiencies.isEmpty
        ? 0.0
        : fuelEfficiencies.reduce((a, b) => a + b) / fuelEfficiencies.length;

    // Previous period comparison
    double trend = 0;
    final prevCompleted = previousPeriodTrips
        .where((t) => t.status == TripStatus.completed && t.analytics != null)
        .toList();
    if (prevCompleted.isNotEmpty) {
      final prevAvg =
          prevCompleted
              .map((t) => t.analytics!.overallScore)
              .reduce((a, b) => a + b) /
          prevCompleted.length;
      trend = avgScore - prevAvg;
    }

    // Daily scores
    final days = periodEnd.difference(periodStart).inDays;
    final dailyScores = <DayScore>[];
    for (int i = 0; i < days; i++) {
      final dayStart = periodStart.add(Duration(days: i));
      final dayEnd = dayStart.add(const Duration(days: 1));
      final dayTrips = completed.where(
        (t) => t.startTime.isAfter(dayStart) && t.startTime.isBefore(dayEnd),
      );
      final dayAnalytics = dayTrips
          .where((t) => t.analytics != null)
          .map((t) => t.analytics!)
          .toList();

      if (dayAnalytics.isNotEmpty) {
        final dayAvg =
            dayAnalytics.map((a) => a.overallScore).reduce((a, b) => a + b) /
            dayAnalytics.length;
        final dayDist = dayAnalytics.fold<double>(
          0,
          (s, a) => s + a.totalDistanceKm,
        );
        dailyScores.add(
          DayScore(
            date: dayStart,
            tripCount: dayAnalytics.length,
            avgScore: dayAvg,
            distanceKm: dayDist,
          ),
        );
      } else {
        dailyScores.add(
          DayScore(date: dayStart, tripCount: 0, avgScore: 0, distanceKm: 0),
        );
      }
    }

    // Highlights
    final highlights = <String>[];
    highlights.add(
      '${completed.length} trips covering ${totalDist.toStringAsFixed(1)} km this ${period.name}.',
    );
    if (avgScore >= 80) {
      highlights.add(
        'Excellent average score of ${avgScore.toStringAsFixed(0)}/100!',
      );
    }
    if (trend > 0) {
      highlights.add(
        'Score improved by ${trend.toStringAsFixed(1)} points vs last ${period.name}.',
      );
    } else if (trend < 0) {
      highlights.add(
        'Score dropped by ${(-trend).toStringAsFixed(1)} points vs last ${period.name}.',
      );
    }
    if (scores.last >= 90) {
      highlights.add('Best trip scored ${scores.last.toStringAsFixed(0)}/100!');
    }

    // Improvements
    final improvements = <String>[];
    if (harshBraking > 0) {
      improvements.add(
        'Reduce harsh braking events ($harshBraking this ${period.name}).',
      );
    }
    if (speeding > 0) {
      improvements.add('Work on speed management ($speeding speeding events).');
    }
    if (harshAccel > completed.length) {
      improvements.add(
        'Smooth out acceleration — averaging ${(harshAccel / completed.length).toStringAsFixed(1)} events/trip.',
      );
    }

    return PeriodReport(
      period: period,
      periodStart: periodStart,
      periodEnd: periodEnd,
      tripCount: completed.length,
      totalDistanceKm: totalDist,
      totalDuration: Duration(milliseconds: totalDurMs),
      averageScore: avgScore,
      averageGrade: _scoreToGrade(avgScore),
      bestScore: scores.last,
      worstScore: scores.first,
      scoreTrend: trend,
      totalEvents: totalEvents,
      harshBrakingTotal: harshBraking,
      harshAccelerationTotal: harshAccel,
      sharpTurnTotal: sharpTurns,
      speedingTotal: speeding,
      avgFuelEfficiency: avgFuel,
      dailyScores: dailyScores,
      highlights: highlights,
      improvements: improvements,
    );
  }

  String _scoreToGrade(double score) {
    if (score >= 95) return 'A+';
    if (score >= 85) return 'A';
    if (score >= 75) return 'B+';
    if (score >= 65) return 'B';
    if (score >= 50) return 'C';
    if (score >= 35) return 'D';
    return 'F';
  }
}

final reportsEngineProvider = Provider<ReportsEngine>((ref) {
  return ReportsEngine();
});

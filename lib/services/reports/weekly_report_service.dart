import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';

class ReportData {
  final int totalTrips;
  final double avgScore;
  final double totalDistanceKm;
  final Duration totalDuration;
  final double bestScore;
  final double worstScore;
  final double scoreTrend; // positive = improving, negative = declining
  final double avgFuelEfficiency;
  final int totalEvents;
  final Map<String, int> eventBreakdown;
  final List<double> dailyScores; // for mini chart
  final String periodLabel;

  const ReportData({
    required this.totalTrips,
    required this.avgScore,
    required this.totalDistanceKm,
    required this.totalDuration,
    required this.bestScore,
    required this.worstScore,
    required this.scoreTrend,
    required this.avgFuelEfficiency,
    required this.totalEvents,
    required this.eventBreakdown,
    required this.dailyScores,
    required this.periodLabel,
  });

  static const empty = ReportData(
    totalTrips: 0,
    avgScore: 0,
    totalDistanceKm: 0,
    totalDuration: Duration.zero,
    bestScore: 0,
    worstScore: 0,
    scoreTrend: 0,
    avgFuelEfficiency: 0,
    totalEvents: 0,
    eventBreakdown: {},
    dailyScores: [],
    periodLabel: '',
  );
}

class WeeklyReportService {
  final TripRepository _repo;

  WeeklyReportService(this._repo);

  Future<ReportData> getWeeklyReport() async {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final start = DateTime(weekStart.year, weekStart.month, weekStart.day);
    final end = now;

    // Previous week for trend comparison
    final prevStart = start.subtract(const Duration(days: 7));
    final prevEnd = start.subtract(const Duration(seconds: 1));

    final trips = await _repo.getTripsBetween(start, end);
    final prevTrips = await _repo.getTripsBetween(prevStart, prevEnd);

    return _buildReport(trips, prevTrips, 'This Week');
  }

  Future<ReportData> getMonthlyReport() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, 1);
    final end = now;

    // Previous month for trend comparison
    final prevStart = DateTime(now.year, now.month - 1, 1);
    final prevEnd = start.subtract(const Duration(seconds: 1));

    final trips = await _repo.getTripsBetween(start, end);
    final prevTrips = await _repo.getTripsBetween(prevStart, prevEnd);

    return _buildReport(trips, prevTrips, 'This Month');
  }

  ReportData _buildReport(
    List<Trip> trips,
    List<Trip> prevTrips,
    String label,
  ) {
    if (trips.isEmpty) return ReportData.empty;

    final scores = trips
        .where((t) => t.analytics != null)
        .map((t) => t.analytics!.overallScore)
        .toList();

    final avgScore = scores.isEmpty
        ? 0.0
        : scores.reduce((a, b) => a + b) / scores.length;

    final prevScores = prevTrips
        .where((t) => t.analytics != null)
        .map((t) => t.analytics!.overallScore)
        .toList();
    final prevAvg = prevScores.isEmpty
        ? avgScore
        : prevScores.reduce((a, b) => a + b) / prevScores.length;

    final totalDistance = trips
        .where((t) => t.analytics != null)
        .fold(0.0, (sum, t) => sum + t.analytics!.totalDistanceKm);

    final totalDuration = trips
        .where((t) => t.analytics != null)
        .fold(Duration.zero, (sum, t) => sum + t.analytics!.totalDuration);

    final fuelEfficiencies = trips
        .where(
          (t) => t.analytics != null && t.analytics!.fuelEfficiencyEstimate > 0,
        )
        .map((t) => t.analytics!.fuelEfficiencyEstimate)
        .toList();
    final avgFuel = fuelEfficiencies.isEmpty
        ? 0.0
        : fuelEfficiencies.reduce((a, b) => a + b) / fuelEfficiencies.length;

    // Event breakdown
    int totalEvents = 0;
    final breakdown = <String, int>{};
    for (final trip in trips) {
      if (trip.analytics == null) continue;
      final a = trip.analytics!;
      _addIfPositive(breakdown, 'Harsh Braking', a.harshBrakingCount);
      _addIfPositive(breakdown, 'Hard Acceleration', a.harshAccelerationCount);
      _addIfPositive(breakdown, 'Sharp Turns', a.sharpTurnCount);
      _addIfPositive(breakdown, 'Speeding', a.speedingCount);
      _addIfPositive(breakdown, 'Phone Usage', a.phoneUsageCount);
      totalEvents +=
          a.harshBrakingCount +
          a.harshAccelerationCount +
          a.sharpTurnCount +
          a.speedingCount +
          a.phoneUsageCount;
    }

    // Daily scores for chart
    final dailyScores = trips
        .where((t) => t.analytics != null)
        .map((t) => t.analytics!.overallScore)
        .toList()
        .reversed
        .toList();

    return ReportData(
      totalTrips: trips.length,
      avgScore: avgScore,
      totalDistanceKm: totalDistance,
      totalDuration: totalDuration,
      bestScore: scores.isEmpty ? 0 : scores.reduce((a, b) => a > b ? a : b),
      worstScore: scores.isEmpty ? 0 : scores.reduce((a, b) => a < b ? a : b),
      scoreTrend: avgScore - prevAvg,
      avgFuelEfficiency: avgFuel,
      totalEvents: totalEvents,
      eventBreakdown: breakdown,
      dailyScores: dailyScores,
      periodLabel: label,
    );
  }

  void _addIfPositive(Map<String, int> map, String key, int value) {
    if (value > 0) {
      map[key] = (map[key] ?? 0) + value;
    }
  }
}

final weeklyReportServiceProvider = Provider((ref) {
  return WeeklyReportService(ref.watch(tripRepositoryProvider));
});

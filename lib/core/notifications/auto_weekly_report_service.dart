import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/notifications/smart_notification_engine.dart';
import 'package:trip_pulse_ai/core/premium/engines/reports_engine.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

/// Tracks weekly report generation state.
class WeeklyReportState {
  final PeriodReport? latestReport;
  final DateTime? lastGeneratedAt;
  final bool isGenerating;

  const WeeklyReportState({
    this.latestReport,
    this.lastGeneratedAt,
    this.isGenerating = false,
  });

  WeeklyReportState copyWith({
    PeriodReport? latestReport,
    DateTime? lastGeneratedAt,
    bool? isGenerating,
  }) {
    return WeeklyReportState(
      latestReport: latestReport ?? this.latestReport,
      lastGeneratedAt: lastGeneratedAt ?? this.lastGeneratedAt,
      isGenerating: isGenerating ?? this.isGenerating,
    );
  }
}

/// Automatically generates weekly driving reports and triggers notifications.
class AutoWeeklyReportService extends StateNotifier<WeeklyReportState> {
  final Ref _ref;
  final String _lastReportKey;

  AutoWeeklyReportService(this._ref)
    : _lastReportKey =
          "last_weekly_report_timestamp_${_ref.read(tripRepositoryProvider).userId ?? 'signed_out'}",
      super(const WeeklyReportState()) {
    _checkAndGenerate();
  }

  /// Check if a new weekly report should be generated.
  /// Called on app launch and after each trip.
  Future<void> _checkAndGenerate() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final lastTs = prefs.getInt(_lastReportKey);
    final lastGenerated = lastTs != null
        ? DateTime.fromMillisecondsSinceEpoch(lastTs)
        : null;

    state = state.copyWith(lastGeneratedAt: lastGenerated);

    if (_shouldGenerate(lastGenerated)) {
      await generateWeeklyReport();
    }
  }

  bool _shouldGenerate(DateTime? lastGenerated) {
    if (lastGenerated == null) return true;

    final now = DateTime.now();
    final daysSince = now.difference(lastGenerated).inDays;

    // Generate on Mondays or if 7+ days since last report
    if (daysSince >= 7) return true;
    if (now.weekday == DateTime.monday && daysSince >= 1) return true;

    return false;
  }

  /// Force generate the current week's report.
  Future<PeriodReport?> generateWeeklyReport() async {
    if (!mounted) return null;
    if (state.isGenerating) return state.latestReport;

    state = state.copyWith(isGenerating: true);

    try {
      final repo = _ref.read(tripRepositoryProvider);
      final now = DateTime.now();

      // Current week (Monday to now)
      final currentWeekStart = now.subtract(Duration(days: now.weekday - 1));
      final weekStart = DateTime(
        currentWeekStart.year,
        currentWeekStart.month,
        currentWeekStart.day,
      );
      final weekEnd = now;

      // Previous week
      final prevWeekStart = weekStart.subtract(const Duration(days: 7));
      final prevWeekEnd = weekStart;

      final currentTrips = await repo.getTripsBetween(weekStart, weekEnd);
      final previousTrips = await repo.getTripsBetween(
        prevWeekStart,
        prevWeekEnd,
      );

      if (!mounted) return null;
      if (currentTrips.isEmpty) {
        state = state.copyWith(isGenerating: false);
        return null;
      }

      final engine = ReportsEngine();
      final report = engine.generateReport(
        currentPeriodTrips: currentTrips,
        previousPeriodTrips: previousTrips,
        period: ReportPeriod.weekly,
        periodStart: weekStart,
        periodEnd: weekEnd,
      );

      // Save timestamp
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return null;
      await prefs.setInt(_lastReportKey, now.millisecondsSinceEpoch);

      if (!mounted) return null;
      state = state.copyWith(
        latestReport: report,
        lastGeneratedAt: now,
        isGenerating: false,
      );

      // Send smart notification
      await _ref
          .read(smartNotificationProvider.notifier)
          .onWeeklyReportReady(
            avgScore: report.averageScore,
            tripCount: report.tripCount,
            totalKm: report.totalDistanceKm,
            scoreTrend: report.scoreTrend,
          );

      return report;
    } catch (_) {
      if (!mounted) return null;
      state = state.copyWith(isGenerating: false);
      return null;
    }
  }

  /// Check for report generation (called after trips / on app resume).
  Future<void> checkForNewReport() async {
    await _checkAndGenerate();
  }
}

final autoWeeklyReportProvider =
    StateNotifierProvider<AutoWeeklyReportService, WeeklyReportState>((ref) {
      ref.watch(tripRepositoryProvider);
      return AutoWeeklyReportService(ref);
    });

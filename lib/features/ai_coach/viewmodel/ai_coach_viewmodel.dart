import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/core/ai/models/coach_report.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

enum CoachTab { tripReport, dailyInsights, weeklyReport, tips }

class AiCoachState {
  final bool isLoading;
  final CoachTab activeTab;
  final TripFeedbackReport? tripReport;
  final DailyInsightReport? dailyReport;
  final WeeklyDrivingReport? weeklyReport;
  final List<String> improvementTips;
  final Trip? selectedTrip;
  final String? errorMessage;

  const AiCoachState({
    this.isLoading = true,
    this.activeTab = CoachTab.tripReport,
    this.tripReport,
    this.dailyReport,
    this.weeklyReport,
    this.improvementTips = const [],
    this.selectedTrip,
    this.errorMessage,
  });

  AiCoachState copyWith({
    bool? isLoading,
    CoachTab? activeTab,
    TripFeedbackReport? tripReport,
    DailyInsightReport? dailyReport,
    WeeklyDrivingReport? weeklyReport,
    List<String>? improvementTips,
    Trip? selectedTrip,
    String? errorMessage,
  }) {
    return AiCoachState(
      isLoading: isLoading ?? this.isLoading,
      activeTab: activeTab ?? this.activeTab,
      tripReport: tripReport ?? this.tripReport,
      dailyReport: dailyReport ?? this.dailyReport,
      weeklyReport: weeklyReport ?? this.weeklyReport,
      improvementTips: improvementTips ?? this.improvementTips,
      selectedTrip: selectedTrip ?? this.selectedTrip,
      errorMessage: errorMessage,
    );
  }
}

class AiCoachViewModel extends StateNotifier<AiCoachState> {
  final Ref _ref;
  final AiDrivingCoach _coach = AiDrivingCoach();

  AiCoachViewModel(this._ref) : super(const AiCoachState()) {
    loadAll();
  }

  void setTab(CoachTab tab) {
    if (!mounted) return;
    state = state.copyWith(activeTab: tab);
  }

  Future<void> loadAll() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true);
    try {
      final repo = _ref.read(tripRepositoryProvider);
      final now = DateTime.now();

      // Load latest trip for trip report
      final allTrips = await repo.getAllTrips(limit: 1);
      TripFeedbackReport? tripReport;
      Trip? selectedTrip;
      if (allTrips.isNotEmpty) {
        selectedTrip = allTrips.first;
        tripReport = _coach.generateTripReport(selectedTrip);
      }

      // Load today's trips for daily insights
      final todayStart = DateTime(now.year, now.month, now.day);
      final todayEnd = todayStart.add(const Duration(days: 1));
      final todayTrips = await repo.getTripsBetween(todayStart, todayEnd);

      final yesterdayStart = todayStart.subtract(const Duration(days: 1));
      final yesterdayTrips = await repo.getTripsBetween(
        yesterdayStart,
        todayStart,
      );

      final dailyReport = _coach.generateDailyReport(
        todayTrips,
        yesterdayTrips: yesterdayTrips,
      );

      // Load this week's trips for weekly report
      final weekStart = now.subtract(const Duration(days: 7));
      final weekTrips = await repo.getTripsBetween(weekStart, now);

      final prevWeekStart = weekStart.subtract(const Duration(days: 7));
      final prevWeekTrips = await repo.getTripsBetween(
        prevWeekStart,
        weekStart,
      );

      final weeklyReport = _coach.generateWeeklyReport(
        weekTrips,
        previousWeekTrips: prevWeekTrips,
      );

      // Collect all improvement tips
      final tips = <String>[];
      if (tripReport != null) {
        tips.addAll(tripReport.improvementTips);
      }
      tips.addAll(dailyReport.dailyTips);
      tips.addAll(weeklyReport.weeklyTips);

      // Deduplicate
      final uniqueTips = tips.toSet().toList();

      if (!mounted) return;

      state = state.copyWith(
        isLoading: false,
        tripReport: tripReport,
        dailyReport: dailyReport,
        weeklyReport: weeklyReport,
        improvementTips: uniqueTips,
        selectedTrip: selectedTrip,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  /// Generate a report for a specific trip.
  Future<void> loadTripReport(String tripId) async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true);
    try {
      final repo = _ref.read(tripRepositoryProvider);
      final trip = await repo.getTripById(tripId);
      if (trip != null) {
        final report = _coach.generateTripReport(trip);
        if (!mounted) return;
        state = state.copyWith(
          isLoading: false,
          tripReport: report,
          selectedTrip: trip,
          activeTab: CoachTab.tripReport,
        );
      } else {
        if (!mounted) return;
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Trip not found',
        );
      }
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }
}

final aiCoachProvider = StateNotifierProvider<AiCoachViewModel, AiCoachState>((
  ref,
) {
  ref.watch(tripRepositoryProvider);
      return AiCoachViewModel(ref);
});

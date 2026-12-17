import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/constants/app_constants.dart';
import 'package:trip_pulse_ai/core/scoring/driver_scoring_engine.dart';
import 'package:trip_pulse_ai/core/scoring/models/driver_score.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/live_activity/home_widget_sync_service.dart';

class DriverScoreState {
  final double overallScore;
  final double weeklyAverage;
  final double monthlyAverage;
  final int totalTrips;
  final double totalDistanceKm;
  final double maxSpeedKmh;
  final int xp;
  final int level;
  final int streak;
  final double nextLevelProgress; // 0.0 - 1.0
  final bool isLoading;

  /// Full driver score with breakdown and level.
  final DriverScore? driverScore;

  /// Latest trip score breakdown.
  final TripScore? lastTripScore;

  const DriverScoreState({
    this.overallScore = 0,
    this.weeklyAverage = 0,
    this.monthlyAverage = 0,
    this.totalTrips = 0,
    this.totalDistanceKm = 0,
    this.maxSpeedKmh = 0,
    this.xp = 0,
    this.level = 1,
    this.streak = 0,
    this.nextLevelProgress = 0,
    this.isLoading = true,
    this.driverScore,
    this.lastTripScore,
  });

  /// Current driver level derived from the scoring algorithm.
  DriverLevel get driverLevel =>
      driverScore?.level ?? DriverLevel.fromScore(overallScore);

  DriverScoreState copyWith({
    double? overallScore,
    double? weeklyAverage,
    double? monthlyAverage,
    int? totalTrips,
    double? totalDistanceKm,
    double? maxSpeedKmh,
    int? xp,
    int? level,
    int? streak,
    double? nextLevelProgress,
    bool? isLoading,
    DriverScore? driverScore,
    TripScore? lastTripScore,
  }) {
    return DriverScoreState(
      overallScore: overallScore ?? this.overallScore,
      weeklyAverage: weeklyAverage ?? this.weeklyAverage,
      monthlyAverage: monthlyAverage ?? this.monthlyAverage,
      totalTrips: totalTrips ?? this.totalTrips,
      totalDistanceKm: totalDistanceKm ?? this.totalDistanceKm,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      xp: xp ?? this.xp,
      level: level ?? this.level,
      streak: streak ?? this.streak,
      nextLevelProgress: nextLevelProgress ?? this.nextLevelProgress,
      isLoading: isLoading ?? this.isLoading,
      driverScore: driverScore ?? this.driverScore,
      lastTripScore: lastTripScore ?? this.lastTripScore,
    );
  }
}

class DriverScoreViewModel extends StateNotifier<DriverScoreState> {
  final Ref _ref;

  DriverScoreViewModel(this._ref) : super(const DriverScoreState()) {
    loadStats();
    // Cloud sync runs in the background instead of gating the first paint
    // on a Firestore round trip: local stats load immediately below, then
    // this quietly recomputes once synced data (if any) has landed. Since
    // `copyWith` only overwrites fields it's given, this refresh never
    // resets the numbers back to zero in between.
    _syncFromCloudThenRefresh();
  }

  Future<void> _syncFromCloudThenRefresh() async {
    try {
      await _ref.read(accountTripSyncProvider.future);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    await loadStats();
  }

  Future<void> loadStats() async {
    state = state.copyWith(isLoading: true);
    final repo = _ref.read(tripRepositoryProvider);

    try {
      final stats = await repo.getUserStats();
      final xp = stats['xp'] as int? ?? 0;
      final level = _calculateLevel(xp);
      final progress = _calculateLevelProgress(xp, level);

      // Load recent trips for weekly/monthly averages
      final now = DateTime.now();
      final weekAgo = now.subtract(const Duration(days: 7));
      final monthAgo = now.subtract(const Duration(days: 30));

      final weekTrips = await repo.getTripsBetween(weekAgo, now);
      final monthTrips = await repo.getTripsBetween(monthAgo, now);
      final allTrips = await repo.getAllTrips(includeRoute: false);

      // ── Real totalTrips from actual completed trips ──
      final realTotalTrips = allTrips.length;

      // ── Real streak: consecutive days with at least one trip ──
      final realStreak = _calculateStreak(allTrips);

      // ── Real total distance from trip analytics ──
      double realTotalDistance = 0;
      for (final t in allTrips) {
        if (t.analytics != null) {
          realTotalDistance += t.analytics!.totalDistanceKm;
        }
      }

      // ── Compute driver score using the scoring engine ──
      final analyticsList = allTrips
          .where((t) => t.analytics != null)
          .map((t) => t.analytics!)
          .toList();

      final driverScore = DriverScoringEngine.computeFromAnalytics(
        analyticsList,
      );

      // Latest trip score
      TripScore? lastTripScore;
      if (analyticsList.isNotEmpty) {
        lastTripScore = DriverScoringEngine.computeTripScore(
          analyticsList.first,
        );
      }

      // Weekly/monthly averages computed via scoring engine
      final weekAnalytics = weekTrips
          .where((t) => t.analytics != null)
          .map((t) => t.analytics!)
          .toList();
      final monthAnalytics = monthTrips
          .where((t) => t.analytics != null)
          .map((t) => t.analytics!)
          .toList();

      final weeklyAvg = weekAnalytics.isEmpty
          ? 0.0
          : DriverScoringEngine.computeFromAnalytics(weekAnalytics).overall;

      final monthlyAvg = monthAnalytics.isEmpty
          ? 0.0
          : DriverScoringEngine.computeFromAnalytics(monthAnalytics).overall;

      // ── All-time personal best top speed (capped at 280 to filter GPS glitches) ──
      final maxSpeedKmh = analyticsList
          .map((a) => (a.maxSpeedKmh as num).toDouble())
          .fold<double>(0.0, (best, s) => s > best ? s : best)
          .clamp(0.0, 280.0);

      if (!mounted) return;
      state = state.copyWith(
        overallScore: driverScore.overall,
        weeklyAverage: weeklyAvg,
        monthlyAverage: monthlyAvg,
        totalTrips: realTotalTrips,
        totalDistanceKm: realTotalDistance,
        maxSpeedKmh: maxSpeedKmh,
        xp: xp,
        level: level,
        streak: realStreak,
        nextLevelProgress: progress,
        isLoading: false,
        driverScore: driverScore,
        lastTripScore: lastTripScore,
      );

      final latestTrip = allTrips.firstOrNull;
      final latestAddress = _formatWidgetAddress(latestTrip);
      HomeWidgetSyncService.instance.syncStats(
        streakDays: realStreak,
        totalTrips: realTotalTrips,
        overallScore: driverScore.overall,
        lastTripDistanceKm: latestTrip?.distanceKm ?? 0.0,
        lastTripScore: lastTripScore?.overall ?? 0.0,
        lastTripAddress: latestAddress,
        isImperial: _ref.read(unitProvider).isImperial,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false);
    }
  }

  /// Calculate consecutive-day driving streak ending today (or yesterday).
  int _calculateStreak(List<Trip> trips) {
    if (trips.isEmpty) return 0;

    // Collect unique trip dates (year-month-day)
    final tripDates = <DateTime>{};
    for (final t in trips) {
      final d = t.startTime;
      tripDates.add(DateTime(d.year, d.month, d.day));
    }

    final sortedDates = tripDates.toList()..sort((a, b) => b.compareTo(a));
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final yesterdayDate = todayDate.subtract(const Duration(days: 1));

    // Streak must start from today or yesterday
    if (sortedDates.first != todayDate && sortedDates.first != yesterdayDate) {
      return 0;
    }

    int streak = 1;
    for (int i = 1; i < sortedDates.length; i++) {
      final expected = sortedDates.first.subtract(Duration(days: i));
      if (sortedDates[i] == expected) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }

  String _formatWidgetAddress(Trip? trip) {
    if (trip == null) return 'No recent trip';
    final start = trip.startAddress?.trim();
    final end = trip.endAddress?.trim();
    final hasStart = start != null && start.isNotEmpty;
    final hasEnd = end != null && end.isNotEmpty;
    if (hasStart && hasEnd) return '$start → $end';
    if (hasStart) return start;
    if (hasEnd) return end;
    final name = trip.name?.trim();
    if (name != null && name.isNotEmpty) return name;
    return 'Latest drive';
  }

  Future<void> addXp(int amount) async {
    final newXp = state.xp + amount;
    final newLevel = _calculateLevel(newXp);
    final progress = _calculateLevelProgress(newXp, newLevel);

    state = state.copyWith(
      xp: newXp,
      level: newLevel,
      nextLevelProgress: progress,
    );

    final repo = _ref.read(tripRepositoryProvider);
    await repo.updateUserStats({'xp': newXp, 'level': newLevel});
  }

  int _calculateLevel(int xp) {
    for (int i = AppConstants.levelThresholds.length - 1; i >= 0; i--) {
      if (xp >= AppConstants.levelThresholds[i]) return i + 1;
    }
    return 1;
  }

  double _calculateLevelProgress(int xp, int level) {
    if (level >= AppConstants.levelThresholds.length) return 1.0;
    final currentThreshold = AppConstants.levelThresholds[level - 1];
    final nextThreshold = AppConstants.levelThresholds[level];
    final range = nextThreshold - currentThreshold;
    if (range <= 0) return 1.0;
    return ((xp - currentThreshold) / range).clamp(0.0, 1.0);
  }
}

final driverScoreProvider =
    StateNotifierProvider<DriverScoreViewModel, DriverScoreState>((ref) {
      ref.watch(tripRepositoryProvider);
      final model = DriverScoreViewModel(ref);
      // The home widget is removed during recording. Keep refresh ownership
      // here so a completed save updates totals even while home is hidden.
      ref.listen<RecordingState>(
        tripRecordingProvider.select((state) => state.status),
        (previous, next) {
          if (previous != null &&
              previous != next &&
              next == RecordingState.idle) {
            model.loadStats();
          }
        },
      );
      return model;
    });

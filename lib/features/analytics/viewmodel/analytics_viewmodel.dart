import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/ui/demo_trip/demo_trip_screen.dart';

// ─── Data Point Models ────────────────────────────────────

class DayStats {
  final DateTime date;
  final double score;
  final double distanceKm;
  final Duration drivingTime;
  final int tripCount;
  final int eventCount;

  const DayStats({
    required this.date,
    this.score = 0,
    this.distanceKm = 0,
    this.drivingTime = Duration.zero,
    this.tripCount = 0,
    this.eventCount = 0,
  });
}

class EventBreakdown {
  final int harshBraking;
  final int harshAcceleration;
  final int sharpTurns;
  final int speeding;
  final int phoneUsage;
  final int smoothDriving;

  const EventBreakdown({
    this.harshBraking = 0,
    this.harshAcceleration = 0,
    this.sharpTurns = 0,
    this.speeding = 0,
    this.phoneUsage = 0,
    this.smoothDriving = 0,
  });

  int get totalNegative =>
      harshBraking + harshAcceleration + sharpTurns + speeding + phoneUsage;
  int get total => totalNegative + smoothDriving;
}

class SpeedDataPoint {
  final double minuteOffset;
  final double speedKmh;

  const SpeedDataPoint(this.minuteOffset, this.speedKmh);
}

// ─── State ────────────────────────────────────────────────

enum AnalyticsPeriod { week, month, threeMonths }

class AnalyticsState {
  final AnalyticsPeriod period;
  final bool isLoading;

  // Summary stats
  final double avgScore;
  final double totalDistanceKm;
  final Duration totalDrivingTime;
  final int totalTrips;
  final double avgSpeedKmh;
  final double maxSpeedKmh;
  final double monthlyDistanceKm;

  // Chart data
  final List<DayStats> dailyStats;
  final List<double> scoreTrend;
  final List<SpeedDataPoint> speedProfile;
  final EventBreakdown eventBreakdown;

  // Score breakdown
  final double brakingScore;
  final double accelerationScore;
  final double corneringScore;
  final double speedScore;
  final double focusScore;
  final double smoothnessScore;

  const AnalyticsState({
    this.period = AnalyticsPeriod.week,
    this.isLoading = true,
    this.avgScore = 0,
    this.totalDistanceKm = 0,
    this.totalDrivingTime = Duration.zero,
    this.totalTrips = 0,
    this.avgSpeedKmh = 0,
    this.maxSpeedKmh = 0,
    this.monthlyDistanceKm = 0,
    this.dailyStats = const [],
    this.scoreTrend = const [],
    this.speedProfile = const [],
    this.eventBreakdown = const EventBreakdown(),
    this.brakingScore = 0,
    this.accelerationScore = 0,
    this.corneringScore = 0,
    this.speedScore = 0,
    this.focusScore = 0,
    this.smoothnessScore = 0,
  });

  AnalyticsState copyWith({
    AnalyticsPeriod? period,
    bool? isLoading,
    double? avgScore,
    double? totalDistanceKm,
    Duration? totalDrivingTime,
    int? totalTrips,
    double? avgSpeedKmh,
    double? maxSpeedKmh,
    double? monthlyDistanceKm,
    List<DayStats>? dailyStats,
    List<double>? scoreTrend,
    List<SpeedDataPoint>? speedProfile,
    EventBreakdown? eventBreakdown,
    double? brakingScore,
    double? accelerationScore,
    double? corneringScore,
    double? speedScore,
    double? focusScore,
    double? smoothnessScore,
  }) {
    return AnalyticsState(
      period: period ?? this.period,
      isLoading: isLoading ?? this.isLoading,
      avgScore: avgScore ?? this.avgScore,
      totalDistanceKm: totalDistanceKm ?? this.totalDistanceKm,
      totalDrivingTime: totalDrivingTime ?? this.totalDrivingTime,
      totalTrips: totalTrips ?? this.totalTrips,
      avgSpeedKmh: avgSpeedKmh ?? this.avgSpeedKmh,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      monthlyDistanceKm: monthlyDistanceKm ?? this.monthlyDistanceKm,
      dailyStats: dailyStats ?? this.dailyStats,
      scoreTrend: scoreTrend ?? this.scoreTrend,
      speedProfile: speedProfile ?? this.speedProfile,
      eventBreakdown: eventBreakdown ?? this.eventBreakdown,
      brakingScore: brakingScore ?? this.brakingScore,
      accelerationScore: accelerationScore ?? this.accelerationScore,
      corneringScore: corneringScore ?? this.corneringScore,
      speedScore: speedScore ?? this.speedScore,
      focusScore: focusScore ?? this.focusScore,
      smoothnessScore: smoothnessScore ?? this.smoothnessScore,
    );
  }
}

// ─── ViewModel ────────────────────────────────────────────

class AnalyticsViewModel extends StateNotifier<AnalyticsState> {
  final Ref _ref;

  AnalyticsViewModel(this._ref) : super(const AnalyticsState()) {
    loadAnalytics();
  }

  void changePeriod(AnalyticsPeriod period) {
    if (!mounted) return;
    state = state.copyWith(period: period);
    loadAnalytics();
  }

  Future<void> loadAnalytics() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true);

    try {
      final List<Trip> trips;
      final List<Trip> allTrips;
      final double monthlyDist;

      if (_ref.read(demoTripEnabledProvider)) {
        // Demo trips are a small, fixed fixture rather than live data, so
        // period filtering (which would otherwise drift stale against their
        // hardcoded dates) is skipped — every period shows the same 5 trips.
        allTrips = createDemoTrips();
        trips = allTrips;
        monthlyDist = allTrips.fold<double>(
          0,
          (sum, t) => sum + (t.analytics?.totalDistanceKm ?? 0),
        );
      } else {
        final repo = _ref.read(tripRepositoryProvider);
        final now = DateTime.now();
        final periodDays = _periodDays(state.period);
        final startDate = now.subtract(Duration(days: periodDays));

        trips = await repo.getTripsBetween(startDate, now);
        allTrips = await repo.getAllTrips();

        // Monthly distance (last 30 days)
        final monthStart = now.subtract(const Duration(days: 30));
        final monthTrips = await repo.getTripsBetween(monthStart, now);
        monthlyDist = monthTrips.fold<double>(
          0,
          (sum, t) => sum + (t.analytics?.totalDistanceKm ?? 0),
        );
      }

      _processTrips(trips, allTrips, monthlyDist);
    } catch (_) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false);
    }
  }

  void _processTrips(
    List<Trip> periodTrips,
    List<Trip> allTrips,
    double monthlyDistance,
  ) {
    final withAnalytics = periodTrips
        .where((t) => t.analytics != null)
        .toList();

    // Summary
    double totalDist = 0;
    Duration totalTime = Duration.zero;
    double scoreSum = 0;
    double maxSpeed = 0;
    double speedSum = 0;

    double brakingSum = 0;
    double accelSum = 0;
    double cornerSum = 0;
    double speedScoreSum = 0;
    double focusSum = 0;
    double smoothSum = 0;

    int harshBraking = 0;
    int harshAccel = 0;
    int sharpTurns = 0;
    int speeding = 0;
    int phoneUsage = 0;
    int smoothCount = 0;

    for (final trip in withAnalytics) {
      final a = trip.analytics!;
      totalDist += a.totalDistanceKm;
      totalTime += a.totalDuration;
      scoreSum += a.overallScore;
      if (a.maxSpeedKmh > maxSpeed) maxSpeed = a.maxSpeedKmh;
      speedSum += a.avgSpeedKmh;

      brakingSum += a.brakingScore;
      accelSum += a.accelerationScore;
      cornerSum += a.corneringScore;
      speedScoreSum += a.speedScore;
      focusSum += a.focusScore;
      smoothSum += a.smoothnessScore;

      harshBraking += a.harshBrakingCount;
      harshAccel += a.harshAccelerationCount;
      sharpTurns += a.sharpTurnCount;
      speeding += a.speedingCount;
      phoneUsage += a.phoneUsageCount;

      // Count positive events from trip events
      for (final e in trip.events) {
        if (e.type == DrivingEventType.smoothDriving) smoothCount++;
      }
    }

    final count = withAnalytics.length;
    final avgScore = count > 0 ? scoreSum / count : 0.0;
    final avgSpeed = count > 0 ? speedSum / count : 0.0;

    // Daily stats aggregation
    final dailyMap = <String, DayStats>{};
    for (final trip in withAnalytics) {
      final key =
          '${trip.startTime.year}-${trip.startTime.month}-${trip.startTime.day}';
      final existing = dailyMap[key];
      final a = trip.analytics!;

      if (existing != null) {
        dailyMap[key] = DayStats(
          date: DateTime(
            trip.startTime.year,
            trip.startTime.month,
            trip.startTime.day,
          ),
          score:
              (existing.score * existing.tripCount + a.overallScore) /
              (existing.tripCount + 1),
          distanceKm: existing.distanceKm + a.totalDistanceKm,
          drivingTime: existing.drivingTime + a.totalDuration,
          tripCount: existing.tripCount + 1,
          eventCount: existing.eventCount + trip.events.length,
        );
      } else {
        dailyMap[key] = DayStats(
          date: DateTime(
            trip.startTime.year,
            trip.startTime.month,
            trip.startTime.day,
          ),
          score: a.overallScore,
          distanceKm: a.totalDistanceKm,
          drivingTime: a.totalDuration,
          tripCount: 1,
          eventCount: trip.events.length,
        );
      }
    }
    final dailyStats = dailyMap.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    // Score trend (per-trip chronological)
    final scoreTrend = withAnalytics
        .map((t) => t.analytics!.overallScore)
        .toList();

    // Speed profile from last trip with route data
    final speedProfile = <SpeedDataPoint>[];
    final tripsWithRoute = withAnalytics
        .where((t) => t.route.isNotEmpty)
        .toList();
    if (tripsWithRoute.isNotEmpty) {
      final lastTrip = tripsWithRoute.last;
      final routeStart = lastTrip.route.first.timestamp;
      for (final point in lastTrip.route) {
        final offset = point.timestamp.difference(routeStart).inSeconds / 60.0;
        speedProfile.add(SpeedDataPoint(offset, point.speedKmh));
      }
    }

    if (!mounted) return;

    state = state.copyWith(
      isLoading: false,
      avgScore: avgScore,
      totalDistanceKm: totalDist,
      totalDrivingTime: totalTime,
      totalTrips: periodTrips.length,
      avgSpeedKmh: avgSpeed,
      maxSpeedKmh: maxSpeed,
      monthlyDistanceKm: monthlyDistance,
      dailyStats: dailyStats,
      scoreTrend: scoreTrend,
      speedProfile: speedProfile,
      eventBreakdown: EventBreakdown(
        harshBraking: harshBraking,
        harshAcceleration: harshAccel,
        sharpTurns: sharpTurns,
        speeding: speeding,
        phoneUsage: phoneUsage,
        smoothDriving: smoothCount,
      ),
      brakingScore: count > 0 ? brakingSum / count : 0,
      accelerationScore: count > 0 ? accelSum / count : 0,
      corneringScore: count > 0 ? cornerSum / count : 0,
      speedScore: count > 0 ? speedScoreSum / count : 0,
      focusScore: count > 0 ? focusSum / count : 0,
      smoothnessScore: count > 0 ? smoothSum / count : 0,
    );
  }

  int _periodDays(AnalyticsPeriod period) {
    switch (period) {
      case AnalyticsPeriod.week:
        return 7;
      case AnalyticsPeriod.month:
        return 30;
      case AnalyticsPeriod.threeMonths:
        return 90;
    }
  }
}

// ─── Provider ─────────────────────────────────────────────

final analyticsProvider =
    StateNotifierProvider<AnalyticsViewModel, AnalyticsState>((ref) {
      ref.watch(tripRepositoryProvider);
      ref.watch(demoTripEnabledProvider);
      return AnalyticsViewModel(ref);
    });

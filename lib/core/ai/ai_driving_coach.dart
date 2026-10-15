import 'dart:math';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/scoring/driver_scoring_engine.dart';
import 'package:trip_pulse_ai/core/scoring/models/driver_score.dart';
import 'package:trip_pulse_ai/core/ai/models/coach_report.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class CoachInsight {
  final String title;
  final String message;
  final InsightPriority priority;
  final String? actionableAdvice;
  final String emoji;

  const CoachInsight({
    required this.title,
    required this.message,
    required this.priority,
    this.actionableAdvice,
    required this.emoji,
  });
}

enum InsightPriority { critical, important, moderate, positive }

class AiDrivingCoach {
  // ─────────────────────────────────────────────────────────
  // Trip Feedback Report
  // ─────────────────────────────────────────────────────────

  /// Generate a comprehensive trip feedback report.
  TripFeedbackReport generateTripReport(Trip trip) {
    final analytics = trip.analytics ?? TripAnalytics.empty;
    final events = trip.events;
    final tripScore = DriverScoringEngine.computeTripScore(analytics);

    final insights = generateInsights(analytics, events);
    final tips = _generateTripImprovementTips(analytics, events);

    final negativeEvents = events.where((e) => e.isNegative).length;
    final positiveEvents = events.length - negativeEvents;

    // Calculate smooth driving percentage
    final totalDurationSecs = analytics.totalDuration.inSeconds;
    final eventPenaltySeconds = negativeEvents * 5; // ~5s per event
    final smoothSeconds = max(0, totalDurationSecs - eventPenaltySeconds);
    final smoothPercent = totalDurationSecs > 0
        ? (smoothSeconds / totalDurationSecs * 100).clamp(0.0, 100.0)
        : 100.0;

    return TripFeedbackReport(
      tripId: trip.id,
      tripDate: trip.startTime,
      duration: analytics.totalDuration,
      distanceKm: analytics.totalDistanceKm,
      overallScore: tripScore.overall,
      grade: tripScore.grade,
      level: tripScore.level,
      insights: insights,
      improvementTips: tips,
      breakdown: TripScoreBreakdown(
        smoothDriving: tripScore.smoothDriving,
        safeBraking: tripScore.safeBraking,
        smoothAcceleration: tripScore.smoothAcceleration,
        stability: tripScore.stability,
        totalEvents: events.length,
        negativeEvents: negativeEvents,
        positiveEvents: positiveEvents,
        smoothDrivingPercent: smoothPercent,
      ),
    );
  }

  // ─────────────────────────────────────────────────────────
  // Daily Insight Report
  // ─────────────────────────────────────────────────────────

  /// Generate a daily insight report from today's trips.
  DailyInsightReport generateDailyReport(
    List<Trip> todayTrips, {
    List<Trip>? yesterdayTrips,
  }) {
    final today = DateTime.now();

    if (todayTrips.isEmpty) {
      return DailyInsightReport(
        date: today,
        tripCount: 0,
        totalDistanceKm: 0,
        totalDuration: Duration.zero,
        averageScore: 0,
        averageGrade: '-',
        bestTripScore: 0,
        worstTripScore: 0,
        highlights: [
          const CoachInsight(
            title: 'No Trips Today',
            message: 'Start a trip to get your daily insights!',
            priority: InsightPriority.moderate,
            emoji: '🚗',
          ),
        ],
        dailyTips: ['Take a drive today to keep building your score!'],
      );
    }

    final analyticsList = todayTrips
        .where((t) => t.analytics != null)
        .map((t) => t.analytics!)
        .toList();

    if (analyticsList.isEmpty) {
      return DailyInsightReport(
        date: today,
        tripCount: todayTrips.length,
        totalDistanceKm: 0,
        totalDuration: Duration.zero,
        averageScore: 0,
        averageGrade: '-',
        bestTripScore: 0,
        worstTripScore: 0,
        highlights: [],
        dailyTips: [],
      );
    }

    final scores = analyticsList.map((a) => a.overallScore).toList()..sort();
    final avgScore = scores.reduce((a, b) => a + b) / scores.length;
    final bestScore = scores.last;
    final worstScore = scores.first;

    final totalDist = analyticsList
        .map((a) => a.totalDistanceKm)
        .reduce((a, b) => a + b);
    final totalDurMs = analyticsList
        .map((a) => a.totalDuration.inMilliseconds)
        .reduce((a, b) => a + b);

    // Daily highlights
    final highlights = <CoachInsight>[];

    // Aggregate event counts
    final totalHarshBraking = analyticsList
        .map((a) => a.harshBrakingCount)
        .reduce((a, b) => a + b);
    final totalHarshAccel = analyticsList
        .map((a) => a.harshAccelerationCount)
        .reduce((a, b) => a + b);
    final totalSharpTurns = analyticsList
        .map((a) => a.sharpTurnCount)
        .reduce((a, b) => a + b);
    final totalSpeeding = analyticsList
        .map((a) => a.speedingCount)
        .reduce((a, b) => a + b);

    if (avgScore >= 85) {
      highlights.add(
        CoachInsight(
          title: 'Great Day of Driving!',
          message:
              'Average score: ${avgScore.toStringAsFixed(0)}/100 across ${todayTrips.length} trips.',
          priority: InsightPriority.positive,
          emoji: '🌟',
        ),
      );
    } else if (avgScore < 60) {
      highlights.add(
        CoachInsight(
          title: 'Room for Improvement',
          message:
              'Today\'s average: ${avgScore.toStringAsFixed(0)}/100. Focus on your weakest area.',
          priority: InsightPriority.important,
          actionableAdvice: 'Review each trip\'s feedback for specific advice.',
          emoji: '📈',
        ),
      );
    }

    if (totalHarshBraking > 0) {
      highlights.add(
        CoachInsight(
          title: 'Braking Summary',
          message:
              'You braked harshly $totalHarshBraking time${totalHarshBraking > 1 ? 's' : ''} today.',
          priority: totalHarshBraking > 5
              ? InsightPriority.critical
              : InsightPriority.moderate,
          actionableAdvice:
              'Maintain a 3-second following distance to brake smoothly.',
          emoji: '🛑',
        ),
      );
    }

    if (totalHarshAccel > 0) {
      highlights.add(
        CoachInsight(
          title: 'Acceleration Summary',
          message:
              'You accelerated aggressively $totalHarshAccel time${totalHarshAccel > 1 ? 's' : ''} today.',
          priority: InsightPriority.moderate,
          actionableAdvice:
              'Ease onto the throttle — count to 5 reaching cruising speed.',
          emoji: '🏎️',
        ),
      );
    }

    if (totalSharpTurns > 0) {
      highlights.add(
        CoachInsight(
          title: 'Cornering Summary',
          message:
              '$totalSharpTurns sharp turn${totalSharpTurns > 1 ? 's' : ''} detected across your trips.',
          priority: InsightPriority.moderate,
          actionableAdvice:
              'Slow down before curves, accelerate gently through them.',
          emoji: '🔄',
        ),
      );
    }

    if (totalSpeeding > 0) {
      highlights.add(
        CoachInsight(
          title: 'Speeding Summary',
          message:
              'High speed detected $totalSpeeding time${totalSpeeding > 1 ? 's' : ''}. Stay within limits.',
          priority: InsightPriority.critical,
          emoji: '⚡',
        ),
      );
    }

    // Smooth driving highlight
    final avgSmoothness =
        analyticsList.map((a) => a.smoothnessScore).reduce((a, b) => a + b) /
        analyticsList.length;
    if (avgSmoothness >= 85) {
      highlights.add(
        CoachInsight(
          title: 'Smooth Operator',
          message:
              'You maintained smooth driving for ${avgSmoothness.toStringAsFixed(0)}% of your trips today.',
          priority: InsightPriority.positive,
          emoji: '🧈',
        ),
      );
    }

    // Comparison
    DailyComparison? comparison;
    if (yesterdayTrips != null && yesterdayTrips.isNotEmpty) {
      final yAnalytics = yesterdayTrips
          .where((t) => t.analytics != null)
          .map((t) => t.analytics!)
          .toList();
      if (yAnalytics.isNotEmpty) {
        final yAvg =
            yAnalytics.map((a) => a.overallScore).reduce((a, b) => a + b) /
            yAnalytics.length;
        comparison = DailyComparison(
          previousDayAvg: yAvg,
          todayAvg: avgScore,
          delta: avgScore - yAvg,
          isImproved: avgScore > yAvg,
        );
      }
    }

    return DailyInsightReport(
      date: today,
      tripCount: todayTrips.length,
      totalDistanceKm: totalDist,
      totalDuration: Duration(milliseconds: totalDurMs),
      averageScore: avgScore,
      averageGrade: _scoreToGrade(avgScore),
      bestTripScore: bestScore,
      worstTripScore: worstScore,
      highlights: highlights,
      dailyTips: _generateDailyTips(analyticsList),
      comparison: comparison,
    );
  }

  // ─────────────────────────────────────────────────────────
  // Weekly Driving Report
  // ─────────────────────────────────────────────────────────

  /// Generate a weekly driving report.
  WeeklyDrivingReport generateWeeklyReport(
    List<Trip> weekTrips, {
    List<Trip>? previousWeekTrips,
  }) {
    final now = DateTime.now();
    final weekStart = now.subtract(const Duration(days: 7));

    if (weekTrips.isEmpty) {
      return WeeklyDrivingReport(
        weekStart: weekStart,
        weekEnd: now,
        tripCount: 0,
        totalDistanceKm: 0,
        totalDuration: Duration.zero,
        averageScore: 0,
        averageGrade: '-',
        currentLevel: DriverLevel.beginner,
        bestTripScore: 0,
        worstTripScore: 0,
        trend: 0,
        dailyScores: [],
        eventSummary: const WeeklyEventSummary(
          totalHarshBraking: 0,
          totalHarshAcceleration: 0,
          totalSharpTurns: 0,
          totalSuddenStops: 0,
          totalSpeedingEvents: 0,
          totalPhoneUsage: 0,
          worstCategory: '-',
          bestCategory: '-',
        ),
        keyInsights: [
          const CoachInsight(
            title: 'No Trips This Week',
            message: 'Drive more to get weekly reports and track progress!',
            priority: InsightPriority.moderate,
            emoji: '📊',
          ),
        ],
        weeklyTips: ['Start driving to build your weekly report!'],
      );
    }

    final analyticsList = weekTrips
        .where((t) => t.analytics != null)
        .map((t) => t.analytics!)
        .toList();

    if (analyticsList.isEmpty) {
      return WeeklyDrivingReport(
        weekStart: weekStart,
        weekEnd: now,
        tripCount: weekTrips.length,
        totalDistanceKm: 0,
        totalDuration: Duration.zero,
        averageScore: 0,
        averageGrade: '-',
        currentLevel: DriverLevel.beginner,
        bestTripScore: 0,
        worstTripScore: 0,
        trend: 0,
        dailyScores: [],
        eventSummary: const WeeklyEventSummary(
          totalHarshBraking: 0,
          totalHarshAcceleration: 0,
          totalSharpTurns: 0,
          totalSuddenStops: 0,
          totalSpeedingEvents: 0,
          totalPhoneUsage: 0,
          worstCategory: '-',
          bestCategory: '-',
        ),
        keyInsights: [],
        weeklyTips: [],
      );
    }

    final scores = analyticsList.map((a) => a.overallScore).toList()..sort();
    final avgScore = scores.reduce((a, b) => a + b) / scores.length;
    final totalDist = analyticsList
        .map((a) => a.totalDistanceKm)
        .reduce((a, b) => a + b);
    final totalDurMs = analyticsList
        .map((a) => a.totalDuration.inMilliseconds)
        .reduce((a, b) => a + b);

    final driverScore = DriverScoringEngine.computeFromAnalytics(analyticsList);

    // Daily scores breakdown
    final dailyScores = <DayScoreSummary>[];
    for (int i = 6; i >= 0; i--) {
      final day = now.subtract(Duration(days: i));
      final dayStart = DateTime(day.year, day.month, day.day);
      final dayEnd = dayStart.add(const Duration(days: 1));
      final dayTrips = weekTrips.where(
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
        dailyScores.add(
          DayScoreSummary(
            date: dayStart,
            tripCount: dayAnalytics.length,
            averageScore: dayAvg,
          ),
        );
      } else {
        dailyScores.add(
          DayScoreSummary(date: dayStart, tripCount: 0, averageScore: 0),
        );
      }
    }

    // Event aggregation
    final totalHarshBraking = analyticsList
        .map((a) => a.harshBrakingCount)
        .reduce((a, b) => a + b);
    final totalHarshAccel = analyticsList
        .map((a) => a.harshAccelerationCount)
        .reduce((a, b) => a + b);
    final totalSharpTurns = analyticsList
        .map((a) => a.sharpTurnCount)
        .reduce((a, b) => a + b);
    final totalSuddenStops = analyticsList
        .map((a) => a.suddenStopCount)
        .reduce((a, b) => a + b);
    final totalSpeeding = analyticsList
        .map((a) => a.speedingCount)
        .reduce((a, b) => a + b);
    final totalPhoneUsage = analyticsList
        .map((a) => a.phoneUsageCount)
        .reduce((a, b) => a + b);

    final eventCounts = {
      'Braking': totalHarshBraking,
      'Acceleration': totalHarshAccel,
      'Cornering': totalSharpTurns,
      'Sudden Stops': totalSuddenStops,
      'Speeding': totalSpeeding,
      'Phone Usage': totalPhoneUsage,
    };
    final sortedEvents = eventCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final worstCategory = sortedEvents.first.value > 0
        ? sortedEvents.first.key
        : '-';
    final bestCategory = sortedEvents.last.value == 0
        ? sortedEvents.last.key
        : '-';

    // Trend: first half vs second half of week
    final halfIdx = analyticsList.length ~/ 2;
    double trend = 0;
    if (analyticsList.length >= 2) {
      final firstHalf = analyticsList.sublist(0, halfIdx);
      final secondHalf = analyticsList.sublist(halfIdx);
      final firstAvg =
          firstHalf.map((a) => a.overallScore).reduce((a, b) => a + b) /
          firstHalf.length;
      final secondAvg =
          secondHalf.map((a) => a.overallScore).reduce((a, b) => a + b) /
          secondHalf.length;
      trend = secondAvg - firstAvg;
    }

    // Key insights
    final keyInsights = <CoachInsight>[];

    keyInsights.add(
      CoachInsight(
        title: 'Weekly Score',
        message:
            'Average score: ${avgScore.toStringAsFixed(0)}/100 across ${weekTrips.length} trips.',
        priority: avgScore >= 80
            ? InsightPriority.positive
            : InsightPriority.moderate,
        emoji: avgScore >= 80 ? '🏆' : '📊',
      ),
    );

    if (trend > 3) {
      keyInsights.add(
        CoachInsight(
          title: 'Improving Trend',
          message:
              'Your scores improved by ${trend.toStringAsFixed(1)} points through the week!',
          priority: InsightPriority.positive,
          emoji: '📈',
        ),
      );
    } else if (trend < -3) {
      keyInsights.add(
        CoachInsight(
          title: 'Declining Trend',
          message:
              'Your scores dipped by ${(-trend).toStringAsFixed(1)} points later in the week.',
          priority: InsightPriority.important,
          actionableAdvice: 'Stay focused and consistent on every drive.',
          emoji: '📉',
        ),
      );
    }

    if (worstCategory != '-') {
      keyInsights.add(
        CoachInsight(
          title: 'Focus Area: $worstCategory',
          message:
              '$worstCategory had the most events (${sortedEvents.first.value}) this week.',
          priority: InsightPriority.important,
          actionableAdvice: _categoryAdvice(worstCategory),
          emoji: '🎯',
        ),
      );
    }

    // Comparison with previous week
    WeeklyComparison? comparison;
    if (previousWeekTrips != null && previousWeekTrips.isNotEmpty) {
      final prevAnalytics = previousWeekTrips
          .where((t) => t.analytics != null)
          .map((t) => t.analytics!)
          .toList();
      if (prevAnalytics.isNotEmpty) {
        final prevAvg =
            prevAnalytics.map((a) => a.overallScore).reduce((a, b) => a + b) /
            prevAnalytics.length;
        comparison = WeeklyComparison(
          previousWeekAvg: prevAvg,
          thisWeekAvg: avgScore,
          delta: avgScore - prevAvg,
          isImproved: avgScore > prevAvg,
          previousWeekTrips: previousWeekTrips.length,
          thisWeekTrips: weekTrips.length,
        );

        if (comparison.isImproved) {
          keyInsights.add(
            CoachInsight(
              title: 'Week-over-Week Improvement',
              message:
                  'Up ${comparison.delta.toStringAsFixed(1)} points vs last week!',
              priority: InsightPriority.positive,
              emoji: '🚀',
            ),
          );
        }
      }
    }

    return WeeklyDrivingReport(
      weekStart: weekStart,
      weekEnd: now,
      tripCount: weekTrips.length,
      totalDistanceKm: totalDist,
      totalDuration: Duration(milliseconds: totalDurMs),
      averageScore: avgScore,
      averageGrade: _scoreToGrade(avgScore),
      currentLevel: driverScore.level,
      bestTripScore: scores.last,
      worstTripScore: scores.first,
      trend: trend,
      dailyScores: dailyScores,
      eventSummary: WeeklyEventSummary(
        totalHarshBraking: totalHarshBraking,
        totalHarshAcceleration: totalHarshAccel,
        totalSharpTurns: totalSharpTurns,
        totalSuddenStops: totalSuddenStops,
        totalSpeedingEvents: totalSpeeding,
        totalPhoneUsage: totalPhoneUsage,
        worstCategory: worstCategory,
        bestCategory: bestCategory,
      ),
      keyInsights: keyInsights,
      weeklyTips: _generateWeeklyImprovementTips(analyticsList, driverScore),
      comparison: comparison,
    );
  }

  // ─────────────────────────────────────────────────────────
  // Original Insights (per-trip)
  // ─────────────────────────────────────────────────────────

  List<CoachInsight> generateInsights(
    TripAnalytics analytics,
    List<DrivingEvent> events,
  ) {
    final insights = <CoachInsight>[];

    insights.add(_overallFeedback(analytics));

    if (analytics.harshBrakingCount > 0) {
      insights.add(
        CoachInsight(
          title: 'Braking Pattern',
          message:
              'You braked harshly ${analytics.harshBrakingCount} time${analytics.harshBrakingCount > 1 ? 's' : ''}. '
              'This increases brake wear and fuel consumption.',
          priority: analytics.harshBrakingCount > 3
              ? InsightPriority.critical
              : InsightPriority.important,
          actionableAdvice:
              'Try to anticipate traffic flow and brake gradually. '
              'Look further ahead to spot slowdowns early.',
          emoji: '🛑',
        ),
      );
    }

    if (analytics.harshAccelerationCount > 0) {
      insights.add(
        CoachInsight(
          title: 'Acceleration Style',
          message:
              'You accelerated aggressively ${analytics.harshAccelerationCount} time${analytics.harshAccelerationCount > 1 ? 's' : ''}. '
              'Smooth acceleration saves fuel.',
          priority: InsightPriority.moderate,
          actionableAdvice:
              'Accelerate steadily to your target speed. '
              'Imagine an egg under the pedal.',
          emoji: '🏎️',
        ),
      );
    }

    if (analytics.sharpTurnCount > 0) {
      insights.add(
        CoachInsight(
          title: 'Cornering',
          message:
              '${analytics.sharpTurnCount} sharp turn${analytics.sharpTurnCount > 1 ? 's' : ''} detected. '
              'High lateral G-forces reduce tire grip.',
          priority: analytics.sharpTurnCount > 5
              ? InsightPriority.critical
              : InsightPriority.moderate,
          actionableAdvice:
              'Slow down before entering a curve, not during the turn. '
              'Gradual steering inputs improve safety.',
          emoji: '🔄',
        ),
      );
    }

    if (analytics.suddenStopCount > 0) {
      insights.add(
        CoachInsight(
          title: 'Sudden Stops',
          message:
              'You braked suddenly ${analytics.suddenStopCount} time${analytics.suddenStopCount > 1 ? 's' : ''}. '
              'This can cause rear-end collisions.',
          priority: InsightPriority.critical,
          actionableAdvice:
              'Maintain a safe following distance and scan intersections ahead.',
          emoji: '🚨',
        ),
      );
    }

    if (analytics.speedingCount > 0) {
      insights.add(
        CoachInsight(
          title: 'Speed Management',
          message:
              '${analytics.speedingCount} high-speed instance${analytics.speedingCount > 1 ? 's' : ''} recorded. '
              'Maximum speed: ${analytics.maxSpeedKmh.toStringAsFixed(0)} km/h.',
          priority: InsightPriority.critical,
          actionableAdvice:
              'Maintaining speed limits reduces accident risk by up to 50%. '
              'Use cruise control on highways.',
          emoji: '⚡',
        ),
      );
    }

    if (analytics.phoneUsageCount > 0) {
      insights.add(
        CoachInsight(
          title: 'Focus & Attention',
          message:
              'Possible phone handling detected ${analytics.phoneUsageCount} time${analytics.phoneUsageCount > 1 ? 's' : ''}. '
              'Distracted driving is a leading cause of accidents.',
          priority: InsightPriority.critical,
          actionableAdvice:
              'Mount your phone securely and set up navigation before driving. '
              'Enable Do Not Disturb mode.',
          emoji: '📵',
        ),
      );
    }

    insights.add(
      CoachInsight(
        title: 'Fuel Efficiency',
        message:
            'Estimated consumption: ${analytics.fuelEfficiencyEstimate.toStringAsFixed(1)} L/100km. '
            '${_fuelEfficiencyComment(analytics.fuelEfficiencyEstimate)}',
        priority: InsightPriority.moderate,
        emoji: '⛽',
      ),
    );

    // Smooth driving percentage
    final totalNegative =
        analytics.harshBrakingCount +
        analytics.harshAccelerationCount +
        analytics.sharpTurnCount +
        analytics.suddenStopCount +
        analytics.speedingCount;
    final totalSecs = analytics.totalDuration.inSeconds;
    final penaltySecs = totalNegative * 5;
    final smoothSecs = max(0, totalSecs - penaltySecs);
    final smoothPercent = totalSecs > 0
        ? (smoothSecs / totalSecs * 100).clamp(0.0, 100.0)
        : 100.0;

    insights.add(
      CoachInsight(
        title: 'Smooth Driving',
        message:
            'You maintained smooth driving for ${smoothPercent.toStringAsFixed(0)}% of the trip.',
        priority: smoothPercent >= 80
            ? InsightPriority.positive
            : InsightPriority.moderate,
        emoji: smoothPercent >= 80 ? '🧈' : '📊',
      ),
    );

    if (analytics.overallScore >= 85) {
      insights.add(
        const CoachInsight(
          title: 'Excellent Driving!',
          message: 'Your driving was smooth and safe. Keep up the great work!',
          priority: InsightPriority.positive,
          emoji: '🌟',
        ),
      );
    }

    if (analytics.smoothnessScore >= 90 &&
        analytics.harshBrakingCount == 0 &&
        analytics.harshAccelerationCount == 0) {
      insights.add(
        const CoachInsight(
          title: 'Silk Smooth',
          message:
              'Exceptionally smooth driving detected. Your passengers would love this ride!',
          priority: InsightPriority.positive,
          emoji: '🧈',
        ),
      );
    }

    return insights;
  }

  // ─────────────────────────────────────────────────────────
  // Improvement Tips
  // ─────────────────────────────────────────────────────────

  /// Generate contextual improvement tips for a single trip.
  List<String> _generateTripImprovementTips(
    TripAnalytics analytics,
    List<DrivingEvent> events,
  ) {
    final tips = <String>[];

    // Braking tips
    if (analytics.harshBrakingCount > 0) {
      tips.add(
        'Look 12-15 seconds ahead to anticipate stops. '
        'This gives you enough time to brake gently.',
      );
      if (analytics.harshBrakingCount > 3) {
        tips.add(
          'You braked suddenly near ${analytics.harshBrakingCount > 5 ? 'many' : 'several'} points. '
          'Try coasting before applying brakes.',
        );
      }
    }

    // Acceleration tips
    if (analytics.harshAccelerationCount > 0) {
      tips.add(
        'Take 5-8 seconds to reach cruising speed from a stop. '
        'Gradual acceleration reduces fuel usage by up to 20%.',
      );
    }

    // Cornering tips
    if (analytics.sharpTurnCount > 0) {
      tips.add(
        'Reduce speed before turns, not during. '
        'The "slow in, smooth out" technique improves grip and safety.',
      );
    }

    // Speed tips
    if (analytics.speedingCount > 0) {
      tips.add(
        'Use cruise control on highways to maintain consistent speed. '
        'Every 10 km/h over the limit increases fuel consumption by 10%.',
      );
    }

    // Phone usage
    if (analytics.phoneUsageCount > 0) {
      tips.add(
        'Set your destination and music before you start driving. '
        'Even 2 seconds of looking away covers 30+ meters at highway speed.',
      );
    }

    // General tips based on score
    final score = analytics.overallScore;
    if (score < 50) {
      tips.add(
        'Focus on just one skill per trip. Today, try eliminating harsh braking entirely.',
      );
    } else if (score < 70) {
      tips.add(
        'You\'re building good habits. Maintain 3 car lengths of following distance to improve braking scores.',
      );
    } else if (score < 85) {
      tips.add(
        'Solid driving! For the next level, work on feathering the throttle and brake pedal.',
      );
    } else {
      tips.add(
        'Excellent driving! Challenge yourself to maintain this standard for 5 consecutive trips.',
      );
    }

    // Smoothness
    if (analytics.smoothnessScore < 70) {
      tips.add(
        'Practice progressive steering: make small, smooth adjustments rather than jerky corrections.',
      );
    }

    // Stability
    if (analytics.stabilityScore < 70) {
      tips.add(
        'Secure your phone mount firmly and avoid resting your arm on the window — it affects sensor readings and vehicle stability.',
      );
    }

    return tips;
  }

  /// Generate daily tips based on aggregated analytics.
  List<String> _generateDailyTips(dynamic dayAnalyticsList) {
    final dayAnalytics = <TripAnalytics>[];
    if (dayAnalyticsList is Iterable) {
      for (final item in dayAnalyticsList) {
        if (item is TripAnalytics) {
          dayAnalytics.add(item);
        } else if (item != null && item.runtimeType.toString() == 'Trip') {
          final a = (item as dynamic).analytics;
          if (a is TripAnalytics) dayAnalytics.add(a);
        }
      }
    }
    if (dayAnalytics.isEmpty) return ['Drive today to earn your daily tips!'];

    final tips = <String>[];
    final avgScore =
        dayAnalytics.map((a) => a.overallScore).reduce((a, b) => a + b) /
        dayAnalytics.length;

    final totalBraking = dayAnalytics
        .map((a) => a.harshBrakingCount)
        .reduce((a, b) => a + b);
    final totalAccel = dayAnalytics
        .map((a) => a.harshAccelerationCount)
        .reduce((a, b) => a + b);
    final totalDist = dayAnalytics
        .map((a) => a.totalDistanceKm)
        .reduce((a, b) => a + b);

    tips.add(
      'You drove ${totalDist.toStringAsFixed(1)} km across ${dayAnalytics.length} trip${dayAnalytics.length > 1 ? 's' : ''} today.',
    );

    if (avgScore >= 85) {
      tips.add('You\'re in the top tier today! Keep this momentum going.');
    } else if (avgScore >= 70) {
      tips.add('Good day on the road. Push for 85+ tomorrow to level up.');
    } else {
      tips.add(
        'Tomorrow, focus on just one area: '
        '${totalBraking > totalAccel ? 'smoother braking' : 'gentler acceleration'}.',
      );
    }

    if (totalBraking > 3) {
      tips.add(
        'Pro tip: Coast more before stops. Release the gas 100m before a red light.',
      );
    }

    if (totalAccel > 3) {
      tips.add(
        'Challenge: On your next trip, try not to exceed 2000 RPM when accelerating.',
      );
    }

    return tips;
  }

  /// Generate weekly improvement tips.
  List<String> _generateWeeklyImprovementTips(
    dynamic weekAnalyticsList,
    DriverScore driverScore,
  ) {
    final weekAnalytics = <TripAnalytics>[];
    if (weekAnalyticsList is Iterable) {
      for (final item in weekAnalyticsList) {
        if (item is TripAnalytics) {
          weekAnalytics.add(item);
        } else if (item != null && item.runtimeType.toString() == 'Trip') {
          final a = (item as dynamic).analytics;
          if (a is TripAnalytics) weekAnalytics.add(a);
        }
      }
    }
    if (weekAnalytics.isEmpty) return ['Start your first trip to get tips!'];

    final tips = <String>[];
    final avgScore = driverScore.overall;

    // Level-specific tips
    switch (driverScore.level) {
      case DriverLevel.beginner:
        tips.add(
          'Beginner tip: Focus on smooth braking first — it\'s the quickest way to improve your score.',
        );
        tips.add(
          'Try the 3-second rule: maintain at least 3 seconds of following distance.',
        );
      case DriverLevel.intermediate:
        tips.add(
          'Time to refine your acceleration. Practice reaching speed limits in 8-10 seconds smoothly.',
        );
      case DriverLevel.advanced:
        tips.add(
          'Advanced challenge: Complete 3 trips in a row with zero harsh events.',
        );
      case DriverLevel.expert:
        tips.add(
          'Expert tip: Focus on cornering finesse. Enter curves 10% slower, exit smoothly.',
        );
      case DriverLevel.proDriver:
        tips.add(
          'Pro challenge: Maintain your A+ grade for the entire next week!',
        );
    }

    // Trend-based tips
    if (driverScore.trend < -2) {
      tips.add(
        'Your scores are trending down. Remember: consistency beats perfection. '
        'Drive with intention on every trip.',
      );
    } else if (driverScore.trend > 2) {
      tips.add(
        'Great momentum! You\'re improving. Set a personal record target for next week.',
      );
    }

    // Aggregate worst category
    final totalBraking = weekAnalytics
        .map((a) => a.harshBrakingCount)
        .reduce((a, b) => a + b);
    final totalAccel = weekAnalytics
        .map((a) => a.harshAccelerationCount)
        .reduce((a, b) => a + b);
    final totalCorner = weekAnalytics
        .map((a) => a.sharpTurnCount)
        .reduce((a, b) => a + b);

    final distKm = weekAnalytics
        .map((a) => a.totalDistanceKm)
        .reduce((a, b) => a + b);

    tips.add(
      'This week: ${distKm.toStringAsFixed(1)} km across ${weekAnalytics.length} trips, '
      'avg score: ${avgScore.toStringAsFixed(0)}/100.',
    );

    if (totalBraking > totalAccel && totalBraking > totalCorner) {
      tips.add(
        'Your #1 area to improve is braking. '
        'Try coasting more and lifting off the gas earlier.',
      );
    } else if (totalAccel > totalCorner) {
      tips.add(
        'Focus on smoother acceleration this week. '
        'Pretend there\'s a cup of water on your dashboard.',
      );
    } else if (totalCorner > 0) {
      tips.add(
        'Work on your cornering technique. '
        'Start turns from the outside of the lane and apex smoothly.',
      );
    }

    return tips;
  }

  // ─────────────────────────────────────────────────────────
  // Original Weekly Tips (kept for backward compatibility)
  // ─────────────────────────────────────────────────────────

  List<String> generateWeeklyTips(dynamic weekTripsOrAnalytics) {
    final weekAnalytics = <TripAnalytics>[];
    if (weekTripsOrAnalytics is Iterable) {
      for (final item in weekTripsOrAnalytics) {
        if (item is TripAnalytics) {
          weekAnalytics.add(item);
        } else if (item != null && item.runtimeType.toString() == 'Trip') {
          final a = (item as dynamic).analytics;
          if (a is TripAnalytics) weekAnalytics.add(a);
        }
      }
    }
    if (weekAnalytics.isEmpty) {
      return ['Start your first trip to get insights!'];
    }

    final avgScore =
        weekAnalytics.map((t) => t.overallScore).reduce((a, b) => a + b) /
        weekAnalytics.length;

    final tips = <String>[];

    if (avgScore < 60) {
      tips.add(
        'Focus on one improvement area per trip rather than everything at once.',
      );
    }
    if (avgScore >= 60 && avgScore < 80) {
      tips.add(
        'You\'re making progress! Try to reduce harsh braking by looking further ahead.',
      );
    }
    if (avgScore >= 80) {
      tips.add(
        'Great week of driving! Challenge yourself to maintain this consistency.',
      );
    }

    final totalDistance = weekAnalytics
        .map((t) => t.totalDistanceKm)
        .reduce((a, b) => a + b);
    tips.add(
      'You drove ${totalDistance.toStringAsFixed(1)} km across ${weekAnalytics.length} trips this week.',
    );

    return tips;
  }

  // ─────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────

  CoachInsight _overallFeedback(TripAnalytics analytics) {
    final score = analytics.overallScore;
    if (score >= 90) {
      return CoachInsight(
        title: 'Trip Grade: ${analytics.grade}',
        message: 'Outstanding driving! Score: ${score.toStringAsFixed(0)}/100.',
        priority: InsightPriority.positive,
        emoji: '🏆',
      );
    } else if (score >= 70) {
      return CoachInsight(
        title: 'Trip Grade: ${analytics.grade}',
        message:
            'Good driving with room for improvement. Score: ${score.toStringAsFixed(0)}/100.',
        priority: InsightPriority.moderate,
        emoji: '👍',
      );
    } else {
      return CoachInsight(
        title: 'Trip Grade: ${analytics.grade}',
        message:
            'Some driving patterns need attention. Score: ${score.toStringAsFixed(0)}/100.',
        priority: InsightPriority.important,
        actionableAdvice:
            'Review the detailed breakdown below and focus on your weakest area.',
        emoji: '📊',
      );
    }
  }

  String _fuelEfficiencyComment(double efficiency) {
    if (efficiency < 6) return 'Very efficient driving!';
    if (efficiency < 8) return 'Average fuel consumption.';
    if (efficiency < 10) return 'Could be more fuel-efficient.';
    return 'Consider smoother driving to save fuel.';
  }

  String _categoryAdvice(String category) {
    switch (category) {
      case 'Braking':
        return 'Practice looking further ahead and coasting to slow down.';
      case 'Acceleration':
        return 'Ease onto the throttle — smooth acceleration saves fuel and tires.';
      case 'Cornering':
        return 'Slow before curves, not during. Smooth steering = better grip.';
      case 'Sudden Stops':
        return 'Maintain following distance and scan intersections early.';
      case 'Speeding':
        return 'Use cruise control and check your speedometer regularly.';
      case 'Phone Usage':
        return 'Set up everything before driving. Use voice commands.';
      default:
        return 'Keep practicing for consistent improvement.';
    }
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
}

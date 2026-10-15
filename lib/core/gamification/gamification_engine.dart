import 'dart:math';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

// ─── XP Level Thresholds ──────────────────────────────────

/// Driver level based on XP (separate from score-based DriverLevel).
enum GamificationLevel {
  rookie, // 0 XP
  starter, // 500 XP
  regular, // 1500 XP
  skilled, // 3500 XP
  veteran, // 7000 XP
  elite, // 12000 XP
  master, // 20000 XP
  legend, // 35000 XP
  champion, // 55000 XP
  grandMaster; // 80000 XP

  String get label {
    switch (this) {
      case GamificationLevel.rookie:
        return 'Rookie';
      case GamificationLevel.starter:
        return 'Starter';
      case GamificationLevel.regular:
        return 'Regular';
      case GamificationLevel.skilled:
        return 'Skilled';
      case GamificationLevel.veteran:
        return 'Veteran';
      case GamificationLevel.elite:
        return 'Elite';
      case GamificationLevel.master:
        return 'Master';
      case GamificationLevel.legend:
        return 'Legend';
      case GamificationLevel.champion:
        return 'Champion';
      case GamificationLevel.grandMaster:
        return 'Grand Master';
    }
  }

  String get emoji {
    switch (this) {
      case GamificationLevel.rookie:
        return '🔰';
      case GamificationLevel.starter:
        return '⭐';
      case GamificationLevel.regular:
        return '🚗';
      case GamificationLevel.skilled:
        return '🏅';
      case GamificationLevel.veteran:
        return '🎖️';
      case GamificationLevel.elite:
        return '💎';
      case GamificationLevel.master:
        return '👑';
      case GamificationLevel.legend:
        return '🔥';
      case GamificationLevel.champion:
        return '🏆';
      case GamificationLevel.grandMaster:
        return '⚡';
    }
  }

  int get xpRequired {
    switch (this) {
      case GamificationLevel.rookie:
        return 0;
      case GamificationLevel.starter:
        return 500;
      case GamificationLevel.regular:
        return 1500;
      case GamificationLevel.skilled:
        return 3500;
      case GamificationLevel.veteran:
        return 7000;
      case GamificationLevel.elite:
        return 12000;
      case GamificationLevel.master:
        return 20000;
      case GamificationLevel.legend:
        return 35000;
      case GamificationLevel.champion:
        return 55000;
      case GamificationLevel.grandMaster:
        return 80000;
    }
  }

  static GamificationLevel fromXp(int xp) {
    final levels = GamificationLevel.values.reversed;
    for (final level in levels) {
      if (xp >= level.xpRequired) return level;
    }
    return GamificationLevel.rookie;
  }
}

// ─── XP Breakdown ─────────────────────────────────────────

class XpBreakdown {
  final int baseXp;
  final int scoreBonus;
  final int distanceXp;
  final int streakBonus;
  final int cleanTripBonus;
  final int achievementXp;
  final int challengeXp;

  const XpBreakdown({
    this.baseXp = 0,
    this.scoreBonus = 0,
    this.distanceXp = 0,
    this.streakBonus = 0,
    this.cleanTripBonus = 0,
    this.achievementXp = 0,
    this.challengeXp = 0,
  });

  int get total =>
      baseXp +
      scoreBonus +
      distanceXp +
      streakBonus +
      cleanTripBonus +
      achievementXp +
      challengeXp;
}

// ─── Level Progress ───────────────────────────────────────

class LevelProgress {
  final GamificationLevel currentLevel;
  final GamificationLevel nextLevel;
  final int currentXp;
  final int xpForCurrentLevel;
  final int xpForNextLevel;
  final double progressToNext; // 0.0 → 1.0

  const LevelProgress({
    required this.currentLevel,
    required this.nextLevel,
    required this.currentXp,
    required this.xpForCurrentLevel,
    required this.xpForNextLevel,
    required this.progressToNext,
  });

  int get xpNeeded => xpForNextLevel - currentXp;
  bool get isMaxLevel => currentLevel == GamificationLevel.grandMaster;
}

// ─── Gamification Engine ──────────────────────────────────

class GamificationEngine {
  const GamificationEngine();

  /// Calculate XP earned from completing a trip.
  XpBreakdown calculateTripXp({
    required Trip trip,
    required int currentStreak,
  }) {
    final analytics = trip.analytics ?? TripAnalytics.empty;
    final distKm = analytics.totalDistanceKm;
    final score = analytics.overallScore;

    // Base XP: every completed trip earns XP
    const baseXp = 50;

    // Score bonus: higher score = more XP
    final scoreBonus = _scoreXp(score);

    // Distance XP: 5 XP per km, capped at 100 XP
    final distanceXp = min((distKm * 5).round(), 100);

    // Streak bonus: consecutive days multiply
    final streakBonus = _streakXp(currentStreak);

    // Clean trip bonus: no negative events
    final negativeEvents =
        analytics.harshBrakingCount +
        analytics.harshAccelerationCount +
        analytics.sharpTurnCount +
        analytics.suddenStopCount +
        analytics.speedingCount +
        analytics.phoneUsageCount;
    final cleanTripBonus = negativeEvents == 0 ? 75 : 0;

    return XpBreakdown(
      baseXp: baseXp,
      scoreBonus: scoreBonus,
      distanceXp: distanceXp,
      streakBonus: streakBonus,
      cleanTripBonus: cleanTripBonus,
    );
  }

  int _scoreXp(double score) {
    if (score >= 95) return 100;
    if (score >= 85) return 75;
    if (score >= 70) return 50;
    if (score >= 50) return 25;
    return 10;
  }

  int _streakXp(int streak) {
    if (streak >= 30) return 100;
    if (streak >= 14) return 60;
    if (streak >= 7) return 40;
    if (streak >= 3) return 20;
    return 0;
  }

  /// Compute level progress from total XP.
  LevelProgress computeLevelProgress(int totalXp) {
    final current = GamificationLevel.fromXp(totalXp);
    final levels = GamificationLevel.values;
    final currentIdx = levels.indexOf(current);
    final isMax = currentIdx == levels.length - 1;
    final next = isMax ? current : levels[currentIdx + 1];

    final xpForCurrent = current.xpRequired;
    final xpForNext = next.xpRequired;
    final range = xpForNext - xpForCurrent;
    final progress = range > 0
        ? ((totalXp - xpForCurrent) / range).clamp(0.0, 1.0)
        : 1.0;

    return LevelProgress(
      currentLevel: current,
      nextLevel: next,
      currentXp: totalXp,
      xpForCurrentLevel: xpForCurrent,
      xpForNextLevel: xpForNext,
      progressToNext: progress,
    );
  }

  /// Evaluate which achievements were newly unlocked by this trip.
  List<String> evaluateAchievements({
    required Trip trip,
    required int totalTrips,
    required double totalDistanceKm,
    required int currentStreak,
    required Map<String, double> currentProgress,
  }) {
    final analytics = trip.analytics ?? TripAnalytics.empty;
    final newlyUnlocked = <String>[];

    // Distance milestones
    final distanceMilestones = {
      'first_trip': 1.0,
      'km_100': 100.0,
      'km_500': 500.0,
      'km_1000': 1000.0,
      'km_5000': 5000.0,
    };
    for (final entry in distanceMilestones.entries) {
      if (entry.key == 'first_trip') {
        if (totalTrips >= 1 && (currentProgress[entry.key] ?? 0) < 1) {
          newlyUnlocked.add(entry.key);
        }
      } else {
        if (totalDistanceKm >= entry.value &&
            (currentProgress[entry.key] ?? 0) < entry.value) {
          newlyUnlocked.add(entry.key);
        }
      }
    }

    // Trip count milestones
    final tripMilestones = {
      'ten_trips': 10,
      'fifty_trips': 50,
      'hundred_trips': 100,
    };
    for (final entry in tripMilestones.entries) {
      if (totalTrips >= entry.value &&
          (currentProgress[entry.key] ?? 0) < entry.value) {
        newlyUnlocked.add(entry.key);
      }
    }

    // Smooth driver: 5 consecutive trips with score >= 80
    final smoothProg = currentProgress['smooth_driver'] ?? 0;
    if (analytics.overallScore >= 80) {
      if (smoothProg + 1 >= 5 && smoothProg < 5) {
        newlyUnlocked.add('smooth_driver');
      }
    }

    // Eco driver: avg fuel < 6 L/100km for 10 trips
    if (analytics.fuelEfficiencyEstimate > 0 &&
        analytics.fuelEfficiencyEstimate < 6) {
      final ecoProg = currentProgress['eco_driver'] ?? 0;
      if (ecoProg + 1 >= 10 && ecoProg < 10) {
        newlyUnlocked.add('eco_driver');
      }
    }

    // Safe driver: complete 10 trips with zero speeding events (replaces speed_master)
    if (analytics.speedingCount == 0) {
      final safeProg = currentProgress['safe_driver'] ?? 0;
      if (safeProg + 1 >= 10 && safeProg < 10) {
        newlyUnlocked.add('safe_driver');
      }
    }

    // Perfect score — set at 98 (realistically achievable with great driving)
    if (analytics.overallScore >= 98 &&
        (currentProgress['perfect_score'] ?? 0) < 1) {
      newlyUnlocked.add('perfect_score');
    }

    // A+ grade collector
    if (analytics.grade == 'A+') {
      final prog = currentProgress['grade_collector'] ?? 0;
      if (prog + 1 >= 5 && prog < 5) {
        newlyUnlocked.add('grade_collector');
      }
    }

    // Streak achievements
    if (currentStreak >= 7 && (currentProgress['streak_7'] ?? 0) < 7) {
      newlyUnlocked.add('streak_7');
    }
    if (currentStreak >= 30 && (currentProgress['streak_30'] ?? 0) < 30) {
      newlyUnlocked.add('streak_30');
    }

    // Zen driver: 3 trips with 0 negative events
    final negEvents =
        analytics.harshBrakingCount +
        analytics.harshAccelerationCount +
        analytics.sharpTurnCount +
        analytics.suddenStopCount +
        analytics.speedingCount +
        analytics.phoneUsageCount;
    if (negEvents == 0) {
      final zenProg = currentProgress['zen_driver'] ?? 0;
      if (zenProg + 1 >= 3 && zenProg < 3) {
        newlyUnlocked.add('zen_driver');
      }
    }

    // Night owl
    if (trip.startTime.hour >= 22 || trip.startTime.hour < 5) {
      final nightProg = currentProgress['night_driver'] ?? 0;
      if (nightProg + 1 >= 5 && nightProg < 5) {
        newlyUnlocked.add('night_driver');
      }
    }

    return newlyUnlocked;
  }

  /// Compute updated progress values after a trip.
  Map<String, double> computeProgressUpdates({
    required Trip trip,
    required int totalTrips,
    required double totalDistanceKm,
    required int currentStreak,
    required Map<String, double> currentProgress,
  }) {
    final analytics = trip.analytics ?? TripAnalytics.empty;
    final updates = Map<String, double>.from(currentProgress);

    updates['first_trip'] = totalTrips >= 1 ? 1 : 0;
    updates['ten_trips'] = totalTrips.toDouble();
    updates['fifty_trips'] = totalTrips.toDouble();
    updates['hundred_trips'] = totalTrips.toDouble();
    updates['km_100'] = totalDistanceKm;
    updates['km_500'] = totalDistanceKm;
    updates['km_1000'] = totalDistanceKm;
    updates['km_5000'] = totalDistanceKm;
    updates['streak_7'] = currentStreak.toDouble();
    updates['streak_30'] = currentStreak.toDouble();

    if (analytics.overallScore >= 80) {
      updates['smooth_driver'] = (updates['smooth_driver'] ?? 0) + 1;
    } else {
      updates['smooth_driver'] = 0; // reset consecutive
    }

    if (analytics.fuelEfficiencyEstimate > 0 &&
        analytics.fuelEfficiencyEstimate < 6) {
      updates['eco_driver'] = (updates['eco_driver'] ?? 0) + 1;
    }

    // Safe driver: 10 trips with no speeding
    if (analytics.speedingCount == 0) {
      updates['safe_driver'] = (updates['safe_driver'] ?? 0) + 1;
    } else {
      updates['safe_driver'] = 0; // reset on any speeding event
    }

    if (analytics.overallScore >= 98) {
      updates['perfect_score'] = 1;
    }

    if (analytics.grade == 'A+') {
      updates['grade_collector'] = (updates['grade_collector'] ?? 0) + 1;
    }

    final negEvents =
        analytics.harshBrakingCount +
        analytics.harshAccelerationCount +
        analytics.sharpTurnCount +
        analytics.suddenStopCount +
        analytics.speedingCount +
        analytics.phoneUsageCount;
    if (negEvents == 0) {
      updates['zen_driver'] = (updates['zen_driver'] ?? 0) + 1;
    }

    if (trip.startTime.hour >= 22 || trip.startTime.hour < 5) {
      updates['night_driver'] = (updates['night_driver'] ?? 0) + 1;
    }

    return updates;
  }

  /// Evaluate challenge progress from a completed trip.
  /// Returns map of challengeType → increment.
  Map<String, double> evaluateChallengeProgress({required Trip trip}) {
    final analytics = trip.analytics ?? TripAnalytics.empty;
    final updates = <String, double>{};

    // Distance-based challenges
    updates['distance'] = analytics.totalDistanceKm;

    // No harsh braking
    if (analytics.harshBrakingCount == 0) {
      updates['no_harsh_braking'] = 1;
    }

    // Smooth driving (score >= 80)
    if (analytics.overallScore >= 80) {
      updates['smooth_trip'] = analytics.totalDistanceKm;
    }

    // Perfect score
    if (analytics.grade == 'A+') {
      updates['perfect_score'] = 1;
    }

    // Eco driving
    if (analytics.fuelEfficiencyEstimate > 0 &&
        analytics.fuelEfficiencyEstimate < 6) {
      updates['eco_trip'] = 1;
    }

    // Safe driving (no negative events at all)
    final negEvents =
        analytics.harshBrakingCount +
        analytics.harshAccelerationCount +
        analytics.sharpTurnCount +
        analytics.suddenStopCount +
        analytics.speedingCount +
        analytics.phoneUsageCount;
    if (negEvents == 0) {
      updates['safe_day'] = 1;
    }

    return updates;
  }
}

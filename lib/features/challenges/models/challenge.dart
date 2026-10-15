import 'package:equatable/equatable.dart';

// ─── Enums ────────────────────────────────────────────────

enum ChallengeType {
  noHarshBraking,
  smoothTrip,
  distanceGoal,
  perfectScore,
  streakDays,
  fuelSaver,
  nightOwl,
  earlyBird,
  safeDriving,
  ecoTrip,
}

enum ChallengeStatus { active, completed, expired }

enum ChallengeDifficulty {
  easy,
  medium,
  hard;

  String get label {
    switch (this) {
      case ChallengeDifficulty.easy:
        return 'Easy';
      case ChallengeDifficulty.medium:
        return 'Medium';
      case ChallengeDifficulty.hard:
        return 'Hard';
    }
  }

  int get colorValue {
    switch (this) {
      case ChallengeDifficulty.easy:
        return 0xFF2ED8A3;
      case ChallengeDifficulty.medium:
        return 0xFFFFD166;
      case ChallengeDifficulty.hard:
        return 0xFFFF7B7B;
    }
  }

  String get emoji {
    switch (this) {
      case ChallengeDifficulty.easy:
        return '🟢';
      case ChallengeDifficulty.medium:
        return '🟡';
      case ChallengeDifficulty.hard:
        return '🔴';
    }
  }
}

// ─── Challenge Model ──────────────────────────────────────

class Challenge extends Equatable {
  final String id;
  final String title;
  final String description;
  final ChallengeType type;
  final ChallengeStatus status;
  final ChallengeDifficulty difficulty;
  final double targetValue;
  final double currentProgress;
  final int xpReward;
  final DateTime startDate;
  final DateTime endDate;
  final String iconEmoji;

  const Challenge({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.status,
    this.difficulty = ChallengeDifficulty.easy,
    required this.targetValue,
    required this.currentProgress,
    required this.xpReward,
    required this.startDate,
    required this.endDate,
    required this.iconEmoji,
  });

  double get progressPercent =>
      targetValue > 0 ? (currentProgress / targetValue).clamp(0, 1) : 0;

  bool get isCompleted => currentProgress >= targetValue;

  bool get isExpired =>
      DateTime.now().isAfter(endDate) && status != ChallengeStatus.completed;

  Duration get timeRemaining {
    final remaining = endDate.difference(DateTime.now());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  String get timeRemainingLabel {
    final rem = timeRemaining;
    if (rem == Duration.zero) return 'Expired';
    if (rem.inDays > 0) return '${rem.inDays}d left';
    if (rem.inHours > 0) return '${rem.inHours}h left';
    return '${rem.inMinutes}m left';
  }

  Challenge copyWith({ChallengeStatus? status, double? currentProgress}) {
    return Challenge(
      id: id,
      title: title,
      description: description,
      type: type,
      status: status ?? this.status,
      difficulty: difficulty,
      targetValue: targetValue,
      currentProgress: currentProgress ?? this.currentProgress,
      xpReward: xpReward,
      startDate: startDate,
      endDate: endDate,
      iconEmoji: iconEmoji,
    );
  }

  @override
  List<Object?> get props => [id, type, status, currentProgress];
}

// ─── Challenge Templates ──────────────────────────────────

class ChallengeTemplate {
  final String titleTemplate;
  final String descriptionTemplate;
  final ChallengeType type;
  final ChallengeDifficulty difficulty;
  final double targetValue;
  final int xpReward;
  final int durationDays;
  final String iconEmoji;

  const ChallengeTemplate({
    required this.titleTemplate,
    required this.descriptionTemplate,
    required this.type,
    required this.difficulty,
    required this.targetValue,
    required this.xpReward,
    required this.durationDays,
    required this.iconEmoji,
  });

  Challenge toChallenge(String id) {
    final now = DateTime.now();
    return Challenge(
      id: id,
      title: titleTemplate,
      description: descriptionTemplate,
      type: type,
      status: ChallengeStatus.active,
      difficulty: difficulty,
      targetValue: targetValue,
      currentProgress: 0,
      xpReward: xpReward,
      startDate: now,
      endDate: now.add(Duration(days: durationDays)),
      iconEmoji: iconEmoji,
    );
  }
}

class ChallengeDefinitions {
  static const List<ChallengeTemplate> all = [
    // ── Easy ──
    ChallengeTemplate(
      titleTemplate: 'Smooth Operator',
      descriptionTemplate: 'Complete 3 trips with no harsh braking',
      type: ChallengeType.noHarshBraking,
      difficulty: ChallengeDifficulty.easy,
      targetValue: 3,
      xpReward: 150,
      durationDays: 7,
      iconEmoji: '🧈',
    ),
    ChallengeTemplate(
      titleTemplate: 'Road Warrior',
      descriptionTemplate: 'Drive 50 km total',
      type: ChallengeType.distanceGoal,
      difficulty: ChallengeDifficulty.easy,
      targetValue: 50,
      xpReward: 100,
      durationDays: 7,
      iconEmoji: '🛣️',
    ),
    ChallengeTemplate(
      titleTemplate: 'Perfect Drive',
      descriptionTemplate: 'Get an A+ grade on any trip',
      type: ChallengeType.perfectScore,
      difficulty: ChallengeDifficulty.easy,
      targetValue: 1,
      xpReward: 100,
      durationDays: 7,
      iconEmoji: '⭐',
    ),

    // ── Medium ──
    ChallengeTemplate(
      titleTemplate: '7 Day Safe Driving',
      descriptionTemplate: 'Drive 7 days with zero negative events',
      type: ChallengeType.safeDriving,
      difficulty: ChallengeDifficulty.medium,
      targetValue: 7,
      xpReward: 300,
      durationDays: 10,
      iconEmoji: '🛡️',
    ),
    ChallengeTemplate(
      titleTemplate: '100km Smooth Driving',
      descriptionTemplate: 'Drive 100 km with score 80+',
      type: ChallengeType.smoothTrip,
      difficulty: ChallengeDifficulty.medium,
      targetValue: 100,
      xpReward: 250,
      durationDays: 14,
      iconEmoji: '🏎️',
    ),
    ChallengeTemplate(
      titleTemplate: 'Consistency King',
      descriptionTemplate: 'Drive 5 days in a row',
      type: ChallengeType.streakDays,
      difficulty: ChallengeDifficulty.medium,
      targetValue: 5,
      xpReward: 250,
      durationDays: 14,
      iconEmoji: '🔥',
    ),
    ChallengeTemplate(
      titleTemplate: 'No Harsh Braking',
      descriptionTemplate: 'Complete 5 trips with zero harsh braking',
      type: ChallengeType.noHarshBraking,
      difficulty: ChallengeDifficulty.medium,
      targetValue: 5,
      xpReward: 200,
      durationDays: 10,
      iconEmoji: '🚫',
    ),

    // ── Hard ──
    ChallengeTemplate(
      titleTemplate: 'Eco Warrior',
      descriptionTemplate: 'Complete 7 eco-efficient trips (<6 L/100km)',
      type: ChallengeType.ecoTrip,
      difficulty: ChallengeDifficulty.hard,
      targetValue: 7,
      xpReward: 400,
      durationDays: 14,
      iconEmoji: '🌱',
    ),
    ChallengeTemplate(
      titleTemplate: 'Highway Master',
      descriptionTemplate: 'Drive 200 km total',
      type: ChallengeType.distanceGoal,
      difficulty: ChallengeDifficulty.hard,
      targetValue: 200,
      xpReward: 350,
      durationDays: 14,
      iconEmoji: '🏆',
    ),
    ChallengeTemplate(
      titleTemplate: 'Triple A+',
      descriptionTemplate: 'Get 3 trips with A+ grade',
      type: ChallengeType.perfectScore,
      difficulty: ChallengeDifficulty.hard,
      targetValue: 3,
      xpReward: 400,
      durationDays: 14,
      iconEmoji: '💎',
    ),
  ];

  static List<ChallengeTemplate> byDifficulty(ChallengeDifficulty d) =>
      all.where((t) => t.difficulty == d).toList();
}

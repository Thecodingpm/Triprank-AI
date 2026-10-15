import 'package:equatable/equatable.dart';

// ─── Achievement Rarity ───────────────────────────────────

enum AchievementRarity {
  common,
  uncommon,
  rare,
  epic,
  legendary;

  String get label {
    switch (this) {
      case AchievementRarity.common:
        return 'Common';
      case AchievementRarity.uncommon:
        return 'Uncommon';
      case AchievementRarity.rare:
        return 'Rare';
      case AchievementRarity.epic:
        return 'Epic';
      case AchievementRarity.legendary:
        return 'Legendary';
    }
  }

  int get colorValue {
    switch (this) {
      case AchievementRarity.common:
        return 0xFF9E9E9E; // grey
      case AchievementRarity.uncommon:
        return 0xFF2ED8A3; // green
      case AchievementRarity.rare:
        return 0xFF26D9D1; // teal
      case AchievementRarity.epic:
        return 0xFF7C6FF7; // purple
      case AchievementRarity.legendary:
        return 0xFFFFD166; // gold
    }
  }
}

// ─── Achievement Category ─────────────────────────────────

enum AchievementCategory {
  milestones,
  driving,
  streaks,
  mastery,
  special;

  String get label {
    switch (this) {
      case AchievementCategory.milestones:
        return 'Milestones';
      case AchievementCategory.driving:
        return 'Driving';
      case AchievementCategory.streaks:
        return 'Streaks';
      case AchievementCategory.mastery:
        return 'Mastery';
      case AchievementCategory.special:
        return 'Special';
    }
  }

  String get emoji {
    switch (this) {
      case AchievementCategory.milestones:
        return '📍';
      case AchievementCategory.driving:
        return '🚗';
      case AchievementCategory.streaks:
        return '🔥';
      case AchievementCategory.mastery:
        return '🏆';
      case AchievementCategory.special:
        return '⭐';
    }
  }
}

// ─── Achievement Model ────────────────────────────────────

class Achievement extends Equatable {
  final String id;
  final String name;
  final String description;
  final String iconName;
  final AchievementRarity rarity;
  final AchievementCategory category;
  final int xpReward;
  final bool isUnlocked;
  final DateTime? unlockedAt;
  final double progress;
  final double targetValue;

  const Achievement({
    required this.id,
    required this.name,
    required this.description,
    required this.iconName,
    required this.rarity,
    required this.category,
    required this.xpReward,
    this.isUnlocked = false,
    this.unlockedAt,
    this.progress = 0,
    this.targetValue = 1,
  });

  double get progressPercent =>
      targetValue > 0 ? (progress / targetValue).clamp(0, 1) : 0;

  Achievement copyWith({
    bool? isUnlocked,
    DateTime? unlockedAt,
    double? progress,
  }) {
    return Achievement(
      id: id,
      name: name,
      description: description,
      iconName: iconName,
      rarity: rarity,
      category: category,
      xpReward: xpReward,
      isUnlocked: isUnlocked ?? this.isUnlocked,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      progress: progress ?? this.progress,
      targetValue: targetValue,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'iconName': iconName,
    'isUnlocked': isUnlocked ? 1 : 0,
    'unlockedAt': unlockedAt?.toIso8601String(),
    'progress': progress,
    'targetValue': targetValue,
  };

  factory Achievement.fromMap(Map<String, dynamic> map) {
    final def = AchievementDefinitions.byId(map['id'] as String);
    return Achievement(
      id: map['id'] as String,
      name: def?.name ?? map['name'] as String,
      description: def?.description ?? map['description'] as String? ?? '',
      iconName: def?.iconName ?? map['iconName'] as String? ?? '🏅',
      rarity: def?.rarity ?? AchievementRarity.common,
      category: def?.category ?? AchievementCategory.milestones,
      xpReward: def?.xpReward ?? 50,
      isUnlocked: (map['isUnlocked'] as int?) == 1,
      unlockedAt: map['unlockedAt'] != null
          ? DateTime.tryParse(map['unlockedAt'] as String)
          : null,
      progress: (map['progress'] as num?)?.toDouble() ?? 0,
      targetValue: (map['targetValue'] as num?)?.toDouble() ?? 1,
    );
  }

  @override
  List<Object?> get props => [id, isUnlocked, progress];
}

// ─── Achievement Definitions ──────────────────────────────

class AchievementDefinitions {
  static const List<Achievement> all = [
    // ── Milestones ──
    Achievement(
      id: 'first_trip',
      name: 'First Mile',
      description: 'Complete your first trip',
      iconName: '🚗',
      rarity: AchievementRarity.common,
      category: AchievementCategory.milestones,
      xpReward: 50,
      targetValue: 1,
    ),
    Achievement(
      id: 'ten_trips',
      name: 'Regular Driver',
      description: 'Complete 10 trips',
      iconName: '🏅',
      rarity: AchievementRarity.common,
      category: AchievementCategory.milestones,
      xpReward: 100,
      targetValue: 10,
    ),
    Achievement(
      id: 'fifty_trips',
      name: 'Road Veteran',
      description: 'Complete 50 trips',
      iconName: '🎖️',
      rarity: AchievementRarity.uncommon,
      category: AchievementCategory.milestones,
      xpReward: 250,
      targetValue: 50,
    ),
    Achievement(
      id: 'hundred_trips',
      name: 'Century Club',
      description: 'Complete 100 trips',
      iconName: '💯',
      rarity: AchievementRarity.rare,
      category: AchievementCategory.milestones,
      xpReward: 500,
      targetValue: 100,
    ),
    Achievement(
      id: 'km_100',
      name: '100 KM Milestone',
      description: 'Drive 100 km total',
      iconName: '🛣️',
      rarity: AchievementRarity.common,
      category: AchievementCategory.milestones,
      xpReward: 100,
      targetValue: 100,
    ),
    Achievement(
      id: 'km_500',
      name: '500 KM Milestone',
      description: 'Drive 500 km total',
      iconName: '🌍',
      rarity: AchievementRarity.uncommon,
      category: AchievementCategory.milestones,
      xpReward: 250,
      targetValue: 500,
    ),
    Achievement(
      id: 'km_1000',
      name: 'Long Hauler',
      description: 'Drive 1,000 km total',
      iconName: '✈️',
      rarity: AchievementRarity.rare,
      category: AchievementCategory.milestones,
      xpReward: 500,
      targetValue: 1000,
    ),
    Achievement(
      id: 'km_5000',
      name: 'World Traveler',
      description: 'Drive 5,000 km total',
      iconName: '🌏',
      rarity: AchievementRarity.legendary,
      category: AchievementCategory.milestones,
      xpReward: 1000,
      targetValue: 5000,
    ),

    // ── Driving ──
    Achievement(
      id: 'smooth_driver',
      name: 'Smooth Driver',
      description: 'Score 80+ on 5 consecutive trips',
      iconName: '🧈',
      rarity: AchievementRarity.uncommon,
      category: AchievementCategory.driving,
      xpReward: 200,
      targetValue: 5,
    ),
    Achievement(
      id: 'eco_driver',
      name: 'Eco Driver',
      description: 'Maintain < 6 L/100km for 10 trips',
      iconName: '🌱',
      rarity: AchievementRarity.rare,
      category: AchievementCategory.driving,
      xpReward: 300,
      targetValue: 10,
    ),
    Achievement(
      id: 'speed_master',
      name: 'Speed Master',
      description: 'Reach 120 km/h safely during a trip',
      iconName: '⚡',
      rarity: AchievementRarity.uncommon,
      category: AchievementCategory.driving,
      xpReward: 150,
      targetValue: 1,
    ),
    Achievement(
      id: 'zen_driver',
      name: 'Zen Driver',
      description: 'Complete 3 trips with zero negative events',
      iconName: '🧘',
      rarity: AchievementRarity.uncommon,
      category: AchievementCategory.driving,
      xpReward: 200,
      targetValue: 3,
    ),
    Achievement(
      id: 'night_driver',
      name: 'Night Owl',
      description: 'Complete 5 trips after 10 PM',
      iconName: '🦉',
      rarity: AchievementRarity.rare,
      category: AchievementCategory.special,
      xpReward: 250,
      targetValue: 5,
    ),

    // ── Mastery ──
    Achievement(
      id: 'perfect_score',
      name: 'Flawless',
      description: 'Get a perfect 100 score on a trip',
      iconName: '💎',
      rarity: AchievementRarity.epic,
      category: AchievementCategory.mastery,
      xpReward: 400,
      targetValue: 1,
    ),
    Achievement(
      id: 'grade_collector',
      name: 'Grade Collector',
      description: 'Get 5 trips with A+ grade',
      iconName: '🌟',
      rarity: AchievementRarity.rare,
      category: AchievementCategory.mastery,
      xpReward: 350,
      targetValue: 5,
    ),

    // ── Streaks ──
    Achievement(
      id: 'streak_7',
      name: 'Week Warrior',
      description: 'Drive 7 days in a row',
      iconName: '🔥',
      rarity: AchievementRarity.uncommon,
      category: AchievementCategory.streaks,
      xpReward: 200,
      targetValue: 7,
    ),
    Achievement(
      id: 'streak_30',
      name: 'Monthly Master',
      description: 'Drive 30 days in a row',
      iconName: '👑',
      rarity: AchievementRarity.legendary,
      category: AchievementCategory.streaks,
      xpReward: 1000,
      targetValue: 30,
    ),
  ];

  static Achievement? byId(String id) {
    try {
      return all.firstWhere((a) => a.id == id);
    } catch (_) {
      return null;
    }
  }

  static List<Achievement> byCategory(AchievementCategory category) =>
      all.where((a) => a.category == category).toList();

  static List<Achievement> byRarity(AchievementRarity rarity) =>
      all.where((a) => a.rarity == rarity).toList();
}

import 'package:flutter/material.dart';

/// Categories of smart notifications.
enum NotificationCategory {
  scoreImprovement,
  scoreDecline,
  challengeCompleted,
  achievementUnlocked,
  weeklyReport,
  milestone,
  streak,
  levelUp,
  drivingTip,
  inactivity,
}

extension NotificationCategoryX on NotificationCategory {
  String get label {
    switch (this) {
      case NotificationCategory.scoreImprovement:
        return 'Score Update';
      case NotificationCategory.scoreDecline:
        return 'Score Alert';
      case NotificationCategory.challengeCompleted:
        return 'Challenge';
      case NotificationCategory.achievementUnlocked:
        return 'Achievement';
      case NotificationCategory.weeklyReport:
        return 'Weekly Report';
      case NotificationCategory.milestone:
        return 'Milestone';
      case NotificationCategory.streak:
        return 'Streak';
      case NotificationCategory.levelUp:
        return 'Level Up';
      case NotificationCategory.drivingTip:
        return 'Driving Tip';
      case NotificationCategory.inactivity:
        return 'Reminder';
    }
  }

  IconData get icon {
    switch (this) {
      case NotificationCategory.scoreImprovement:
        return Icons.trending_up_rounded;
      case NotificationCategory.scoreDecline:
        return Icons.trending_down_rounded;
      case NotificationCategory.challengeCompleted:
        return Icons.emoji_events_rounded;
      case NotificationCategory.achievementUnlocked:
        return Icons.military_tech_rounded;
      case NotificationCategory.weeklyReport:
        return Icons.bar_chart_rounded;
      case NotificationCategory.milestone:
        return Icons.flag_rounded;
      case NotificationCategory.streak:
        return Icons.local_fire_department_rounded;
      case NotificationCategory.levelUp:
        return Icons.arrow_circle_up_rounded;
      case NotificationCategory.drivingTip:
        return Icons.lightbulb_rounded;
      case NotificationCategory.inactivity:
        return Icons.notifications_active_rounded;
    }
  }

  Color get color {
    switch (this) {
      case NotificationCategory.scoreImprovement:
        return const Color(0xFF2ED8A3);
      case NotificationCategory.scoreDecline:
        return const Color(0xFFFF7B7B);
      case NotificationCategory.challengeCompleted:
        return const Color(0xFFFFD166);
      case NotificationCategory.achievementUnlocked:
        return const Color(0xFF7C6FF7);
      case NotificationCategory.weeklyReport:
        return const Color(0xFF26D9D1);
      case NotificationCategory.milestone:
        return const Color(0xFFFF85A2);
      case NotificationCategory.streak:
        return const Color(0xFFE17055);
      case NotificationCategory.levelUp:
        return const Color(0xFF0984E3);
      case NotificationCategory.drivingTip:
        return const Color(0xFFFFD166);
      case NotificationCategory.inactivity:
        return const Color(0xFFB2BEC3);
    }
  }

  String get emoji {
    switch (this) {
      case NotificationCategory.scoreImprovement:
        return '📈';
      case NotificationCategory.scoreDecline:
        return '📉';
      case NotificationCategory.challengeCompleted:
        return '🎯';
      case NotificationCategory.achievementUnlocked:
        return '🏆';
      case NotificationCategory.weeklyReport:
        return '📊';
      case NotificationCategory.milestone:
        return '🏁';
      case NotificationCategory.streak:
        return '🔥';
      case NotificationCategory.levelUp:
        return '⬆️';
      case NotificationCategory.drivingTip:
        return '💡';
      case NotificationCategory.inactivity:
        return '👋';
    }
  }
}

/// A single smart notification entry.
class SmartNotification {
  final String id;
  final String title;
  final String body;
  final NotificationCategory category;
  final DateTime createdAt;
  final bool isRead;
  final Map<String, dynamic>? payload;

  const SmartNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.createdAt,
    this.isRead = false,
    this.payload,
  });

  SmartNotification copyWith({bool? isRead}) {
    return SmartNotification(
      id: id,
      title: title,
      body: body,
      category: category,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
      payload: payload,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'category': category.index,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'isRead': isRead ? 1 : 0,
    };
  }

  factory SmartNotification.fromMap(Map<String, dynamic> map) {
    return SmartNotification(
      id: map['id'] as String,
      title: map['title'] as String,
      body: map['body'] as String,
      category: NotificationCategory.values[map['category'] as int],
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int),
      isRead: (map['isRead'] as int) == 1,
    );
  }
}

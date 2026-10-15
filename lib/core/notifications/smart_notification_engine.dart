import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:uuid/uuid.dart';
import 'package:trip_pulse_ai/core/notifications/smart_notification.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';

const _uuid = Uuid();

// ─── State ────────────────────────────────────────────────

class SmartNotificationState {
  final List<SmartNotification> notifications;
  final int unreadCount;
  final bool isLoading;

  const SmartNotificationState({
    this.notifications = const [],
    this.unreadCount = 0,
    this.isLoading = true,
  });

  SmartNotificationState copyWith({
    List<SmartNotification>? notifications,
    int? unreadCount,
    bool? isLoading,
  }) {
    return SmartNotificationState(
      notifications: notifications ?? this.notifications,
      unreadCount: unreadCount ?? this.unreadCount,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

// ─── Engine ───────────────────────────────────────────────

class SmartNotificationEngine extends StateNotifier<SmartNotificationState> {
  final Ref _ref;
  Database? _db;
  final String? _ownerId;

  SmartNotificationEngine(this._ref)
    : _ownerId = _ref.read(tripRepositoryProvider).userId,
      super(const SmartNotificationState()) {
    _init();
  }

  Future<Database> get _database async {
    _db ??= await _openDb();
    return _db!;
  }

  Future<Database> _openDb() async {
    final dbPath = await getDatabasesPath();
    final path = join(
      dbPath,
      TripRepository.databaseNameFor(
        _ownerId,
      ).replaceAll('.db', '_notifications.db'),
    );
    return openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE notifications(
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            body TEXT NOT NULL,
            category INTEGER NOT NULL,
            createdAt INTEGER NOT NULL,
            isRead INTEGER DEFAULT 0
          )
        ''');
      },
    );
  }

  Future<void> _init() async {
    if (!mounted) return;
    state = state.copyWith(isLoading: true);
    await _loadNotifications();
    if (!mounted) return;
    state = state.copyWith(isLoading: false);
  }

  Future<void> _loadNotifications() async {
    final db = await _database;
    final maps = await db.query(
      'notifications',
      orderBy: 'createdAt DESC',
      limit: 100,
    );
    final items = maps.map((m) => SmartNotification.fromMap(m)).toList();
    final unread = items.where((n) => !n.isRead).length;
    if (!mounted) return;
    state = state.copyWith(notifications: items, unreadCount: unread);
  }

  // ── Public trigger methods ──────────────────────────────

  /// Called after a trip is completed. Evaluates all smart triggers.
  Future<void> onTripCompleted(Trip trip) async {
    final analytics = trip.analytics;
    if (analytics == null) return;

    if (!mounted) return;
    final repo = _ref.read(tripRepositoryProvider);
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    final previousWeekStart = weekAgo.subtract(const Duration(days: 7));
    final thisWeekTrips = await repo.getTripsBetween(weekAgo, now);
    final prevWeekTrips = await repo.getTripsBetween(
      previousWeekStart,
      weekAgo,
    );

    // 1) Score improvement / decline this week
    await _checkScoreTrend(thisWeekTrips, prevWeekTrips);

    // 2) Clean trip milestone
    if (analytics.harshBrakingCount == 0 &&
        analytics.harshAccelerationCount == 0 &&
        analytics.sharpTurnCount == 0 &&
        analytics.speedingCount == 0) {
      await _pushNotification(
        title: 'Perfect Trip! ✨',
        body:
            'Zero driving events — your smoothest ride yet. Score: ${analytics.overallScore.toStringAsFixed(0)}/100.',
        category: NotificationCategory.milestone,
      );
    }

    // 3) Grade-A trip
    if (analytics.overallScore >= 90) {
      await _pushNotification(
        title: 'A+ Performance! 🌟',
        body:
            'You scored ${analytics.overallScore.toStringAsFixed(0)}/100 on "${trip.name ?? 'your trip'}". Outstanding!',
        category: NotificationCategory.scoreImprovement,
      );
    }

    // 4) Distance milestones
    final allTrips = await repo.getAllTrips();
    final totalKm = allTrips.fold<double>(
      0,
      (sum, t) => sum + (t.analytics?.totalDistanceKm ?? 0),
    );
    for (final milestone in [100.0, 500.0, 1000.0, 5000.0, 10000.0]) {
      final prevTotal = totalKm - analytics.totalDistanceKm;
      if (prevTotal < milestone && totalKm >= milestone) {
        await _pushNotification(
          title: '${milestone.toInt()} km Tracked! 🏁',
          body:
              'You\'ve tracked ${totalKm.toStringAsFixed(0)} km with TripPulse AI.',
          category: NotificationCategory.milestone,
        );
        break;
      }
    }

    // 5) Trip count milestones
    final tripCount = allTrips.length;
    for (final m in [10, 25, 50, 100, 250, 500]) {
      if (tripCount == m) {
        await _pushNotification(
          title: '$m Trips Completed! 🚗',
          body:
              'You\'ve completed $m trips. Keep building your driving profile!',
          category: NotificationCategory.milestone,
        );
        break;
      }
    }

    // 6) Driving tip based on worst area
    await _generateContextualTip(analytics);
  }

  /// Called when an achievement is unlocked.
  Future<void> onAchievementUnlocked(String title, int xpReward) async {
    await _pushNotification(
      title: 'Achievement Unlocked! 🏆',
      body: '$title — +$xpReward XP earned.',
      category: NotificationCategory.achievementUnlocked,
    );
  }

  /// Called when a challenge is completed.
  Future<void> onChallengeCompleted(String title, int xpReward) async {
    await _pushNotification(
      title: 'Challenge Complete! 🎯',
      body: '$title — +$xpReward XP. Check your next challenge!',
      category: NotificationCategory.challengeCompleted,
    );
  }

  /// Called when the user levels up.
  Future<void> onLevelUp(int newLevel, String levelTitle) async {
    await _pushNotification(
      title: 'Level Up! ⬆️',
      body: 'You reached Level $newLevel — $levelTitle. New rewards unlocked!',
      category: NotificationCategory.levelUp,
    );
  }

  /// Called when a streak milestone is hit.
  Future<void> onStreakMilestone(int days) async {
    await _pushNotification(
      title: '$days-Day Streak! 🔥',
      body:
          'You\'ve tracked trips $days days in a row. Keep the momentum going!',
      category: NotificationCategory.streak,
    );
  }

  /// Called when a weekly report is generated and ready.
  Future<void> onWeeklyReportReady({
    required double avgScore,
    required int tripCount,
    required double totalKm,
    required double scoreTrend,
  }) async {
    final trendText = scoreTrend > 0
        ? '↑ ${scoreTrend.toStringAsFixed(1)} pts'
        : scoreTrend < 0
        ? '↓ ${(-scoreTrend).toStringAsFixed(1)} pts'
        : 'steady';

    await _pushNotification(
      title: 'Weekly Driving Report Ready 📊',
      body:
          '$tripCount trips · ${totalKm.toStringAsFixed(0)} km · Score: ${avgScore.toStringAsFixed(0)} ($trendText)',
      category: NotificationCategory.weeklyReport,
    );
  }

  /// Mark a single notification as read.
  Future<void> markAsRead(String id) async {
    final db = await _database;
    await db.update(
      'notifications',
      {'isRead': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (!mounted) return;
    final updated = state.notifications
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();
    if (!mounted) return;
    state = state.copyWith(
      notifications: updated,
      unreadCount: updated.where((n) => !n.isRead).length,
    );
  }

  /// Mark all notifications as read.
  Future<void> markAllAsRead() async {
    final db = await _database;
    await db.update('notifications', {'isRead': 1});
    if (!mounted) return;
    final updated = state.notifications
        .map((n) => n.copyWith(isRead: true))
        .toList();
    if (!mounted) return;
    state = state.copyWith(notifications: updated, unreadCount: 0);
  }

  /// Delete a single notification.
  Future<void> deleteNotification(String id) async {
    final db = await _database;
    await db.delete('notifications', where: 'id = ?', whereArgs: [id]);
    if (!mounted) return;
    final updated = state.notifications.where((n) => n.id != id).toList();
    if (!mounted) return;
    state = state.copyWith(
      notifications: updated,
      unreadCount: updated.where((n) => !n.isRead).length,
    );
  }

  /// Clear all notifications.
  Future<void> clearAll() async {
    final db = await _database;
    await db.delete('notifications');
    if (!mounted) return;
    state = state.copyWith(notifications: [], unreadCount: 0);
  }

  // ── Internal helpers ────────────────────────────────────

  Future<void> _checkScoreTrend(
    List<Trip> thisWeek,
    List<Trip> prevWeek,
  ) async {
    final thisCompleted = thisWeek.where((t) => t.analytics != null).toList();
    final prevCompleted = prevWeek.where((t) => t.analytics != null).toList();

    if (thisCompleted.length < 2 || prevCompleted.isEmpty) return;

    final thisAvg =
        thisCompleted
            .map((t) => t.analytics!.overallScore)
            .reduce((a, b) => a + b) /
        thisCompleted.length;
    final prevAvg =
        prevCompleted
            .map((t) => t.analytics!.overallScore)
            .reduce((a, b) => a + b) /
        prevCompleted.length;

    final delta = thisAvg - prevAvg;

    if (delta >= 5) {
      await _pushNotification(
        title: 'Your driving score improved this week! 📈',
        body:
            'Average score up ${delta.toStringAsFixed(1)} points to ${thisAvg.toStringAsFixed(0)}/100. Great progress!',
        category: NotificationCategory.scoreImprovement,
      );
    } else if (delta <= -5) {
      await _pushNotification(
        title: 'Score dipped this week 📉',
        body:
            'Your average dropped ${(-delta).toStringAsFixed(1)} points to ${thisAvg.toStringAsFixed(0)}/100. Let\'s bounce back!',
        category: NotificationCategory.scoreDecline,
      );
    }
  }

  Future<void> _generateContextualTip(dynamic analytics) async {
    final scores = {
      'braking': analytics.brakingScore as double,
      'acceleration': analytics.accelerationScore as double,
      'cornering': analytics.corneringScore as double,
      'speed': analytics.speedScore as double,
    };

    final weakest = scores.entries.reduce((a, b) => a.value < b.value ? a : b);

    if (weakest.value >= 80) return; // all scores good

    final tips = {
      'braking':
          'Try increasing your following distance to brake more gradually.',
      'acceleration':
          'Ease onto the gas pedal — smooth starts save fuel and improve your score.',
      'cornering':
          'Slow down before curves, not during them, for smoother cornering.',
      'speed': 'Watch your speed in school zones and residential areas.',
    };

    await _pushNotification(
      title:
          'Driving Tip: ${weakest.key[0].toUpperCase()}${weakest.key.substring(1)} 💡',
      body: tips[weakest.key]!,
      category: NotificationCategory.drivingTip,
    );
  }

  Future<void> _pushNotification({
    required String title,
    required String body,
    required NotificationCategory category,
  }) async {
    final notification = SmartNotification(
      id: _uuid.v4(),
      title: title,
      body: body,
      category: category,
      createdAt: DateTime.now(),
    );

    // Persist to DB
    final db = await _database;
    await db.insert(
      'notifications',
      notification.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    // Update state
    if (!mounted) return;
    final updated = [notification, ...state.notifications];
    if (!mounted) return;
    state = state.copyWith(
      notifications: updated,
      unreadCount: updated.where((n) => !n.isRead).length,
    );

    // Push OS notification
    final notifService = _ref.read(notificationServiceProvider);
    await notifService.initialize();
    if (!mounted) return;

    final channelMap = {
      NotificationCategory.scoreImprovement: ('score_updates', 'Score Updates'),
      NotificationCategory.scoreDecline: ('score_updates', 'Score Updates'),
      NotificationCategory.challengeCompleted: ('challenges', 'Challenges'),
      NotificationCategory.achievementUnlocked: (
        'achievements',
        'Achievements',
      ),
      NotificationCategory.weeklyReport: ('reports', 'Reports'),
      NotificationCategory.milestone: ('milestones', 'Milestones'),
      NotificationCategory.streak: ('streaks', 'Streaks'),
      NotificationCategory.levelUp: ('level_ups', 'Level Ups'),
      NotificationCategory.drivingTip: ('tips', 'Driving Tips'),
      NotificationCategory.inactivity: ('reminders', 'Reminders'),
    };

    final channel = channelMap[category]!;
    await notifService.showSmartNotification(
      title: title,
      body: body,
      channel: channel.$1,
      channelName: channel.$2,
    );
  }
}

final smartNotificationProvider =
    StateNotifierProvider<SmartNotificationEngine, SmartNotificationState>((
      ref,
    ) {
      ref.watch(tripRepositoryProvider);
      return SmartNotificationEngine(ref);
    });

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (kDebugMode) {
    debugPrint('FCM Background message: ${message.messageId}');
  }
}

class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  FirebaseAuth get _auth => FirebaseAuth.instance;

  static const String channelLiveRaces = 'live_races_channel';
  static const String channelTripUpdates = 'trip_updates';
  static const String channelAchievements = 'achievements';
  static const String channelLeaderboard = 'leaderboard_channel';
  static const String channelStreaks = 'streaks_channel';
  static const String channelReminders = 'reminders';

  bool _initialized = false;
  bool _fcmConfigured = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      // 0. Initialize Timezone database for localized country/device schedules
      tz.initializeTimeZones();

      // 1. Android & iOS Initialization Settings
      const androidSettings = AndroidInitializationSettings(
        '@mipmap/ic_launcher',
      );
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      const settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // 2. Register Channels on Android
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelLiveRaces,
            'Live Sprint Battles',
            description:
                'Instant alerts when a live 1v1 sprint challenge is created',
            importance: Importance.max,
            enableVibration: true,
            playSound: true,
          ),
        );

        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelTripUpdates,
            'Trip Scores & Analytics',
            description: 'Post-drive score summaries and driving metrics',
            importance: Importance.high,
            playSound: true,
          ),
        );

        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelAchievements,
            'Achievements & Trophies',
            description: 'Milestone badges and reward unlocks',
            importance: Importance.high,
          ),
        );

        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelLeaderboard,
            'Leaderboard & Overtakes',
            description: 'Rivalry alerts and weekly leaderboard resets',
            importance: Importance.high,
          ),
        );

        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelStreaks,
            'Daily Driving Streaks',
            description: 'Daily safe driving streak reminders',
            importance: Importance.defaultImportance,
          ),
        );

        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            channelReminders,
            'Daily Commute Reminders',
            description: 'Daily morning and evening commute motivation',
            importance: Importance.defaultImportance,
          ),
        );
      }

      // 3. Schedule Recurring Country-Localized Daily & Peak-Hour Notifications
      await scheduleDailyReminders();

      // 4. Setup Firebase Cloud Messaging (FCM)
      await _setupFCM();
    } catch (e) {
      if (kDebugMode) debugPrint('NotificationService init error: $e');
    }
  }

  Future<void> _setupFCM() async {
    try {
      final settings = await _fcm.getNotificationSettings();

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await _configureAuthorizedFCM();
      }
    } catch (e) {
      if (kDebugMode) debugPrint('FCM Setup error: $e');
    }
  }

  Future<bool> requestPermission() async {
    await initialize();
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.requestNotificationsPermission();

      final settings = await _fcm.requestPermission(
        alert: true,
        badge: true,
        sound: true,
        provisional: false,
      );
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (granted) await _configureAuthorizedFCM();
      return granted;
    } catch (e) {
      if (kDebugMode) debugPrint('Notification permission error: $e');
      return false;
    }
  }

  Future<void> _configureAuthorizedFCM() async {
    if (_fcmConfigured) return;
    _fcmConfigured = true;
    try {
      // Auto-subscribe to global topics for announcements & match alerts
      await _fcm.subscribeToTopic('all_drivers');
      await _fcm.subscribeToTopic('live_races');
      await _fcm.subscribeToTopic('leaderboard_alerts');

      final token = await _fcm.getToken();
      if (token != null) {
        await _saveTokenToProfile(token);
      }

      _fcm.onTokenRefresh.listen(_saveTokenToProfile);

      // Handle foreground notifications
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        final notification = message.notification;
        if (notification != null) {
          _show(
            id: message.hashCode,
            title: notification.title ?? 'TripRank AI',
            body: notification.body ?? '',
            channel: channelLiveRaces,
            channelName: 'Live Sprint Battles',
          );
        }
      });
    } catch (e) {
      _fcmConfigured = false;
      if (kDebugMode) debugPrint('FCM activation error: $e');
    }
  }

  Future<void> _saveTokenToProfile(String token) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    try {
      final data = {
        'fcmToken': token,
        'lastTokenUpdate': FieldValue.serverTimestamp(),
      };
      await _firestore
          .collection('users')
          .doc(uid)
          .set(data, SetOptions(merge: true));
      await _firestore
          .collection('user_profiles')
          .doc(uid)
          .set(data, SetOptions(merge: true));
    } catch (_) {}
  }

  void _onNotificationTapped(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) {
      if (kDebugMode) debugPrint('Notification tapped with payload: $payload');
    }
  }

  // ─── High-Retention Trigger Methods ──────────────────────────────────────

  /// 🏎️ Live 1v1 Race challenge notification
  Future<void> showLiveRaceInvitation({
    required String hostName,
    required String roomCode,
    required double distanceMeters,
  }) async {
    final distStr = distanceMeters == 400
        ? '400m Drag'
        : (distanceMeters == 1000 ? '1km Sprint' : 'Open Cruise');

    await _show(
      id: roomCode.hashCode,
      title: '🏎️ Live 1v1 Sprint Challenge!',
      body: '$hostName started a $distStr! Room #$roomCode — Tap to race.',
      channel: channelLiveRaces,
      channelName: 'Live Sprint Battles',
    );
  }

  /// 🚗 Post-drive summary
  Future<void> showTripCompleted({
    required String tripName,
    required double score,
    required String grade,
  }) async {
    await _show(
      id: 1,
      title: 'Trip Completed! 🚗',
      body: '$tripName — Score: ${score.toStringAsFixed(0)} ($grade)',
      channel: channelTripUpdates,
      channelName: 'Trip Updates',
    );
  }

  /// 🚗 Rich post-drive notification with distance & XP
  Future<void> showTripCompletedDetailed({
    required double score,
    required int xp,
    required String grade,
    required double distanceKm,
  }) async {
    final scoreInt = score.round();
    final distStr = '${distanceKm.toStringAsFixed(1)} km';

    await _show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: '🚗 Trip Recorded: $scoreInt/100 ($grade Grade)',
      body: 'You drove $distStr and earned +$xp XP! Check your updated rank.',
      channel: channelTripUpdates,
      channelName: 'Trip Updates',
    );
  }

  /// 🚗 Auto-drive detected and trip started hands-free
  Future<void> showAutoDriveStarted({required double speedMph}) async {
    final speedInt = speedMph.round();
    await _show(
      id: 998,
      title: '🚗 Drive Detected! ($speedInt mph)',
      body: 'TripRank AI is recording your trip hands-free.',
      channel: channelTripUpdates,
      channelName: 'Trip Updates',
    );
  }

  /// 🚗 Driving milestone (periodic wrist buzz / notification)
  Future<void> showTripMilestone({
    required double distanceKm,
    required double speedKmh,
    required int score,
  }) async {
    final distStr = '${distanceKm.toStringAsFixed(1)} km';
    final speedInt = speedKmh.round();
    await _show(
      id: 999,
      title: '🚗 Trip Progress: $distStr',
      body: 'Speed: $speedInt km/h • Safety Score: $score/100',
      channel: channelTripUpdates,
      channelName: 'Trip Updates',
    );
  }

  /// 🏆 Trophy / Achievement unlock
  Future<void> showAchievementUnlocked({
    required String achievementTitle,
    required int xpReward,
  }) async {
    await _show(
      id: 2,
      title: 'Achievement Unlocked! 🏆',
      body: '$achievementTitle — +$xpReward XP',
      channel: channelAchievements,
      channelName: 'Achievements',
    );
  }

  /// 🎯 Challenge completion
  Future<void> showChallengeCompleted({
    required String challengeTitle,
    required int xpReward,
  }) async {
    await _show(
      id: 3,
      title: 'Challenge Complete! 🎯',
      body: '$challengeTitle — +$xpReward XP',
      channel: channelAchievements,
      channelName: 'Achievements',
    );
  }

  /// ⚠️ Leaderboard overtake alert
  Future<void> showOvertakeNotification({
    required String rivalName,
    required int newRank,
  }) async {
    await _show(
      id: 998811,
      title: '⚠️ Rank Alert: Overtaken!',
      body:
          '$rivalName just overtook your position (#$newRank). Reclaim your spot!',
      channel: channelLeaderboard,
      channelName: 'Leaderboard & Overtakes',
    );
  }

  /// 🔥 Daily streak guardian
  Future<void> showDailyStreakReminder({required int streakDays}) async {
    await _show(
      id: 778899,
      title: '🔥 Keep your $streakDays-Day Streak Alive!',
      body: 'Take a smooth drive today to maintain your XP multiplier bonus.',
      channel: channelStreaks,
      channelName: 'Daily Driving Streaks',
    );
  }

  Future<void> showDrivingTip(String tip) async {
    await _show(
      id: 4,
      title: 'Driving Tip 💡',
      body: tip,
      channel: 'tips',
      channelName: 'Driving Tips',
    );
  }

  /// General-purpose smart notification push (used by SmartNotificationEngine).
  Future<void> showSmartNotification({
    required String title,
    required String body,
    required String channel,
    required String channelName,
  }) async {
    final id = DateTime.now().millisecondsSinceEpoch % 100000;
    await _show(
      id: id,
      title: title,
      body: body,
      channel: channel,
      channelName: channelName,
    );
  }

  /// Schedules country-localized daily & peak-hour notifications using device local time.
  Future<void> scheduleDailyReminders() async {
    try {
      // 1. Morning Commute Motivation (8:30 AM local device time daily)
      await _scheduleDailyAtTime(
        id: 101,
        title: 'Morning Drive Ready? 🚗',
        body:
            'Drive smooth this morning to earn +150 bonus XP and boost your rank!',
        hour: 8,
        minute: 30,
        channel: channelReminders,
        channelName: 'Daily Commute Reminders',
      );

      // 2. Evening Peak Commute & Streak Alert (6:00 PM local device time daily)
      await _scheduleDailyAtTime(
        id: 102,
        title: '🔥 Keep Your Daily Streak Alive!',
        body:
            'Log a safe drive during your evening commute to protect your streak bonus.',
        hour: 18,
        minute: 0,
        channel: channelStreaks,
        channelName: 'Daily Driving Streaks',
      );

      // 3. Sunday Evening Weekly Leaderboard Recap (Sunday 7:00 PM local time weekly)
      await _scheduleWeeklyAtTime(
        id: 103,
        title: '🏆 Weekly Leaderboard Reset Tonight!',
        body:
            'Check where you rank on the global & city boards before midnight!',
        dayOfWeek: DateTime.sunday,
        hour: 19,
        minute: 0,
        channel: channelLeaderboard,
        channelName: 'Leaderboard & Overtakes',
      );
    } catch (e) {
      if (kDebugMode) debugPrint('Error scheduling daily reminders: $e');
    }
  }

  Future<void> _scheduleDailyAtTime({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    required String channel,
    required String channelName,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduledDate,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          channelName,
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> _scheduleWeeklyAtTime({
    required int id,
    required String title,
    required String body,
    required int dayOfWeek,
    required int hour,
    required int minute,
    required String channel,
    required String channelName,
  }) async {
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    while (scheduledDate.weekday != dayOfWeek || scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduledDate,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  Future<void> _show({
    required int id,
    required String title,
    required String body,
    required String channel,
    required String channelName,
  }) async {
    await _plugin.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel,
          channelName,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );
  }
}

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

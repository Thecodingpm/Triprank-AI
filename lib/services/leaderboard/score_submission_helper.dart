import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/scoring/driver_scoring_engine.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/leaderboard/firestore_leaderboard_service.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

/// Submits the current user's score to the Firestore leaderboard
/// after a trip is completed.
Future<void> submitScoreAfterTrip(dynamic ref, Trip trip) async {
  try {
    final profileService = ref.read(userProfileServiceProvider);
    final leaderboardService = ref.read(firestoreLeaderboardServiceProvider);

    final setupDone = await profileService.isSetupDone();
    if (!setupDone) {
      if (kDebugMode) debugPrint('submitScore skipped: setup not done');
      return;
    }

    // Respect "hide from leaderboards" privacy setting
    final prefs = await SharedPreferences.getInstance();
    final hide = prefs.getBool('settings_hide_from_leaderboards') ?? false;
    if (hide) {
      if (kDebugMode) {
        debugPrint('submitScore skipped: hidden from leaderboards');
      }
      return;
    }

    final displayName = await profileService.getDisplayName();
    final location = await profileService.getLocation();
    final avatarId = await profileService.getAvatarId();
    final vehicle = await profileService.getVehicle();
    final isPro = ref.read(premiumServiceProvider).isPremium;

    // Compute overall driver score from all trips
    final repo = ref.read(tripRepositoryProvider);
    final allTrips = await repo.getAllTrips();
    final analyticsList = allTrips
        .where((t) => t.analytics != null)
        .map((t) => t.analytics!)
        .toList();

    if (analyticsList.isEmpty) {
      if (kDebugMode) debugPrint('submitScore skipped: no analytics');
      return;
    }

    if (kDebugMode) {
      debugPrint('submitScore: computing from ${analyticsList.length} trips');
    }

    final driverScore = DriverScoringEngine.computeFromAnalytics(analyticsList);

    final stats = await repo.getUserStats();
    final totalTrips = allTrips.length;
    final totalDistanceKm = analyticsList.fold<double>(
      0.0,
      (sum, a) => sum + a.totalDistanceKm,
    );
    // All-time personal best top speed (capped at 280 km/h to filter GPS glitches)
    final maxSpeedKmh = analyticsList
        .map((a) => a.maxSpeedKmh)
        .fold(0.0, (best, s) => s > best ? s : best)
        .clamp(0.0, 280.0);
    final xp = stats['xp'] as int? ?? 0;
    final challengePoints = stats['challengePoints'] as int? ?? 0;

    // Keep SQLite user_stats in sync with real trip metrics
    await repo.updateUserStats({
      'totalTrips': totalTrips,
      'totalDistanceKm': totalDistanceKm,
    });

    // Determine level emoji
    final levelEmojis = [
      '🔰',
      '⭐',
      '🚗',
      '🏅',
      '🎖️',
      '💎',
      '👑',
      '🔥',
      '🏆',
      '⚡',
    ];
    final levelIndex = (xp / 1000).floor().clamp(0, 9);
    final levelEmoji = levelEmojis[levelIndex];

    await leaderboardService.submitScore(
      displayName: displayName,
      driverScore: driverScore.overall,
      totalTrips: totalTrips,
      totalDistanceKm: totalDistanceKm,
      challengePoints: challengePoints,
      grade: _gradeFromScore(driverScore.overall),
      xp: xp,
      levelEmoji: levelEmoji,
      city: location['city'] ?? '',
      state: location['state'] ?? '',
      country: location['country'] ?? '',
      countryCode: location['countryCode'] ?? '',
      region: location['region'] ?? '',
      maxSpeedKmh: maxSpeedKmh,
      avatarId: avatarId,
      isPro: isPro,
      vehicle: vehicle.isNotEmpty ? vehicle.shortName : null,
      vehicleEmoji: vehicle.isNotEmpty ? vehicle.emoji : null,
    );
    if (kDebugMode) debugPrint('submitScore: success');

    // Trigger instant post-drive dopamine notification
    ref
        .read(notificationServiceProvider)
        .showTripCompletedDetailed(
          score: driverScore.overall,
          xp: xp,
          grade: _gradeFromScore(driverScore.overall),
          distanceKm: totalDistanceKm,
        );
  } catch (e) {
    if (kDebugMode) debugPrint('submitScoreAfterTrip error: $e');
  }
}

String _gradeFromScore(double score) {
  if (score >= 95) return 'A+';
  if (score >= 85) return 'A';
  if (score >= 75) return 'B+';
  if (score >= 65) return 'B';
  if (score >= 50) return 'C';
  return 'D';
}

/// Re-submits the user's score to the leaderboard (e.g. after un-hiding or on leaderboard view).
Future<void> resubmitScoreToLeaderboard(dynamic ref) async {
  try {
    final profileService = ref.read(userProfileServiceProvider);
    final leaderboardService = ref.read(firestoreLeaderboardServiceProvider);

    final setupDone = await profileService.isSetupDone();
    if (!setupDone) return;

    final displayName = await profileService.getDisplayName();
    final location = await profileService.getLocation();
    final avatarId = await profileService.getAvatarId();
    final vehicle = await profileService.getVehicle();
    final isPro = ref.read(premiumServiceProvider).isPremium;

    final repo = ref.read(tripRepositoryProvider);
    final allTrips = await repo.getAllTrips();
    final analyticsList = allTrips
        .where((t) => t.analytics != null)
        .map((t) => t.analytics!)
        .toList();

    if (analyticsList.isEmpty) return;

    final driverScore = DriverScoringEngine.computeFromAnalytics(analyticsList);

    final stats = await repo.getUserStats();
    final totalTrips = allTrips.length;
    final totalDistanceKm = analyticsList.fold<double>(
      0.0,
      (sum, a) => sum + a.totalDistanceKm,
    );
    // All-time personal best top speed (capped at 280 km/h to filter GPS glitches)
    final maxSpeedKmh = analyticsList
        .map((a) => a.maxSpeedKmh)
        .fold(0.0, (best, s) => s > best ? s : best)
        .clamp(0.0, 280.0);
    final xp = stats['xp'] as int? ?? 0;
    final challengePoints = stats['challengePoints'] as int? ?? 0;

    await repo.updateUserStats({
      'totalTrips': totalTrips,
      'totalDistanceKm': totalDistanceKm,
    });

    final levelEmojis = [
      '🔰',
      '⭐',
      '🚗',
      '🏅',
      '🎖️',
      '💎',
      '👑',
      '🔥',
      '🏆',
      '⚡',
    ];
    final levelIndex = (xp / 1000).floor().clamp(0, 9);
    final levelEmoji = levelEmojis[levelIndex];

    await leaderboardService.submitScore(
      displayName: displayName,
      driverScore: driverScore.overall,
      totalTrips: totalTrips,
      totalDistanceKm: totalDistanceKm,
      challengePoints: challengePoints,
      grade: _gradeFromScore(driverScore.overall),
      xp: xp,
      levelEmoji: levelEmoji,
      city: location['city'] ?? '',
      state: location['state'] ?? '',
      country: location['country'] ?? '',
      countryCode: location['countryCode'] ?? '',
      region: location['region'] ?? '',
      maxSpeedKmh: maxSpeedKmh,
      avatarId: avatarId,
      isPro: isPro,
      vehicle: vehicle.isNotEmpty ? vehicle.shortName : null,
      vehicleEmoji: vehicle.isNotEmpty ? vehicle.emoji : null,
    );
    if (kDebugMode) debugPrint('resubmitScore: success');
  } catch (e) {
    if (kDebugMode) debugPrint('resubmitScoreToLeaderboard error: $e');
  }
}

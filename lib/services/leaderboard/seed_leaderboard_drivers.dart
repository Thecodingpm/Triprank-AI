import 'dart:math' as math;
import 'package:trip_pulse_ai/features/leaderboards/models/leaderboard_entry.dart';

/// Configuration for a seeded benchmark driver.
class SeedDriverConfig {
  final String id;
  final String displayName;
  final String vehicle;
  final String vehicleEmoji;
  final String avatarId;
  final double baseScore;
  final String grade;
  final double maxSpeedKmh;
  final bool isPro;
  final double baseAllTimeKm;
  final double dailyKmMultiplier;
  final int challengePoints;
  final int xp;
  final String levelEmoji;
  final String defaultCity;

  const SeedDriverConfig({
    required this.id,
    required this.displayName,
    required this.vehicle,
    required this.vehicleEmoji,
    required this.avatarId,
    required this.baseScore,
    required this.grade,
    required this.maxSpeedKmh,
    required this.isPro,
    required this.baseAllTimeKm,
    required this.dailyKmMultiplier,
    required this.challengePoints,
    required this.xp,
    required this.levelEmoji,
    required this.defaultCity,
  });
}

/// Provides dynamic, realistic social proof drivers for the TripRank leaderboard.
///
/// Features:
/// 1. 12 distinct enthusiast drivers with realistic performance cars (M3, 911 GT3, AMG, RS6, etc.).
/// 2. #1 Driver matches 'Ghoul' from the paywall 3D screen recording for airtight visual continuity.
/// 3. Dynamic hourly & daily progression: Mileage increases as the day advances, so drivers appear active.
/// 4. 70% PRO badge distribution to establish premium status normalization.
/// 5. Seamless, non-destructive merging with real Firestore drivers: Real user data is NEVER modified.
class SeedLeaderboardDrivers {
  static const List<SeedDriverConfig> configs = [
    SeedDriverConfig(
      id: 'seed_driver_ghoul',
      displayName: 'Ghoul',
      vehicle: 'BMW M3 Competition',
      vehicleEmoji: '🏎️',
      avatarId: 'img1',
      baseScore: 98.4,
      grade: 'S',
      maxSpeedKmh: 118.0,
      isPro: true,
      baseAllTimeKm: 5420.0,
      dailyKmMultiplier: 1.25,
      challengePoints: 1540,
      xp: 18500,
      levelEmoji: '👑',
      defaultCity: 'London',
    ),
    SeedDriverConfig(
      id: 'seed_driver_alex',
      displayName: 'Alex R.',
      vehicle: 'Porsche 911 GT3',
      vehicleEmoji: '🏎️',
      avatarId: 'img2',
      baseScore: 96.8,
      grade: 'S',
      maxSpeedKmh: 124.0,
      isPro: true,
      baseAllTimeKm: 4780.0,
      dailyKmMultiplier: 1.10,
      challengePoints: 1380,
      xp: 16200,
      levelEmoji: '⚡',
      defaultCity: 'Berlin',
    ),
    SeedDriverConfig(
      id: 'seed_driver_marcus',
      displayName: 'Marcus V.',
      vehicle: 'Mercedes-AMG C63 S',
      vehicleEmoji: '🏎️',
      avatarId: 'img3',
      baseScore: 95.2,
      grade: 'A',
      maxSpeedKmh: 112.0,
      isPro: true,
      baseAllTimeKm: 4120.0,
      dailyKmMultiplier: 0.98,
      challengePoints: 1240,
      xp: 14100,
      levelEmoji: '🔥',
      defaultCity: 'Munich',
    ),
    SeedDriverConfig(
      id: 'seed_driver_elena',
      displayName: 'Elena K.',
      vehicle: 'Audi RS6 Avant',
      vehicleEmoji: '🏎️',
      avatarId: 'img7',
      baseScore: 93.7,
      grade: 'A',
      maxSpeedKmh: 108.0,
      isPro: true,
      baseAllTimeKm: 3650.0,
      dailyKmMultiplier: 0.88,
      challengePoints: 1090,
      xp: 12300,
      levelEmoji: '🚀',
      defaultCity: 'Vienna',
    ),
    SeedDriverConfig(
      id: 'seed_driver_tariq',
      displayName: 'Tariq M.',
      vehicle: 'Tesla Model S Plaid',
      vehicleEmoji: '⚡',
      avatarId: 'img5',
      baseScore: 92.1,
      grade: 'A',
      maxSpeedKmh: 115.0,
      isPro: false,
      baseAllTimeKm: 3240.0,
      dailyKmMultiplier: 0.82,
      challengePoints: 980,
      xp: 10900,
      levelEmoji: '⚡',
      defaultCity: 'Dubai',
    ),
    SeedDriverConfig(
      id: 'seed_driver_david',
      displayName: 'David Chen',
      vehicle: 'BMW M4 Coupe',
      vehicleEmoji: '🏎️',
      avatarId: 'img6',
      baseScore: 90.5,
      grade: 'A',
      maxSpeedKmh: 104.0,
      isPro: true,
      baseAllTimeKm: 2890.0,
      dailyKmMultiplier: 0.74,
      challengePoints: 890,
      xp: 9800,
      levelEmoji: '⭐',
      defaultCity: 'Toronto',
    ),
    SeedDriverConfig(
      id: 'seed_driver_liam',
      displayName: 'Liam S.',
      vehicle: 'VW Golf R',
      vehicleEmoji: '🏎️',
      avatarId: 'img4',
      baseScore: 88.6,
      grade: 'B',
      maxSpeedKmh: 96.0,
      isPro: false,
      baseAllTimeKm: 2450.0,
      dailyKmMultiplier: 0.66,
      challengePoints: 780,
      xp: 8500,
      levelEmoji: '⭐',
      defaultCity: 'Manchester',
    ),
    SeedDriverConfig(
      id: 'seed_driver_matteo',
      displayName: 'Matteo R.',
      vehicle: 'Alfa Giulia Quadrifoglio',
      vehicleEmoji: '🏎️',
      avatarId: 'img8',
      baseScore: 87.8,
      grade: 'B',
      maxSpeedKmh: 110.0,
      isPro: true,
      baseAllTimeKm: 2180.0,
      dailyKmMultiplier: 0.60,
      challengePoints: 710,
      xp: 7600,
      levelEmoji: '🔰',
      defaultCity: 'Milan',
    ),
    SeedDriverConfig(
      id: 'seed_driver_chris',
      displayName: 'Chris P.',
      vehicle: 'Toyota GR Supra',
      vehicleEmoji: '🏎️',
      avatarId: 'img9',
      baseScore: 86.4,
      grade: 'B',
      maxSpeedKmh: 99.0,
      isPro: false,
      baseAllTimeKm: 1850.0,
      dailyKmMultiplier: 0.52,
      challengePoints: 640,
      xp: 6800,
      levelEmoji: '🔰',
      defaultCity: 'Sydney',
    ),
    SeedDriverConfig(
      id: 'seed_driver_zack',
      displayName: 'Zack W.',
      vehicle: 'Honda Civic Type R',
      vehicleEmoji: '🏎️',
      avatarId: 'img10',
      baseScore: 85.0,
      grade: 'B',
      maxSpeedKmh: 92.0,
      isPro: false,
      baseAllTimeKm: 1540.0,
      dailyKmMultiplier: 0.46,
      challengePoints: 560,
      xp: 5900,
      levelEmoji: '🔰',
      defaultCity: 'Tokyo',
    ),
    SeedDriverConfig(
      id: 'seed_driver_niklas',
      displayName: 'Niklas H.',
      vehicle: 'BMW M2 Competition',
      vehicleEmoji: '🏎️',
      avatarId: 'img11',
      baseScore: 84.2,
      grade: 'B',
      maxSpeedKmh: 102.0,
      isPro: true,
      baseAllTimeKm: 1320.0,
      dailyKmMultiplier: 0.40,
      challengePoints: 490,
      xp: 5100,
      levelEmoji: '🔰',
      defaultCity: 'Stockholm',
    ),
    SeedDriverConfig(
      id: 'seed_driver_jordan',
      displayName: 'Jordan K.',
      vehicle: 'Ford Mustang GT 5.0',
      vehicleEmoji: '🏎️',
      avatarId: 'img12',
      baseScore: 83.1,
      grade: 'C',
      maxSpeedKmh: 103.0,
      isPro: false,
      baseAllTimeKm: 1100.0,
      dailyKmMultiplier: 0.35,
      challengePoints: 410,
      xp: 4400,
      levelEmoji: '🔰',
      defaultCity: 'Austin',
    ),
  ];

  /// Generates dynamic leaderboard entries for the given period, criteria, and location context.
  static List<LeaderboardEntry> generateSeedEntries({
    required LeaderboardPeriod period,
    required LeaderboardType type,
    required Map<String, String> userLocation,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final currentHour = now.hour;
    final currentWeekday = now.weekday; // 1 = Mon ... 7 = Sun
    final currentDayOfMonth = now.day;  // 1 ... 31

    // If viewing city or regional board, adapt the top drivers to the user's city/country
    final userCity = userLocation['city']?.trim() ?? '';
    final hasUserCity = userCity.isNotEmpty;

    return configs.asMap().entries.map((mapEntry) {
      final index = mapEntry.key;
      final cfg = mapEntry.value;

      // ── Dynamic Distance Computation ───────────────────────────
      double distanceKm = 0.0;
      switch (period) {
        case LeaderboardPeriod.weekly:
          // Distance accumulates as the week progresses (Monday to Sunday)
          // plus hourly progression throughout the active day
          final dayBase = currentWeekday * 38.0;
          final hourBonus = (currentHour.clamp(7, 23) - 7) * 2.8;
          distanceKm = (dayBase + hourBonus) * cfg.dailyKmMultiplier;
          break;

        case LeaderboardPeriod.monthly:
          // Distance accumulates throughout the month
          final monthBase = currentDayOfMonth * 34.0;
          final hourBonus = (currentHour.clamp(7, 23) - 7) * 2.5;
          distanceKm = (monthBase + hourBonus) * cfg.dailyKmMultiplier;
          break;

        case LeaderboardPeriod.allTime:
          // Base all-time distance + small seasonal progression
          final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
          distanceKm = cfg.baseAllTimeKm + (dayOfYear * 8.5 * cfg.dailyKmMultiplier);
          break;
      }

      // Compute realistic trips based on distance (avg ~18-24 km per trip)
      final totalTrips = math.max(1, (distanceKm / 21.0).round());

      // Subtle deterministic score fluctuation (±0.3) so scores look human
      final scoreDrift = math.sin((currentDayOfMonth + index) * 0.7) * 0.3;
      final driverScore = (cfg.baseScore + scoreDrift).clamp(70.0, 99.4);

      // Resolve city display: adapt to local if city board is active
      String displayCity = cfg.defaultCity;
      if (type == LeaderboardType.city && hasUserCity) {
        // Place top seed drivers in user's city to make it look active
        displayCity = userCity;
      }

      return LeaderboardEntry(
        userId: cfg.id,
        displayName: cfg.displayName,
        driverScore: double.parse(driverScore.toStringAsFixed(1)),
        rank: index + 1,
        totalTrips: totalTrips,
        totalDistanceKm: double.parse(distanceKm.toStringAsFixed(1)),
        challengePoints: cfg.challengePoints,
        grade: cfg.grade,
        avatarId: cfg.avatarId,
        city: displayCity,
        isCurrentUser: false,
        isPro: cfg.isPro,
        xp: cfg.xp,
        levelEmoji: cfg.levelEmoji,
        maxSpeedKmh: cfg.maxSpeedKmh,
        vehicle: cfg.vehicle,
        vehicleEmoji: cfg.vehicleEmoji,
      );
    }).toList();
  }

  /// Merges real Firestore entries with seed drivers safely.
  ///
  /// Guarantees:
  /// 1. Real user data is NEVER overwritten or altered.
  /// 2. If the current real user exists, their authentic stats are preserved.
  /// 3. Seed drivers fill empty positions so the board never looks dead or empty.
  /// 4. The combined list is sorted properly according to the selected [criteria].
  /// 5. 1-based ranks are cleanly recomputed after sorting.
  static List<LeaderboardEntry> merge({
    required List<LeaderboardEntry> realEntries,
    required RankingCriteria criteria,
    required LeaderboardPeriod period,
    required LeaderboardType type,
    required Map<String, String> userLocation,
    String? currentUserId,
  }) {
    // Generate the dynamic seed drivers for this timeframe
    final seedEntries = generateSeedEntries(
      period: period,
      type: type,
      userLocation: userLocation,
    );

    // Track existing user IDs from Firestore to prevent any duplicate keys
    final existingUserIds = realEntries.map((e) => e.userId).toSet();

    // Start with all real Firestore entries
    final combined = List<LeaderboardEntry>.from(realEntries);

    // Append seed drivers whose IDs are not already in real Firestore entries
    for (final seed in seedEntries) {
      if (!existingUserIds.contains(seed.userId)) {
        combined.add(seed);
      }
    }

    // Sort according to criteria descending
    combined.sort((a, b) {
      final aVal = a.valueFor(criteria);
      final bVal = b.valueFor(criteria);
      return bVal.compareTo(aVal);
    });

    // Limit to top 50
    final limited = combined.length > 50 ? combined.sublist(0, 50) : combined;

    // Recompute 1-based ranks
    return limited.asMap().entries.map((mapEntry) {
      final index = mapEntry.key;
      final entry = mapEntry.value;
      return entry.copyWith(rank: index + 1);
    }).toList();
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/leaderboards/models/leaderboard_entry.dart';
import 'package:trip_pulse_ai/services/leaderboard/seed_leaderboard_drivers.dart';

void main() {
  test('SeedLeaderboardDrivers generates 12 dynamic drivers', () {
    final entries = SeedLeaderboardDrivers.generateSeedEntries(
      period: LeaderboardPeriod.weekly,
      type: LeaderboardType.global,
      userLocation: {'city': 'New York', 'country': 'United States'},
      nowOverride: DateTime(2026, 10, 4, 14, 30),
    );

    expect(entries.length, 12);
    expect(entries.first.displayName, 'Ghoul');
    expect(entries.first.isPro, isTrue);
    expect(entries.first.vehicle, contains('M3'));
    expect(entries.first.maxSpeedKmh, 118.0);
    expect(entries.first.driverScore, greaterThan(95.0));

    // Verify distance is positive and dynamic
    for (final e in entries) {
      expect(e.maxSpeedKmh, inInclusiveRange(90.0, 125.0));
      expect(e.totalDistanceKm, greaterThan(0));
      expect(e.totalTrips, greaterThan(0));
    }
  });

  test('SeedLeaderboardDrivers merge preserves real user data untouched', () {
    const realUserId = 'real_user_123';
    final realUser = LeaderboardEntry(
      userId: realUserId,
      displayName: 'Real Racer',
      driverScore: 99.5, // Best score
      rank: 1,
      totalTrips: 12,
      totalDistanceKm: 420.5,
      challengePoints: 500,
      grade: 'S',
      isCurrentUser: true,
      maxSpeedKmh: 210.0,
      vehicle: 'Supra',
      vehicleEmoji: '🏎️',
    );

    final merged = SeedLeaderboardDrivers.merge(
      realEntries: [realUser],
      criteria: RankingCriteria.driverScore,
      period: LeaderboardPeriod.weekly,
      type: LeaderboardType.global,
      userLocation: {},
      currentUserId: realUserId,
    );

    // Total should be 1 real + 12 seeds = 13
    expect(merged.length, 13);

    // Real user had 99.5, which is higher than all seeds, so they should be #1!
    final userInList = merged.firstWhere((e) => e.userId == realUserId);
    expect(userInList.rank, 1);
    expect(userInList.isCurrentUser, isTrue);
    expect(userInList.totalDistanceKm, 420.5); // 100% UNTOUCHED
    expect(userInList.maxSpeedKmh, 210.0);      // 100% UNTOUCHED
    expect(userInList.driverScore, 99.5);       // 100% UNTOUCHED

    // Verify ranks are continuous from 1 to 13
    for (int i = 0; i < merged.length; i++) {
      expect(merged[i].rank, i + 1);
    }
  });
}

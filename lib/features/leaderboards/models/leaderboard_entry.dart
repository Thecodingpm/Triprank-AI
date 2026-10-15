import 'package:equatable/equatable.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';

// ─── Enums ────────────────────────────────────────────────

enum LeaderboardPeriod {
  weekly,
  monthly,
  allTime;

  String get label {
    switch (this) {
      case LeaderboardPeriod.weekly:
        return 'Weekly';
      case LeaderboardPeriod.monthly:
        return 'Monthly';
      case LeaderboardPeriod.allTime:
        return 'All Time';
    }
  }
}

enum LeaderboardType {
  city,
  country,
  region,
  global;

  String get label {
    switch (this) {
      case LeaderboardType.city:
        return 'City';
      case LeaderboardType.country:
        return 'Country';
      case LeaderboardType.region:
        return 'Region';
      case LeaderboardType.global:
        return 'Global';
    }
  }

  String get emoji {
    switch (this) {
      case LeaderboardType.city:
        return '🏙️';
      case LeaderboardType.country:
        return '🇺🇳';
      case LeaderboardType.region:
        return '🌏';
      case LeaderboardType.global:
        return '🌍';
    }
  }
}

enum RankingCriteria {
  driverScore,
  totalDistance,
  challengePoints,
  topSpeed;

  String get label {
    switch (this) {
      case RankingCriteria.driverScore:
        return 'Driver Score';
      case RankingCriteria.totalDistance:
        return 'Distance';
      case RankingCriteria.challengePoints:
        return 'Challenge Pts';
      case RankingCriteria.topSpeed:
        return 'Top Speed';
    }
  }

  String get emoji {
    switch (this) {
      case RankingCriteria.driverScore:
        return '⭐';
      case RankingCriteria.totalDistance:
        return '🛣️';
      case RankingCriteria.challengePoints:
        return '🎯';
      case RankingCriteria.topSpeed:
        return '🏎️';
    }
  }

  String valueLabel(LeaderboardEntry entry, [UnitState? unit]) {
    switch (this) {
      case RankingCriteria.driverScore:
        return entry.driverScore.toStringAsFixed(1);
      case RankingCriteria.totalDistance:
        if (unit != null) {
          return unit.formatDistance(entry.totalDistanceKm, decimals: 0);
        }
        return '${entry.totalDistanceKm.toStringAsFixed(0)} km';
      case RankingCriteria.challengePoints:
        return '${entry.challengePoints} pts';
      case RankingCriteria.topSpeed:
        if (unit != null) {
          return unit.formatSpeed(entry.maxSpeedKmh, decimals: 0);
        }
        return '${entry.maxSpeedKmh.toStringAsFixed(0)} km/h';
    }
  }
}

// ─── Model ────────────────────────────────────────────────

class LeaderboardEntry extends Equatable {
  final String userId;
  final String displayName;
  final double driverScore;
  final int rank;
  final int totalTrips;
  final double totalDistanceKm;
  final int challengePoints;
  final String grade;
  final String? avatarUrl;
  final String? avatarId;
  final String? city;
  final bool isCurrentUser;
  final bool isPro;
  final int xp;
  final String levelEmoji;
  final double maxSpeedKmh;
  final String? vehicle;
  final String? vehicleEmoji;

  const LeaderboardEntry({
    required this.userId,
    required this.displayName,
    required this.driverScore,
    required this.rank,
    required this.totalTrips,
    required this.totalDistanceKm,
    required this.challengePoints,
    required this.grade,
    this.avatarUrl,
    this.avatarId,
    this.city,
    this.isCurrentUser = false,
    this.isPro = false,
    this.xp = 0,
    this.levelEmoji = '🔰',
    this.maxSpeedKmh = 0,
    this.vehicle,
    this.vehicleEmoji,
  });

  LeaderboardEntry copyWith({int? rank}) {
    return LeaderboardEntry(
      userId: userId,
      displayName: displayName,
      driverScore: driverScore,
      rank: rank ?? this.rank,
      totalTrips: totalTrips,
      totalDistanceKm: totalDistanceKm,
      challengePoints: challengePoints,
      grade: grade,
      avatarUrl: avatarUrl,
      avatarId: avatarId,
      city: city,
      isCurrentUser: isCurrentUser,
      isPro: isPro,
      xp: xp,
      levelEmoji: levelEmoji,
      maxSpeedKmh: maxSpeedKmh,
      vehicle: vehicle,
      vehicleEmoji: vehicleEmoji,
    );
  }

  double valueFor(RankingCriteria criteria) {
    switch (criteria) {
      case RankingCriteria.driverScore:
        return driverScore;
      case RankingCriteria.totalDistance:
        return totalDistanceKm;
      case RankingCriteria.challengePoints:
        return challengePoints.toDouble();
      case RankingCriteria.topSpeed:
        return maxSpeedKmh;
    }
  }

  @override
  List<Object?> get props => [userId, driverScore, rank, maxSpeedKmh];
}

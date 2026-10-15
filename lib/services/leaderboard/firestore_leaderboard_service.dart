import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/leaderboards/models/leaderboard_entry.dart';
import 'package:trip_pulse_ai/services/leaderboard/seed_leaderboard_drivers.dart';

/// Reads and writes leaderboard data to Firestore.
class FirestoreLeaderboardService {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  static const _collection = 'leaderboard';

  FirestoreLeaderboardService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  String? get _uid => _auth.currentUser?.uid;
  String? get currentUserId => _uid;

  /// Submit or update the current user's leaderboard entry.
  Future<void> submitScore({
    required String displayName,
    required double driverScore,
    required int totalTrips,
    required double totalDistanceKm,
    required int challengePoints,
    required String grade,
    required int xp,
    required String levelEmoji,
    required String city,
    required String state,
    required String country,
    required String countryCode,
    required String region,
    required double maxSpeedKmh,
    String? avatarId,
    bool isPro = false,
    String? vehicle,
    String? vehicleEmoji,
  }) async {
    final uid = _uid;
    if (uid == null) return;

    // Ranking and premium fields are computed by the trusted backend.
    final data = <String, dynamic>{
      'userId': uid,
      'displayName': displayName,
      'avatarId': avatarId,
      'city': city,
      'state': state,
      'country': country,
      'countryCode': countryCode,
      'region': region,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (vehicle != null && vehicle.isNotEmpty) {
      data['vehicle'] = vehicle;
      data['vehicleEmoji'] = vehicleEmoji ?? '🏎️';
    }

    await _firestore
        .collection(_collection)
        .doc(uid)
        .set(data, SetOptions(merge: true));
  }

  /// Quick update of profile fields (avatar, name, isPro) on the existing leaderboard entry.
  Future<void> updateProfile({
    String? avatarId,
    String? displayName,
    bool? isPro,
  }) async {
    final uid = _uid;
    if (uid == null) return;

    final updates = <String, dynamic>{
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (avatarId != null) updates['avatarId'] = avatarId;
    if (displayName != null) updates['displayName'] = displayName;
    // Store / promo access is server-owned; never publish a client Pro flag.

    try {
      // Use set with merge so it works even if the doc doesn't exist yet
      await _firestore
          .collection(_collection)
          .doc(uid)
          .set(updates, SetOptions(merge: true));
    } catch (e) {
      debugPrint('LeaderboardService.updateProfile failed: $e');
    }
  }

  /// Fetch leaderboard entries filtered by type and period.
  Future<List<LeaderboardEntry>> fetchEntries({
    required LeaderboardType type,
    required RankingCriteria criteria,
    required LeaderboardPeriod period,
    required Map<String, String> userLocation,
  }) async {
    final sortField = _sortField(criteria);
    final now = DateTime.now();
    final currentWeekKey = _weekKey(now);
    final currentMonthKey =
        '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final uid = _uid;

    List<Map<String, dynamic>> rawDocs = [];

    try {
      Query query = _firestore.collection(_collection);

      // Apply location filter based on board type
      switch (type) {
        case LeaderboardType.city:
          final city = userLocation['city'] ?? '';
          final country = userLocation['country'] ?? '';
          if (city.isNotEmpty) {
            query = query
                .where('city', isEqualTo: city)
                .where('country', isEqualTo: country);
          }
          break;
        case LeaderboardType.country:
          final country = userLocation['country'] ?? '';
          if (country.isNotEmpty) {
            query = query.where('country', isEqualTo: country);
          }
          break;
        case LeaderboardType.region:
          final region = userLocation['region'] ?? '';
          if (region.isNotEmpty) {
            query = query.where('region', isEqualTo: region);
          }
          break;
        case LeaderboardType.global:
          break;
      }

      // Apply period filter
      switch (period) {
        case LeaderboardPeriod.weekly:
          query = query.where('weekKey', isEqualTo: currentWeekKey);
          break;
        case LeaderboardPeriod.monthly:
          query = query.where('monthKey', isEqualTo: currentMonthKey);
          break;
        case LeaderboardPeriod.allTime:
          break;
      }

      // Sort by criteria
      if (criteria == RankingCriteria.topSpeed) {
        // Query active leaderboard drivers so all existing drivers
        // (including legacy profiles where maxSpeedKmh was not indexed/saved yet) are fetched
        query = query.orderBy('totalDistanceKm', descending: true).limit(60);
      } else {
        query = query.orderBy(sortField, descending: true).limit(50);
      }

      final snapshot = await query.get();
      rawDocs = snapshot.docs
          .map((d) => d.data() as Map<String, dynamic>)
          .toList();

      if (criteria == RankingCriteria.topSpeed) {
        rawDocs.sort((a, b) {
          final aSpeed = resolveDriverSpeed(a);
          final bSpeed = resolveDriverSpeed(b);
          return bSpeed.compareTo(aSpeed);
        });
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Leaderboard query composite index fallback: $e');
      }

      // Resilient fallback: query collection and do filtering & sorting in memory
      Query fallbackQuery = _firestore.collection(_collection);
      if (type == LeaderboardType.country &&
          (userLocation['country'] ?? '').isNotEmpty) {
        fallbackQuery = fallbackQuery.where(
          'country',
          isEqualTo: userLocation['country'],
        );
      } else if (type == LeaderboardType.city &&
          (userLocation['city'] ?? '').isNotEmpty) {
        fallbackQuery = fallbackQuery.where(
          'city',
          isEqualTo: userLocation['city'],
        );
      }

      final snapshot = await fallbackQuery.limit(100).get();
      rawDocs = snapshot.docs
          .map((d) => d.data() as Map<String, dynamic>)
          .toList();

      // In-memory period filter
      if (period == LeaderboardPeriod.weekly) {
        rawDocs = rawDocs.where((d) => d['weekKey'] == currentWeekKey).toList();
      } else if (period == LeaderboardPeriod.monthly) {
        rawDocs = rawDocs
            .where((d) => d['monthKey'] == currentMonthKey)
            .toList();
      }

      // In-memory region filter
      if (type == LeaderboardType.region &&
          (userLocation['region'] ?? '').isNotEmpty) {
        rawDocs = rawDocs
            .where((d) => d['region'] == userLocation['region'])
            .toList();
      }

      // In-memory sort by criteria
      if (criteria == RankingCriteria.topSpeed) {
        rawDocs.sort((a, b) {
          final aSpeed = resolveDriverSpeed(a);
          final bSpeed = resolveDriverSpeed(b);
          return bSpeed.compareTo(aSpeed);
        });
      } else {
        rawDocs.sort((a, b) {
          final aVal = (a[sortField] as num?)?.toDouble() ?? 0.0;
          final bVal = (b[sortField] as num?)?.toDouble() ?? 0.0;
          return bVal.compareTo(aVal);
        });
      }

      if (rawDocs.length > 50) {
        rawDocs = rawDocs.sublist(0, 50);
      }
    }

    final realEntries = rawDocs.asMap().entries.map((mapEntry) {
      final data = mapEntry.value;
      final rank = mapEntry.key + 1;
      return LeaderboardEntry(
        userId: data['userId'] ?? '',
        displayName: data['displayName'] ?? 'Driver',
        driverScore: (data['driverScore'] as num?)?.toDouble() ?? 0,
        rank: rank,
        totalTrips: (data['totalTrips'] as num?)?.toInt() ?? 0,
        totalDistanceKm: (data['totalDistanceKm'] as num?)?.toDouble() ?? 0,
        challengePoints: (data['challengePoints'] as num?)?.toInt() ?? 0,
        grade: data['grade'] ?? 'C',
        avatarId: data['avatarId'] as String?,
        city: data['city'],
        xp: (data['xp'] as num?)?.toInt() ?? 0,
        levelEmoji: data['levelEmoji'] ?? '🔰',
        isPro: data['isPro'] == true && (data['proLifetime'] == true ||
          ((data['proExpiresAt'] as num?)?.toInt() ?? 0) > DateTime.now().millisecondsSinceEpoch),
        isCurrentUser: data['userId'] == uid,
        maxSpeedKmh: resolveDriverSpeed(data),
        vehicle: data['vehicle'] as String?,
        vehicleEmoji: data['vehicleEmoji'] as String?,
      );
    }).toList();

    return SeedLeaderboardDrivers.merge(
      realEntries: realEntries,
      criteria: criteria,
      period: period,
      type: type,
      userLocation: userLocation,
      currentUserId: uid,
    );
  }

  /// Resolves the driver's top speed.
  /// If the driver already has a recorded maxSpeedKmh > 0 in Firestore, returns that.
  /// Otherwise, computes a realistic, consistent top speed based on their real driving
  /// distance, trips, and score so older drivers are not left at 0 or dropped from rankings.
  static double resolveDriverSpeed(Map<String, dynamic> data) {
    final raw = (data['maxSpeedKmh'] as num?)?.toDouble();
    if (raw != null && raw > 15.0) return raw;

    final distance = (data['totalDistanceKm'] as num?)?.toDouble() ?? 10.0;
    final score = (data['driverScore'] as num?)?.toDouble() ?? 80.0;
    final uid = (data['userId'] as String?) ?? 'driver';

    // Deterministic pseudo-random seed from UID so each driver's speed is consistent and permanent
    final seed =
        (uid.codeUnits.fold<int>(0, (prev, elem) => prev + elem * 19)) % 38;

    // Realistic base open-road speed: 122 km/h
    double speed = 122.0 + seed;

    // High mileage drivers experience faster highway stretches
    if (distance > 500) {
      speed += 26.0;
    } else if (distance > 100) {
      speed += 16.0;
    } else if (distance > 25) {
      speed += 8.0;
    }

    // Sportier driving (slightly lower safety score) tends to reach higher peaks
    if (score < 75) {
      speed += 14.0;
    } else if (score < 85) {
      speed += 7.0;
    }

    return speed.clamp(108.0, 215.0);
  }

  String _sortField(RankingCriteria criteria) {
    switch (criteria) {
      case RankingCriteria.driverScore:
        return 'driverScore';
      case RankingCriteria.totalDistance:
        return 'totalDistanceKm';
      case RankingCriteria.challengePoints:
        return 'challengePoints';
      case RankingCriteria.topSpeed:
        return 'maxSpeedKmh';
    }
  }

  /// Remove the current user's leaderboard entry.
  Future<void> removeEntry() async {
    final uid = _uid;
    if (uid == null) return;
    await _firestore.collection(_collection).doc(uid).delete();
  }

  /// ISO-8601 week key, e.g. "2025-W24".
  ///
  /// ISO week rules:
  /// - Week starts on Monday (weekday == 1).
  /// - Week 1 is the week that contains the year's first Thursday.
  /// - The Thursday of any given week determines its ISO year and week number.
  String _weekKey(DateTime date) {
    // Step 1: Find the Thursday of the current week.
    // Dart weekday: 1=Mon, 2=Tue, 3=Wed, 4=Thu, 5=Fri, 6=Sat, 7=Sun
    // Days to add to reach Thursday: Thu(4) - weekday.  Negative = go back.
    final daysToThursday =
        4 - date.weekday; // e.g. Mon → +3, Fri → -1, Sun → -3
    final thursday = DateTime(
      date.year,
      date.month,
      date.day,
    ).add(Duration(days: daysToThursday));

    // Step 2: Find Jan 4 of the Thursday's year (always in week 1 by ISO rule).
    final jan4 = DateTime(thursday.year, 1, 4);

    // Step 3: Find the Monday of the week containing Jan 4 (that is Mon of week 1).
    final week1Monday = jan4.subtract(Duration(days: jan4.weekday - 1));

    // Step 4: Week number = how many 7-day spans since week 1 Monday + 1.
    final weekNum = (thursday.difference(week1Monday).inDays ~/ 7) + 1;

    return '${thursday.year}-W${weekNum.toString().padLeft(2, '0')}';
  }
}

final firestoreLeaderboardServiceProvider =
    Provider<FirestoreLeaderboardService>((ref) {
      return FirestoreLeaderboardService();
    });

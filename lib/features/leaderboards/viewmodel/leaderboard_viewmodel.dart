import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/leaderboards/models/leaderboard_entry.dart';
import 'package:trip_pulse_ai/services/leaderboard/firestore_leaderboard_service.dart';
import 'package:trip_pulse_ai/services/leaderboard/score_submission_helper.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

// ─── State ────────────────────────────────────────────────

class LeaderboardState {
  final List<LeaderboardEntry> entries;
  final LeaderboardType boardType;
  final RankingCriteria criteria;
  final LeaderboardPeriod period;
  final int? currentUserRank;
  final bool isLoading;
  final String? errorMessage;

  const LeaderboardState({
    this.entries = const [],
    this.boardType = LeaderboardType.global,
    this.criteria = RankingCriteria.totalDistance,
    this.period = LeaderboardPeriod.allTime,
    this.currentUserRank,
    this.isLoading = false,
    this.errorMessage,
  });

  LeaderboardState copyWith({
    List<LeaderboardEntry>? entries,
    LeaderboardType? boardType,
    RankingCriteria? criteria,
    LeaderboardPeriod? period,
    int? currentUserRank,
    bool? isLoading,
    String? errorMessage,
  }) {
    return LeaderboardState(
      entries: entries ?? this.entries,
      boardType: boardType ?? this.boardType,
      criteria: criteria ?? this.criteria,
      period: period ?? this.period,
      currentUserRank: currentUserRank ?? this.currentUserRank,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

// ─── ViewModel ────────────────────────────────────────────

class LeaderboardViewModel extends StateNotifier<LeaderboardState> {
  final FirestoreLeaderboardService _leaderboardService;
  final UserProfileService _profileService;
  final Ref? _ref;

  LeaderboardViewModel(
    this._leaderboardService,
    this._profileService, [
    this._ref,
  ]) : super(const LeaderboardState()) {
    _init();
  }

  /// Submit first, then read — otherwise a slow submission can land after the
  /// fetch and the user sees their previous score until the next reload.
  Future<void> _init() async {
    final ref = _ref;
    if (ref != null) {
      try {
        await resubmitScoreToLeaderboard(ref);
      } catch (_) {
        // Submission is best-effort; still show the board.
      }
    }
    if (!mounted) return;
    await loadLeaderboard();
  }

  Future<void> loadLeaderboard() async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final location = await _profileService.getLocation();

      final rawEntries = await _leaderboardService.fetchEntries(
        type: state.boardType,
        criteria: state.criteria,
        period: state.period,
        userLocation: location,
      );

      var entries = rawEntries;
      var userRank = entries
          .where((e) => e.isCurrentUser)
          .map((e) => e.rank)
          .firstOrNull;

      // Keep a zero-activity user visible, but do not invent a competitive
      // rank for them. Their first qualifying drive will give them a rank.
      if (userRank == null) {
        final name = await _profileService.getDisplayName();
        final avatar = await _profileService.getAvatarId();
        final vehicle = await _profileService.getVehicle();
        final isPro = _ref?.read(premiumServiceProvider).isPremium ?? false;

        final provisionalEntry = LeaderboardEntry(
          userId: _leaderboardService.currentUserId ?? 'current_user',
          displayName: name.isNotEmpty ? name : 'You',
          driverScore: 0.0,
          rank: 0,
          totalTrips: 0,
          totalDistanceKm: 0.0,
          challengePoints: 0,
          grade: '—',
          avatarId: avatar ?? 'img1',
          city: location['city'],
          isCurrentUser: true,
          isPro: isPro,
          xp: 0,
          levelEmoji: '🔰',
          maxSpeedKmh: 0.0,
          vehicle: vehicle.fullName.isNotEmpty ? vehicle.fullName : 'Vehicle',
          vehicleEmoji: vehicle.emoji.isNotEmpty ? vehicle.emoji : '🏎️',
        );

        entries = List<LeaderboardEntry>.from(entries)..add(provisionalEntry);
        userRank = provisionalEntry.rank;
      }

      if (!mounted) return;
      state = state.copyWith(
        entries: entries,
        currentUserRank: userRank,
        isLoading: false,
      );
    } catch (e) {
      debugPrint('Leaderboard Error: \n\n$e\n\n');
      if (!mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Error: ${e.toString().split(']').last.trim()}',
      );
    }
  }

  void changeBoardType(LeaderboardType type) {
    state = state.copyWith(boardType: type);
    loadLeaderboard();
  }

  void changeCriteria(RankingCriteria criteria) {
    state = state.copyWith(criteria: criteria);
    loadLeaderboard();
  }

  void changePeriod(LeaderboardPeriod period) {
    state = state.copyWith(period: period);
    loadLeaderboard();
  }
}

// ─── Provider ─────────────────────────────────────────────

final leaderboardProvider =
    StateNotifierProvider<LeaderboardViewModel, LeaderboardState>((ref) {
      final leaderboardService = ref.watch(firestoreLeaderboardServiceProvider);
      final profileService = ref.watch(userProfileServiceProvider);
      return LeaderboardViewModel(leaderboardService, profileService, ref);
    });

import 'dart:math';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/challenges/models/challenge.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/core/gamification/gamification_engine.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:uuid/uuid.dart';

// ─── State ────────────────────────────────────────────────

class ChallengesState {
  final List<Challenge> activeChallenges;
  final List<Challenge> completedChallenges;
  final bool isLoading;
  final int totalXpFromChallenges;

  const ChallengesState({
    this.activeChallenges = const [],
    this.completedChallenges = const [],
    this.isLoading = true,
    this.totalXpFromChallenges = 0,
  });

  ChallengesState copyWith({
    List<Challenge>? activeChallenges,
    List<Challenge>? completedChallenges,
    bool? isLoading,
    int? totalXpFromChallenges,
  }) {
    return ChallengesState(
      activeChallenges: activeChallenges ?? this.activeChallenges,
      completedChallenges: completedChallenges ?? this.completedChallenges,
      isLoading: isLoading ?? this.isLoading,
      totalXpFromChallenges:
          totalXpFromChallenges ?? this.totalXpFromChallenges,
    );
  }
}

// ─── ViewModel ────────────────────────────────────────────

class ChallengesViewModel extends StateNotifier<ChallengesState> {
  static const _uuid = Uuid();
  final TripRepository _repo;
  final GamificationEngine _engine;

  ChallengesViewModel(this._repo)
    : _engine = const GamificationEngine(),
      super(const ChallengesState()) {
    _init();
  }

  Future<void> _init() async {
    await _generateWeeklyChallenges();
  }

  /// Generate a fresh set of weekly challenges (3 active at a time).
  Future<void> _generateWeeklyChallenges() async {
    if (state.activeChallenges.isNotEmpty) return;

    final templates = ChallengeDefinitions.all;
    final rng = Random();
    final selected = <ChallengeTemplate>[];

    // Pick 1 easy, 1 medium, 1 hard
    final easy = ChallengeDefinitions.byDifficulty(ChallengeDifficulty.easy);
    final medium = ChallengeDefinitions.byDifficulty(
      ChallengeDifficulty.medium,
    );
    final hard = ChallengeDefinitions.byDifficulty(ChallengeDifficulty.hard);

    if (easy.isNotEmpty) selected.add(easy[rng.nextInt(easy.length)]);
    if (medium.isNotEmpty) selected.add(medium[rng.nextInt(medium.length)]);
    if (hard.isNotEmpty) selected.add(hard[rng.nextInt(hard.length)]);

    // Fill remaining slots from all templates
    while (selected.length < 4 && templates.length > selected.length) {
      final candidate = templates[rng.nextInt(templates.length)];
      if (!selected.contains(candidate)) {
        selected.add(candidate);
      }
    }

    final challenges = selected.map((t) => t.toChallenge(_uuid.v4())).toList();

    state = state.copyWith(activeChallenges: challenges, isLoading: false);
  }

  /// Process a completed trip — update challenge progress.
  Future<int> processTripCompletion({required Trip trip}) async {
    final progressMap = _engine.evaluateChallengeProgress(trip: trip);
    int totalXpEarned = 0;

    final updated = state.activeChallenges.map((c) {
      double increment = 0;

      switch (c.type) {
        case ChallengeType.distanceGoal:
          increment = progressMap['distance'] ?? 0;
          break;
        case ChallengeType.noHarshBraking:
          increment = progressMap['no_harsh_braking'] ?? 0;
          break;
        case ChallengeType.smoothTrip:
          increment = progressMap['smooth_trip'] ?? 0;
          break;
        case ChallengeType.perfectScore:
          increment = progressMap['perfect_score'] ?? 0;
          break;
        case ChallengeType.safeDriving:
          increment = progressMap['safe_day'] ?? 0;
          break;
        case ChallengeType.ecoTrip:
          increment = progressMap['eco_trip'] ?? 0;
          break;
        case ChallengeType.streakDays:
          increment = progressMap['safe_day'] ?? 0;
          break;
        case ChallengeType.fuelSaver:
          increment = progressMap['eco_trip'] ?? 0;
          break;
        case ChallengeType.nightOwl:
          if (trip.startTime.hour >= 22 || trip.startTime.hour < 5) {
            increment = 1;
          }
          break;
        case ChallengeType.earlyBird:
          if (trip.startTime.hour >= 5 && trip.startTime.hour < 8) {
            increment = 1;
          }
          break;
      }

      if (increment > 0) {
        final newProgress = c.currentProgress + increment;
        final completed = newProgress >= c.targetValue;
        if (completed && !c.isCompleted) {
          totalXpEarned += c.xpReward;
        }
        return c.copyWith(
          currentProgress: newProgress,
          status: completed ? ChallengeStatus.completed : c.status,
        );
      }
      return c;
    }).toList();

    // Check for expired challenges
    final now = DateTime.now();
    final expired = updated
        .where(
          (c) => c.status == ChallengeStatus.active && now.isAfter(c.endDate),
        )
        .map((c) => c.copyWith(status: ChallengeStatus.expired))
        .toList();
    final stillActive = updated
        .where(
          (c) => c.status == ChallengeStatus.active && !now.isAfter(c.endDate),
        )
        .toList();
    final nowCompleted = updated
        .where((c) => c.status == ChallengeStatus.completed)
        .toList();

    // Award XP
    if (totalXpEarned > 0) {
      final stats = await _repo.getUserStats();
      final currentXp = (stats['xp'] as int?) ?? 0;
      await _repo.updateUserStats({'xp': currentXp + totalXpEarned});
    }

    state = state.copyWith(
      activeChallenges: stillActive,
      completedChallenges: [
        ...state.completedChallenges,
        ...nowCompleted,
        ...expired,
      ],
      totalXpFromChallenges: state.totalXpFromChallenges + totalXpEarned,
    );

    // Auto-generate new challenges if all are done
    if (stillActive.isEmpty) {
      state = state.copyWith(activeChallenges: []);
      await _generateWeeklyChallenges();
    }

    return totalXpEarned;
  }

  /// Force refresh challenges.
  void refreshChallenges() {
    state = state.copyWith(activeChallenges: [], isLoading: true);
    _generateWeeklyChallenges();
  }
}

// ─── Provider ─────────────────────────────────────────────

final challengesProvider =
    StateNotifierProvider<ChallengesViewModel, ChallengesState>((ref) {
      final repo = ref.watch(tripRepositoryProvider);
      return ChallengesViewModel(repo);
    });

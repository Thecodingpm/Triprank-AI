import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/achievements/models/achievement.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/core/gamification/gamification_engine.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

// ─── State ────────────────────────────────────────────────

class AchievementsState {
  final List<Achievement> achievements;
  final bool isLoading;
  final int totalXp;
  final GamificationLevel level;
  final LevelProgress? levelProgress;
  final List<String> recentUnlocks;

  const AchievementsState({
    this.achievements = const [],
    this.isLoading = true,
    this.totalXp = 0,
    this.level = GamificationLevel.rookie,
    this.levelProgress,
    this.recentUnlocks = const [],
  });

  int get unlockedCount => achievements.where((a) => a.isUnlocked).length;
  int get totalCount => achievements.length;
  double get unlockPercent => totalCount > 0 ? unlockedCount / totalCount : 0;

  int get totalXpFromAchievements => achievements
      .where((a) => a.isUnlocked)
      .fold(0, (sum, a) => sum + a.xpReward);

  List<Achievement> get unlocked =>
      achievements.where((a) => a.isUnlocked).toList();

  List<Achievement> get locked =>
      achievements.where((a) => !a.isUnlocked).toList();

  List<Achievement> byCategory(AchievementCategory cat) =>
      achievements.where((a) => a.category == cat).toList();

  AchievementsState copyWith({
    List<Achievement>? achievements,
    bool? isLoading,
    int? totalXp,
    GamificationLevel? level,
    LevelProgress? levelProgress,
    List<String>? recentUnlocks,
  }) {
    return AchievementsState(
      achievements: achievements ?? this.achievements,
      isLoading: isLoading ?? this.isLoading,
      totalXp: totalXp ?? this.totalXp,
      level: level ?? this.level,
      levelProgress: levelProgress ?? this.levelProgress,
      recentUnlocks: recentUnlocks ?? this.recentUnlocks,
    );
  }
}

// ─── ViewModel ────────────────────────────────────────────

class AchievementsViewModel extends StateNotifier<AchievementsState> {
  final TripRepository _repo;
  final GamificationEngine _engine;

  AchievementsViewModel(this._repo)
    : _engine = const GamificationEngine(),
      super(const AchievementsState()) {
    _init();
  }

  Future<void> _init() async {
    await _loadFromDb();
    await _syncLevelProgress();
  }

  /// Load achievements from SQLite, merging with definitions.
  Future<void> _loadFromDb() async {
    final dbRows = await _repo.getAchievements();
    if (!mounted) return;
    final dbMap = {for (final row in dbRows) row['id'] as String: row};

    final merged = AchievementDefinitions.all.map((def) {
      final saved = dbMap[def.id];
      if (saved != null) {
        return def.copyWith(
          isUnlocked: (saved['isUnlocked'] as int?) == 1,
          unlockedAt: saved['unlockedAt'] != null
              ? DateTime.tryParse(saved['unlockedAt'] as String)
              : null,
          progress: (saved['progress'] as num?)?.toDouble() ?? 0,
        );
      }
      return def;
    }).toList();

    state = state.copyWith(achievements: merged, isLoading: false);
  }

  Future<void> _syncLevelProgress() async {
    final stats = await _repo.getUserStats();
    if (!mounted) return;
    final xp = (stats['xp'] as int?) ?? 0;
    final progress = _engine.computeLevelProgress(xp);
    state = state.copyWith(
      totalXp: xp,
      level: progress.currentLevel,
      levelProgress: progress,
    );
  }

  /// Persist a single achievement to SQLite.
  Future<void> _persist(Achievement a) async {
    await _repo.upsertAchievement(a.toMap());
  }

  /// Evaluate achievements after a trip completes.
  Future<int> processTripCompletion({
    required Trip trip,
    required int totalTrips,
    required double totalDistanceKm,
    required int currentStreak,
  }) async {
    // Build current progress map from state
    final currentProgress = <String, double>{};
    for (final a in state.achievements) {
      currentProgress[a.id] = a.progress;
    }

    // Get updated progress values
    final updatedProgress = _engine.computeProgressUpdates(
      trip: trip,
      totalTrips: totalTrips,
      totalDistanceKm: totalDistanceKm,
      currentStreak: currentStreak,
      currentProgress: currentProgress,
    );

    // Evaluate which are newly unlocked
    final newlyUnlocked = _engine.evaluateAchievements(
      trip: trip,
      totalTrips: totalTrips,
      totalDistanceKm: totalDistanceKm,
      currentStreak: currentStreak,
      currentProgress: currentProgress,
    );

    // Apply updates
    int xpEarned = 0;
    final updated = state.achievements.map((a) {
      final newProgress = updatedProgress[a.id] ?? a.progress;
      final justUnlocked = newlyUnlocked.contains(a.id);

      if (justUnlocked) {
        xpEarned += a.xpReward;
      }

      final result = a.copyWith(
        progress: newProgress.clamp(0, a.targetValue),
        isUnlocked: a.isUnlocked || justUnlocked,
        unlockedAt: justUnlocked ? DateTime.now() : a.unlockedAt,
      );

      // Persist changed achievements
      if (newProgress != a.progress || justUnlocked) {
        _persist(result);
      }

      return result;
    }).toList();

    // Update XP in user stats
    if (xpEarned > 0) {
      final stats = await _repo.getUserStats();
      final currentXp = (stats['xp'] as int?) ?? 0;
      final newXp = currentXp + xpEarned;
      await _repo.updateUserStats({'xp': newXp});
    }

    if (!mounted) return xpEarned;
    state = state.copyWith(achievements: updated, recentUnlocks: newlyUnlocked);

    await _syncLevelProgress();
    return xpEarned;
  }

  /// Manually refresh from DB.
  Future<void> refresh() async {
    state = state.copyWith(isLoading: true);
    await _loadFromDb();
    await _syncLevelProgress();
  }

  void clearRecentUnlocks() {
    state = state.copyWith(recentUnlocks: []);
  }
}

// ─── Provider ─────────────────────────────────────────────

final achievementsProvider =
    StateNotifierProvider<AchievementsViewModel, AchievementsState>((ref) {
      final repo = ref.watch(tripRepositoryProvider);
      return AchievementsViewModel(repo);
    });

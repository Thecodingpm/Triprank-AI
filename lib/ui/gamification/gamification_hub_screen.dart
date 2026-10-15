import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/gamification/gamification_engine.dart';
import 'package:trip_pulse_ai/features/achievements/models/achievement.dart';
import 'package:trip_pulse_ai/features/achievements/viewmodel/achievements_viewmodel.dart';
import 'package:trip_pulse_ai/features/challenges/viewmodel/challenges_viewmodel.dart';
import 'package:trip_pulse_ai/ui/gamification/widgets/xp_level_header.dart';
import 'package:trip_pulse_ai/ui/gamification/widgets/achievements_grid.dart';
import 'package:trip_pulse_ai/ui/gamification/widgets/challenges_list.dart';
import 'package:trip_pulse_ai/ui/widgets/neon_glass_card.dart';

class GamificationHubScreen extends ConsumerStatefulWidget {
  const GamificationHubScreen({super.key});

  @override
  ConsumerState<GamificationHubScreen> createState() =>
      _GamificationHubScreenState();
}

class _GamificationHubScreenState extends ConsumerState<GamificationHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  AchievementCategory? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final achievements = ref.watch(achievementsProvider);
    final challenges = ref.watch(challengesProvider);

    final levelProgress =
        achievements.levelProgress ??
        const LevelProgress(
          currentLevel: GamificationLevel.rookie,
          nextLevel: GamificationLevel.starter,
          currentXp: 0,
          xpForCurrentLevel: 0,
          xpForNextLevel: 500,
          progressToNext: 0,
        );

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D19),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            expandedHeight: 60,
            floating: true,
            pinned: true,
            backgroundColor: const Color(0xFF0D0D19),
            title: const Text(
              'Gamification',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            centerTitle: true,
          ),
        ],
        body: Column(
          children: [
            // XP/Level header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: XpLevelHeader(
                levelProgress: levelProgress,
                totalXp: achievements.totalXp,
              ),
            ),
            const SizedBox(height: 12),

            // Stats row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _StatBadge(
                    emoji: '🏆',
                    value:
                        '${achievements.unlockedCount}/${achievements.totalCount}',
                    label: 'Achievements',
                  ),
                  const SizedBox(width: 10),
                  _StatBadge(
                    emoji: '🎯',
                    value: '${challenges.completedChallenges.length}',
                    label: 'Challenges Done',
                  ),
                  const SizedBox(width: 10),
                  _StatBadge(
                    emoji: '⚡',
                    value:
                        '${achievements.totalXpFromAchievements + challenges.totalXpFromChallenges}',
                    label: 'Bonus XP',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Tab bar
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                indicator: BoxDecoration(
                  color: const Color(0xFF7C6FF7).withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(10),
                ),
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white54,
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                tabs: const [
                  Tab(text: 'Achievements'),
                  Tab(text: 'Challenges'),
                  Tab(text: 'Levels'),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Tab content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // ── Achievements Tab ──
                  _buildAchievementsTab(achievements),

                  // ── Challenges Tab ──
                  SingleChildScrollView(
                    child: ChallengesList(
                      activeChallenges: challenges.activeChallenges,
                      completedChallenges: challenges.completedChallenges,
                    ),
                  ),

                  // ── Levels Tab ──
                  _buildLevelsTab(levelProgress),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAchievementsTab(AchievementsState state) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Category filter chips
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _FilterChip(
                  label: 'All',
                  isSelected: _selectedCategory == null,
                  onTap: () => setState(() => _selectedCategory = null),
                ),
                ...AchievementCategory.values.map(
                  (cat) => Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _FilterChip(
                      label: '${cat.emoji} ${cat.label}',
                      isSelected: _selectedCategory == cat,
                      onTap: () => setState(() => _selectedCategory = cat),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Grid
          AchievementsGrid(
            achievements: state.achievements,
            filterCategory: _selectedCategory,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildLevelsTab(LevelProgress current) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: GamificationLevel.values.map((level) {
          final isCurrent = level == current.currentLevel;
          final isReached = current.currentXp >= level.xpRequired;
          final idx = GamificationLevel.values.indexOf(level);

          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NeonGlassCard(
              glowColor: isCurrent
                  ? const Color(0xFF7C6FF7).withValues(alpha: 0.12)
                  : null,
              child: Row(
                children: [
                  // Level number
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isCurrent
                          ? const Color(0xFF7C6FF7)
                          : isReached
                          ? const Color(0xFF2ED8A3).withValues(alpha: 0.2)
                          : Colors.white.withValues(alpha: 0.05),
                      border: isCurrent
                          ? Border.all(
                              color: const Color(
                                0xFF7C6FF7,
                              ).withValues(alpha: 0.5),
                              width: 2,
                            )
                          : null,
                    ),
                    child: Center(
                      child: Text(
                        '${idx + 1}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isCurrent || isReached
                              ? Colors.white
                              : Colors.white38,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Emoji + name
                  Text(
                    level.emoji,
                    style: TextStyle(
                      fontSize: 24,
                      color: isReached ? null : Colors.white24,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          level.label,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isReached ? Colors.white : Colors.white38,
                          ),
                        ),
                        Text(
                          '${level.xpRequired} XP required',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Status
                  if (isCurrent)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C6FF7).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'CURRENT',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF7C6FF7),
                        ),
                      ),
                    )
                  else if (isReached)
                    const Icon(
                      Icons.check_circle,
                      color: Color(0xFF2ED8A3),
                      size: 20,
                    )
                  else
                    Icon(
                      Icons.lock_outline,
                      color: Colors.white.withValues(alpha: 0.2),
                      size: 18,
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─── Helper Widgets ───────────────────────────────────────

class _StatBadge extends StatelessWidget {
  final String emoji;
  final String value;
  final String label;

  const _StatBadge({
    required this.emoji,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: NeonGlassCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF7C6FF7).withValues(alpha: 0.1),
              ),
              child: Center(
                child: Text(emoji, style: const TextStyle(fontSize: 18)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF7C6FF7).withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF7C6FF7).withValues(alpha: 0.4)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : Colors.white60,
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/challenges/viewmodel/challenges_viewmodel.dart';
import 'package:trip_pulse_ai/features/achievements/viewmodel/achievements_viewmodel.dart';
import 'package:trip_pulse_ai/features/challenges/models/challenge.dart';
import 'package:trip_pulse_ai/ui/widgets/glass_card.dart';

class ChallengeScreen extends ConsumerWidget {
  const ChallengeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final challenges = ref.watch(challengesProvider);
    final achievements = ref.watch(achievementsProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Challenges'),
          bottom: TabBar(
            indicatorColor: Theme.of(context).colorScheme.primary,
            tabs: const [
              Tab(text: 'Challenges'),
              Tab(text: 'Achievements'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Challenges Tab
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (challenges.activeChallenges.isNotEmpty) ...[
                  Text(
                    'Active',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...challenges.activeChallenges.map(
                    (c) => _ChallengeCard(challenge: c),
                  ),
                ],
                if (challenges.completedChallenges.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    'Completed',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...challenges.completedChallenges.map(
                    (c) => _ChallengeCard(challenge: c),
                  ),
                ],
                if (challenges.activeChallenges.isEmpty &&
                    challenges.completedChallenges.isEmpty)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(48),
                      child: Text('No challenges yet. Start driving!'),
                    ),
                  ),
              ],
            ),

            // Achievements Tab
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Progress header
                GlassCard(
                  child: Row(
                    children: [
                      const Text('🏆', style: TextStyle(fontSize: 32)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${achievements.unlockedCount}/${achievements.totalCount} Unlocked',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: achievements.totalCount > 0
                                    ? achievements.unlockedCount /
                                          achievements.totalCount
                                    : 0,
                                backgroundColor: Colors.white12,
                                valueColor: const AlwaysStoppedAnimation(
                                  Color(0xFFFFD166),
                                ),
                                minHeight: 6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                ...achievements.achievements.map(
                  (a) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: GlassCard(
                      child: Row(
                        children: [
                          Text(
                            a.iconName,
                            style: TextStyle(
                              fontSize: 28,
                              color: a.isUnlocked
                                  ? null
                                  : Colors.white.withValues(alpha: 0.3),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: a.isUnlocked
                                        ? Colors.white
                                        : Colors.white54,
                                  ),
                                ),
                                Text(
                                  a.description,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.5),
                                  ),
                                ),
                                if (!a.isUnlocked) ...[
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: LinearProgressIndicator(
                                      value: a.targetValue > 0
                                          ? a.progress / a.targetValue
                                          : 0,
                                      backgroundColor: Colors.white10,
                                      valueColor: const AlwaysStoppedAnimation(
                                        Color(0xFF7C6FF7),
                                      ),
                                      minHeight: 3,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (a.isUnlocked)
                            const Icon(
                              Icons.check_circle,
                              color: Color(0xFF2ED8A3),
                              size: 20,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  final Challenge challenge;

  const _ChallengeCard({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final isCompleted = challenge.status == ChallengeStatus.completed;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(challenge.iconEmoji, style: const TextStyle(fontSize: 28)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        challenge.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        challenge.description,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? const Color(0xFF2ED8A3).withValues(alpha: 0.2)
                        : const Color(0xFF7C6FF7).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    isCompleted ? 'Done!' : '+${challenge.xpReward} XP',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isCompleted
                          ? const Color(0xFF2ED8A3)
                          : const Color(0xFF7C6FF7),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: challenge.progressPercent,
                backgroundColor: Colors.white12,
                valueColor: AlwaysStoppedAnimation(
                  isCompleted
                      ? const Color(0xFF2ED8A3)
                      : const Color(0xFF26D9D1),
                ),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${challenge.currentProgress.toStringAsFixed(0)} / ${challenge.targetValue.toStringAsFixed(0)}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

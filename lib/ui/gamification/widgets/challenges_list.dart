import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/challenges/models/challenge.dart';
import 'package:trip_pulse_ai/ui/widgets/neon_glass_card.dart';

class ChallengesList extends StatelessWidget {
  final List<Challenge> activeChallenges;
  final List<Challenge> completedChallenges;

  const ChallengesList({
    super.key,
    required this.activeChallenges,
    required this.completedChallenges,
  });

  @override
  Widget build(BuildContext context) {
    final hasActive = activeChallenges.isNotEmpty;
    final hasCompleted = completedChallenges.isNotEmpty;

    if (!hasActive && !hasCompleted) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF7C6FF7).withValues(alpha: 0.1),
                ),
                child: const Center(
                  child: Text('🎯', style: TextStyle(fontSize: 36)),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'No challenges yet',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Start driving to unlock challenges!',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        if (hasActive) ...[
          _SectionHeader(
            title: 'Active Challenges',
            count: activeChallenges.length,
          ),
          const SizedBox(height: 10),
          ...activeChallenges.indexed.map(
            (entry) => TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 400 + entry.$1 * 80),
              curve: Curves.easeOutCubic,
              builder: (context, val, child) => Opacity(
                opacity: val,
                child: Transform.translate(
                  offset: Offset(0, 20 * (1 - val)),
                  child: child,
                ),
              ),
              child: _ChallengeCard(challenge: entry.$2),
            ),
          ),
        ],
        if (hasCompleted) ...[
          const SizedBox(height: 20),
          _SectionHeader(title: 'Completed', count: completedChallenges.length),
          const SizedBox(height: 10),
          ...completedChallenges
              .take(5)
              .map((c) => _ChallengeCard(challenge: c)),
        ],
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;

  const _SectionHeader({required this.title, required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
        ),
      ],
    );
  }
}

class _ChallengeCard extends StatelessWidget {
  final Challenge challenge;

  const _ChallengeCard({required this.challenge});

  @override
  Widget build(BuildContext context) {
    final isCompleted = challenge.status == ChallengeStatus.completed;
    final isExpired = challenge.status == ChallengeStatus.expired;
    final diffColor = Color(challenge.difficulty.colorValue);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: NeonGlassCard(
        glowColor: isCompleted
            ? const Color(0xFF2ED8A3).withValues(alpha: 0.06)
            : diffColor.withValues(alpha: 0.06),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // Icon
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? const Color(0xFF2ED8A3).withValues(alpha: 0.15)
                        : diffColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(
                      challenge.iconEmoji,
                      style: const TextStyle(fontSize: 22),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Title + description
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              challenge.title,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                color: isExpired
                                    ? Colors.white38
                                    : Colors.white,
                              ),
                            ),
                          ),
                          // Difficulty badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: diffColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              challenge.difficulty.label,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: diffColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        challenge.description,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Neon progress bar
            TweenAnimationBuilder<double>(
              tween: Tween(
                begin: 0,
                end: challenge.progressPercent.clamp(0, 1),
              ),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (context, val, _) {
                final barColor = isCompleted
                    ? const Color(0xFF2ED8A3)
                    : isExpired
                    ? Colors.white24
                    : const Color(0xFF26D9D1);
                return Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: val,
                      child: Container(
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: BorderRadius.circular(3),
                          boxShadow: isExpired
                              ? null
                              : [
                                  BoxShadow(
                                    color: barColor.withValues(alpha: 0.5),
                                    blurRadius: 8,
                                  ),
                                ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),

            // Bottom row: progress text + XP + time
            Row(
              children: [
                Text(
                  '${challenge.currentProgress.toStringAsFixed(0)} / ${challenge.targetValue.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                const Spacer(),
                // Time remaining
                if (!isCompleted && !isExpired)
                  Row(
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 13,
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        challenge.timeRemainingLabel,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                  ),
                // XP badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? const Color(0xFF2ED8A3).withValues(alpha: 0.2)
                        : const Color(0xFF7C6FF7).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isCompleted
                        ? '✓ ${challenge.xpReward} XP'
                        : '+${challenge.xpReward} XP',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isCompleted
                          ? const Color(0xFF2ED8A3)
                          : const Color(0xFF7C6FF7),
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

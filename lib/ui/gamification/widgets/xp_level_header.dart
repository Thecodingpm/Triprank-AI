import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/gamification/gamification_engine.dart';
import 'package:trip_pulse_ai/ui/widgets/neon_glass_card.dart';
import 'package:trip_pulse_ai/ui/widgets/neon_progress_ring.dart';
import 'package:trip_pulse_ai/ui/widgets/animated_counter.dart';

class XpLevelHeader extends StatelessWidget {
  final LevelProgress levelProgress;
  final int totalXp;

  const XpLevelHeader({
    super.key,
    required this.levelProgress,
    required this.totalXp,
  });

  @override
  Widget build(BuildContext context) {
    final level = levelProgress.currentLevel;

    return NeonGlassCard(
      glowColor: const Color(0xFF7C6FF7).withValues(alpha: 0.15),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              // Neon ring with level emoji
              NeonProgressRing(
                progress: levelProgress.progressToNext,
                size: 72,
                strokeWidth: 5,
                color: const Color(0xFF7C6FF7),
                child: Text(level.emoji, style: const TextStyle(fontSize: 28)),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      level.label,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        AnimatedCounter(
                          value: totalXp.toDouble(),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF7C6FF7),
                          ),
                        ),
                        Text(
                          ' XP total',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!levelProgress.isMaxLevel)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        levelProgress.nextLevel.emoji,
                        style: const TextStyle(fontSize: 18),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${levelProgress.xpNeeded} XP',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),

          // Neon progress bar
          Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Level ${GamificationLevel.values.indexOf(level) + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                  Text(
                    levelProgress.isMaxLevel
                        ? 'MAX LEVEL'
                        : '${(levelProgress.progressToNext * 100).toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: levelProgress.isMaxLevel
                          ? const Color(0xFFFFD166)
                          : const Color(0xFF7C6FF7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: levelProgress.progressToNext),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (context, val, _) {
                  return Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: val.clamp(0, 1),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF7C6FF7), Color(0xFF26D9D1)],
                            ),
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF7C6FF7,
                                ).withValues(alpha: 0.5),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${levelProgress.xpForCurrentLevel} XP',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                  Text(
                    '${levelProgress.xpForNextLevel} XP',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

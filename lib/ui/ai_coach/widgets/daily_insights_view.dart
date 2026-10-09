import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/core/ai/models/coach_report.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/ui/widgets/glass_card.dart';

class DailyInsightsView extends StatelessWidget {
  final DailyInsightReport report;

  const DailyInsightsView({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    if (report.tripCount == 0) {
      return _EmptyState();
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Daily Summary Header ──
          _DailySummaryHeader(report: report),
          const SizedBox(height: 16),

          // ── Comparison Card ──
          if (report.comparison != null) ...[
            _ComparisonCard(comparison: report.comparison!),
            const SizedBox(height: 16),
          ],

          // ── Score Range ──
          _ScoreRangeCard(
            best: report.bestTripScore,
            worst: report.worstTripScore,
            average: report.averageScore,
          ),
          const SizedBox(height: 16),

          // ── Highlights ──
          if (report.highlights.isNotEmpty) ...[
            _SectionLabel('TODAY\'S HIGHLIGHTS'),
            const SizedBox(height: 8),
            ...report.highlights.map(
              (h) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _HighlightCard(insight: h),
              ),
            ),
            const SizedBox(height: 8),
          ],

          // ── Daily Tips ──
          if (report.dailyTips.isNotEmpty) ...[
            _SectionLabel('DAILY TIPS'),
            const SizedBox(height: 8),
            ...report.dailyTips.map(
              (tip) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _DailyTipCard(tip: tip),
              ),
            ),
          ],

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ─── Empty State ──────────────────────────────────────────
class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.directions_car_outlined,
            size: 64,
            color: Colors.white.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 16),
          Text(
            'No trips today yet',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Start a trip to get your daily driving insights',
            style: TextStyle(
              fontSize: 14,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Daily Summary Header ────────────────────────────────
class _DailySummaryHeader extends ConsumerWidget {
  final DailyInsightReport report;
  const _DailySummaryHeader({required this.report});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final color = _scoreColor(report.averageScore);
    return GlassCard(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.15),
                  border: Border.all(
                    color: color.withValues(alpha: 0.4),
                    width: 2,
                  ),
                ),
                child: Center(
                  child: Text(
                    report.averageGrade,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Today\'s Average',
                      style: TextStyle(fontSize: 12, color: Color(0x66FFFFFF)),
                    ),
                    Text(
                      '${report.averageScore.toStringAsFixed(0)}/100',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _StatPill(
                icon: Icons.route,
                value: unit.formatDistance(report.totalDistanceKm),
              ),
              _StatPill(
                icon: Icons.timer_outlined,
                value: _formatDuration(report.totalDuration),
              ),
              _StatPill(
                icon: Icons.repeat,
                value:
                    '${report.tripCount} trip${report.tripCount > 1 ? 's' : ''}',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final IconData icon;
  final String value;
  const _StatPill({required this.icon, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: Colors.white.withValues(alpha: 0.4)),
        const SizedBox(width: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.5),
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// ─── Comparison Card ──────────────────────────────────────
class _ComparisonCard extends StatelessWidget {
  final DailyComparison comparison;
  const _ComparisonCard({required this.comparison});

  @override
  Widget build(BuildContext context) {
    final isUp = comparison.isImproved;
    final color = isUp ? const Color(0xFF00F5D4) : const Color(0xFFFF4757);
    final icon = isUp ? Icons.trending_up : Icons.trending_down;
    final sign = isUp ? '+' : '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isUp ? 'Better than Yesterday' : 'Below Yesterday',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                Text(
                  '$sign${comparison.delta.toStringAsFixed(1)} points vs yesterday '
                  '(${comparison.previousDayAvg.toStringAsFixed(0)} → ${comparison.todayAvg.toStringAsFixed(0)})',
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
    );
  }
}

// ─── Score Range Card ─────────────────────────────────────
class _ScoreRangeCard extends StatelessWidget {
  final double best;
  final double worst;
  final double average;
  const _ScoreRangeCard({
    required this.best,
    required this.worst,
    required this.average,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _RangeStat(
            label: 'Best',
            value: best.toStringAsFixed(0),
            color: const Color(0xFF00F5D4),
            icon: Icons.arrow_upward,
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          _RangeStat(
            label: 'Average',
            value: average.toStringAsFixed(0),
            color: const Color(0xFF26D9D1),
            icon: Icons.horizontal_rule,
          ),
          Container(
            width: 1,
            height: 40,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          _RangeStat(
            label: 'Worst',
            value: worst.toStringAsFixed(0),
            color: const Color(0xFFFF9F43),
            icon: Icons.arrow_downward,
          ),
        ],
      ),
    );
  }
}

class _RangeStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;
  const _RangeStat({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }
}

// ─── Highlight Card ───────────────────────────────────────
class _HighlightCard extends StatelessWidget {
  final CoachInsight insight;
  const _HighlightCard({required this.insight});

  @override
  Widget build(BuildContext context) {
    final color = _priorityColor(insight.priority);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.12)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(insight.emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  insight.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            insight.message,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.65),
              height: 1.4,
            ),
          ),
          if (insight.actionableAdvice != null) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  size: 14,
                  color: color.withValues(alpha: 0.7),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    insight.actionableAdvice!,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Daily Tip Card ───────────────────────────────────────
class _DailyTipCard extends StatelessWidget {
  final String tip;
  const _DailyTipCard({required this.tip});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF26D9D1).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF26D9D1).withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('💡', style: TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tip,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.7),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section Label ────────────────────────────────────────
class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: Colors.white.withValues(alpha: 0.3),
        letterSpacing: 1.2,
      ),
    );
  }
}

// ─── Helpers ──────────────────────────────────────────────
Color _scoreColor(double score) {
  if (score >= 85) return const Color(0xFF00F5D4);
  if (score >= 70) return const Color(0xFF26D9D1);
  if (score >= 50) return const Color(0xFFFFD166);
  return const Color(0xFFFF4757);
}

Color _priorityColor(InsightPriority priority) {
  switch (priority) {
    case InsightPriority.critical:
      return const Color(0xFFFF4757);
    case InsightPriority.important:
      return const Color(0xFFFF9F43);
    case InsightPriority.moderate:
      return const Color(0xFFFFD166);
    case InsightPriority.positive:
      return const Color(0xFF00F5D4);
  }
}

String _formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  if (h > 0) return '${h}h ${m}m';
  if (m > 0) return '${m}m ${s}s';
  return '${s}s';
}

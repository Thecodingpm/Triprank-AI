import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/core/ai/models/coach_report.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/ui/widgets/glass_card.dart';

class WeeklyReportView extends StatelessWidget {
  final WeeklyDrivingReport report;

  const WeeklyReportView({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    if (report.tripCount == 0) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.calendar_today,
              size: 64,
              color: Colors.white.withValues(alpha: 0.15),
            ),
            const SizedBox(height: 16),
            Text(
              'No trips this week',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Drive more to see your weekly report',
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: 0.3),
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Weekly Summary Header ──
          _WeeklySummaryHeader(report: report),
          const SizedBox(height: 16),

          // ── Week-over-Week Comparison ──
          if (report.comparison != null) ...[
            _WeekComparisonCard(comparison: report.comparison!),
            const SizedBox(height: 16),
          ],

          // ── Daily Score Chart ──
          _SectionLabel('DAILY SCORES'),
          const SizedBox(height: 8),
          _DailyScoreChart(dailyScores: report.dailyScores),
          const SizedBox(height: 16),

          // ── Event Summary ──
          _SectionLabel('EVENT BREAKDOWN'),
          const SizedBox(height: 8),
          _EventSummaryCard(summary: report.eventSummary),
          const SizedBox(height: 16),

          // ── Focus Areas ──
          if (report.eventSummary.worstCategory != '-' ||
              report.eventSummary.bestCategory != '-') ...[
            _SectionLabel('FOCUS AREAS'),
            const SizedBox(height: 8),
            _FocusAreasCard(summary: report.eventSummary),
            const SizedBox(height: 16),
          ],

          // ── Key Insights ──
          if (report.keyInsights.isNotEmpty) ...[
            _SectionLabel('WEEKLY INSIGHTS'),
            const SizedBox(height: 8),
            ...report.keyInsights.map(
              (insight) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _WeeklyInsightCard(insight: insight),
              ),
            ),
            const SizedBox(height: 8),
          ],

          // ── Weekly Tips ──
          if (report.weeklyTips.isNotEmpty) ...[
            _SectionLabel('IMPROVEMENT PLAN'),
            const SizedBox(height: 8),
            ...report.weeklyTips.asMap().entries.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _NumberedTipCard(index: e.key + 1, tip: e.value),
              ),
            ),
          ],

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ─── Weekly Summary Header ────────────────────────────────
class _WeeklySummaryHeader extends ConsumerWidget {
  final WeeklyDrivingReport report;
  const _WeeklySummaryHeader({required this.report});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final color = _scoreColor(report.averageScore);
    final trendIcon = report.trend > 1
        ? Icons.trending_up
        : report.trend < -1
        ? Icons.trending_down
        : Icons.trending_flat;
    final trendColor = report.trend > 1
        ? const Color(0xFF00F5D4)
        : report.trend < -1
        ? const Color(0xFFFF4757)
        : Colors.white.withValues(alpha: 0.4);

    return GlassCard(
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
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
                    Row(
                      children: [
                        const Text(
                          'Weekly Average',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0x66FFFFFF),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(trendIcon, size: 16, color: trendColor),
                      ],
                    ),
                    Text(
                      '${report.averageScore.toStringAsFixed(0)}/100',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${report.currentLevel.emoji} ${report.currentLevel.label}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: color.withValues(alpha: 0.8),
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
                Icons.repeat,
                '${report.tripCount} trip${report.tripCount > 1 ? 's' : ''}',
              ),
              _StatPill(
                Icons.route,
                unit.formatDistance(report.totalDistanceKm),
              ),
              _StatPill(
                Icons.timer_outlined,
                _formatDuration(report.totalDuration),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _StatPill(
                Icons.arrow_upward,
                'Best: ${report.bestTripScore.toStringAsFixed(0)}',
              ),
              _StatPill(
                Icons.arrow_downward,
                'Worst: ${report.worstTripScore.toStringAsFixed(0)}',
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
  const _StatPill(this.icon, this.value);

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

// ─── Week Comparison Card ────────────────────────────────
class _WeekComparisonCard extends StatelessWidget {
  final WeeklyComparison comparison;
  const _WeekComparisonCard({required this.comparison});

  @override
  Widget build(BuildContext context) {
    final isUp = comparison.isImproved;
    final color = isUp ? const Color(0xFF00F5D4) : const Color(0xFFFF4757);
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
          Icon(
            isUp ? Icons.trending_up : Icons.trending_down,
            color: color,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isUp ? 'Improved vs Last Week' : 'Below Last Week',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
                Text(
                  '$sign${comparison.delta.toStringAsFixed(1)} points '
                  '(${comparison.previousWeekAvg.toStringAsFixed(0)} → ${comparison.thisWeekAvg.toStringAsFixed(0)}) '
                  '• ${comparison.previousWeekTrips}→${comparison.thisWeekTrips} trips',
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

// ─── Daily Score Chart ────────────────────────────────────
class _DailyScoreChart extends StatelessWidget {
  final List<DayScoreSummary> dailyScores;
  const _DailyScoreChart({required this.dailyScores});

  @override
  Widget build(BuildContext context) {
    final maxScore = dailyScores
        .map((d) => d.averageScore)
        .fold(0.0, (a, b) => a > b ? a : b);
    final chartMax = max(maxScore, 100.0);

    return GlassCard(
      child: SizedBox(
        height: 140,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: dailyScores.map((day) {
            final hasData = day.tripCount > 0;
            final barHeight = hasData ? (day.averageScore / chartMax * 100) : 4;
            final color = hasData
                ? _scoreColor(day.averageScore)
                : Colors.white.withValues(alpha: 0.1);
            final dayName = _shortDayName(day.date.weekday);

            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (hasData)
                      Text(
                        day.averageScore.toStringAsFixed(0),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: color,
                        ),
                      ),
                    const SizedBox(height: 4),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      height: barHeight.toDouble(),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: hasData
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.3),
                                  blurRadius: 6,
                                ),
                              ]
                            : null,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      dayName,
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.white.withValues(alpha: 0.4),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (hasData)
                      Text(
                        '${day.tripCount}',
                        style: TextStyle(
                          fontSize: 9,
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  String _shortDayName(int weekday) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[weekday - 1];
  }
}

// ─── Event Summary Card ──────────────────────────────────
class _EventSummaryCard extends StatelessWidget {
  final WeeklyEventSummary summary;
  const _EventSummaryCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total Negative Events',
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
              Text(
                '${summary.totalNegativeEvents}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFFF4757),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _EventRow('🛑', 'Harsh Braking', summary.totalHarshBraking),
          _EventRow(
            '🏎️',
            'Harsh Acceleration',
            summary.totalHarshAcceleration,
          ),
          _EventRow('🔄', 'Sharp Turns', summary.totalSharpTurns),
          _EventRow('🚨', 'Sudden Stops', summary.totalSuddenStops),
          _EventRow('⚡', 'Speeding', summary.totalSpeedingEvents),
          _EventRow('📵', 'Phone Usage', summary.totalPhoneUsage),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  final String emoji;
  final String label;
  final int count;
  const _EventRow(this.emoji, this.label, this.count);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: count > 0
                  ? const Color(0xFFFF4757).withValues(alpha: 0.12)
                  : const Color(0xFF00F5D4).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: count > 0
                    ? const Color(0xFFFF4757)
                    : const Color(0xFF00F5D4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Focus Areas Card ────────────────────────────────────
class _FocusAreasCard extends StatelessWidget {
  final WeeklyEventSummary summary;
  const _FocusAreasCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Row(
        children: [
          if (summary.worstCategory != '-')
            Expanded(
              child: _FocusItem(
                label: 'Needs Work',
                category: summary.worstCategory,
                color: const Color(0xFFFF9F43),
                icon: Icons.warning_amber_rounded,
              ),
            ),
          if (summary.worstCategory != '-' && summary.bestCategory != '-')
            Container(
              width: 1,
              height: 50,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: Colors.white.withValues(alpha: 0.08),
            ),
          if (summary.bestCategory != '-')
            Expanded(
              child: _FocusItem(
                label: 'Strength',
                category: summary.bestCategory,
                color: const Color(0xFF00F5D4),
                icon: Icons.check_circle_outline,
              ),
            ),
        ],
      ),
    );
  }
}

class _FocusItem extends StatelessWidget {
  final String label;
  final String category;
  final Color color;
  final IconData icon;
  const _FocusItem({
    required this.label,
    required this.category,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
        Text(
          category,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ─── Weekly Insight Card ─────────────────────────────────
class _WeeklyInsightCard extends StatelessWidget {
  final CoachInsight insight;
  const _WeeklyInsightCard({required this.insight});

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

// ─── Numbered Tip Card ───────────────────────────────────
class _NumberedTipCard extends StatelessWidget {
  final int index;
  final String tip;
  const _NumberedTipCard({required this.index, required this.tip});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF7C6FF7).withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF7C6FF7).withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF7C6FF7).withValues(alpha: 0.2),
            ),
            child: Center(
              child: Text(
                '$index',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF7C6FF7),
                ),
              ),
            ),
          ),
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

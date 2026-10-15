import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/core/ai/models/coach_report.dart';
import 'package:trip_pulse_ai/ui/widgets/glass_card.dart';

class TripFeedbackView extends StatelessWidget {
  final TripFeedbackReport report;

  const TripFeedbackView({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Grade Header ──
          _GradeHeader(report: report),
          const SizedBox(height: 16),

          // ── Score Breakdown ──
          _SectionLabel('SCORE BREAKDOWN'),
          const SizedBox(height: 8),
          _ScoreBreakdownCard(breakdown: report.breakdown),
          const SizedBox(height: 16),

          // ── Smooth Driving Stat ──
          _SmoothDrivingStat(percent: report.breakdown.smoothDrivingPercent),
          const SizedBox(height: 16),

          // ── Insights ──
          _SectionLabel('COACH INSIGHTS'),
          const SizedBox(height: 8),
          ...report.insights.map(
            (insight) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _InsightCard(insight: insight),
            ),
          ),

          // ── Improvement Tips ──
          if (report.improvementTips.isNotEmpty) ...[
            const SizedBox(height: 8),
            _SectionLabel('IMPROVEMENT TIPS'),
            const SizedBox(height: 8),
            ...report.improvementTips.map(
              (tip) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _TipCard(tip: tip),
              ),
            ),
          ],

          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ─── Grade Header ─────────────────────────────────────────
class _GradeHeader extends StatelessWidget {
  final TripFeedbackReport report;
  const _GradeHeader({required this.report});

  @override
  Widget build(BuildContext context) {
    final color = _gradeColor(report.grade);
    return GlassCard(
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: 0.15),
              border: Border.all(color: color.withValues(alpha: 0.4), width: 2),
            ),
            child: Center(
              child: Text(
                report.grade,
                style: TextStyle(
                  fontSize: 24,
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
                Text(
                  'Trip Score: ${report.overallScore.toStringAsFixed(0)}/100',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${report.level.emoji} ${report.level.label}',
                  style: TextStyle(
                    fontSize: 14,
                    color: color.withValues(alpha: 0.8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${report.distanceKm.toStringAsFixed(1)} km  •  ${_formatDuration(report.duration)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: 0.4),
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

// ─── Score Breakdown Card ─────────────────────────────────
class _ScoreBreakdownCard extends StatelessWidget {
  final TripScoreBreakdown breakdown;
  const _ScoreBreakdownCard({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        children: [
          _ScoreBar(
            label: 'Smooth Driving',
            value: breakdown.smoothDriving,
            weight: '40%',
            color: const Color(0xFF00F5D4),
          ),
          const SizedBox(height: 12),
          _ScoreBar(
            label: 'Safe Braking',
            value: breakdown.safeBraking,
            weight: '25%',
            color: const Color(0xFF7C6FF7),
          ),
          const SizedBox(height: 12),
          _ScoreBar(
            label: 'Smooth Acceleration',
            value: breakdown.smoothAcceleration,
            weight: '20%',
            color: const Color(0xFFFF85A2),
          ),
          const SizedBox(height: 12),
          _ScoreBar(
            label: 'Stability',
            value: breakdown.stability,
            weight: '15%',
            color: const Color(0xFFFFD166),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MiniStat(
                label: 'Events',
                value: '${breakdown.totalEvents}',
                color: Colors.white,
              ),
              _MiniStat(
                label: 'Negative',
                value: '${breakdown.negativeEvents}',
                color: const Color(0xFFFF4757),
              ),
              _MiniStat(
                label: 'Positive',
                value: '${breakdown.positiveEvents}',
                color: const Color(0xFF00F5D4),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScoreBar extends StatelessWidget {
  final String label;
  final double value;
  final String weight;
  final Color color;

  const _ScoreBar({
    required this.label,
    required this.value,
    required this.weight,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
            Text(
              '${value.toStringAsFixed(0)}  ($weight)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: value / 100,
            minHeight: 6,
            backgroundColor: Colors.white.withValues(alpha: 0.06),
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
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

// ─── Smooth Driving Stat ──────────────────────────────────
class _SmoothDrivingStat extends StatelessWidget {
  final double percent;
  const _SmoothDrivingStat({required this.percent});

  @override
  Widget build(BuildContext context) {
    final color = percent >= 80
        ? const Color(0xFF00F5D4)
        : percent >= 60
        ? const Color(0xFFFFD166)
        : const Color(0xFFFF4757);

    return GlassCard(
      child: Row(
        children: [
          Icon(Icons.auto_awesome, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You maintained smooth driving for ${percent.toStringAsFixed(0)}% of the trip.',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: percent / 100,
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.06),
                    valueColor: AlwaysStoppedAnimation(color),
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

// ─── Insight Card ─────────────────────────────────────────
class _InsightCard extends StatelessWidget {
  final CoachInsight insight;
  const _InsightCard({required this.insight});

  @override
  Widget build(BuildContext context) {
    final color = _priorityColor(insight.priority);
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(insight.emoji, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  insight.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            insight.message,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.7),
              height: 1.4,
            ),
          ),
          if (insight.actionableAdvice != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: color.withValues(alpha: 0.15)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    size: 16,
                    color: color.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      insight.actionableAdvice!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.6),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Tip Card ─────────────────────────────────────────────
class _TipCard extends StatelessWidget {
  final String tip;
  const _TipCard({required this.tip});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF7C6FF7).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF7C6FF7).withValues(alpha: 0.15),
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
Color _gradeColor(String grade) {
  switch (grade) {
    case 'A+':
    case 'A':
      return const Color(0xFF00F5D4);
    case 'B+':
    case 'B':
      return const Color(0xFF26D9D1);
    case 'C':
      return const Color(0xFFFFD166);
    default:
      return const Color(0xFFFF4757);
  }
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

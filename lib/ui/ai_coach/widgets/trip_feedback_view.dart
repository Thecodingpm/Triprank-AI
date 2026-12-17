import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/core/ai/models/coach_report.dart';

class TripFeedbackView extends StatelessWidget {
  final TripFeedbackReport report;

  const TripFeedbackView({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _HeroVerdictCard(report: report),
          const SizedBox(height: 16),
          _SectionHeader(
            title: 'HOW YOU DROVE',
            trailing: _ScoreTag(eventsCount: report.breakdown.negativeEvents),
          ),
          const SizedBox(height: 8),
          _DrivingPillarsPanel(breakdown: report.breakdown),
          if (report.insights.isNotEmpty) ...[
            const SizedBox(height: 18),
            const _SectionHeader(title: 'WHAT HAPPENED ON THIS DRIVE'),
            const SizedBox(height: 8),
            _MomentsPanel(insights: report.insights),
          ],
          if (report.improvementTips.isNotEmpty) ...[
            const SizedBox(height: 18),
            const _SectionHeader(title: 'NEXT DRIVE FOCUS'),
            const SizedBox(height: 8),
            _NextDriveFocusCard(tips: report.improvementTips),
          ],
        ],
      ),
    );
  }
}

// ─── Palette Tokens (Obsidian + Amber) ──────────────────────

const _kSurfaceBg = Color(0xFF12141A);
const _kInnerBg = Color(0xFF171A22);
const _kAmber = Color(0xFFF5B935);
const _kTeal = Color(0xFF2DD4BF);
const _kGreen = Color(0xFF22C55E);
const _kOrange = Color(0xFFF97316);
const _kRed = Color(0xFFEF4444);

Color _accentForScore(double score) {
  if (score >= 88) return _kTeal;
  if (score >= 75) return _kGreen;
  if (score >= 60) return _kAmber;
  if (score >= 45) return _kOrange;
  return _kRed;
}

String _statusWordForScore(double score) {
  if (score >= 88) return 'Great';
  if (score >= 75) return 'Steady';
  if (score >= 60) return 'Fair';
  return 'Watch';
}

String _fallbackHeadline(TripFeedbackReport report) {
  if (report.headline.trim().isNotEmpty) return report.headline.trim();
  if (report.overallScore >= 88) return 'Clean, composed drive';
  if (report.overallScore >= 75) return 'Solid drive with minor bumps';
  if (report.overallScore >= 60) return 'Mixed drive — a few rushed spots';
  return 'Rough patches on this drive';
}

String _fallbackSummary(TripFeedbackReport report) {
  if (report.summary.trim().isNotEmpty) return report.summary.trim();
  final total = report.breakdown.negativeEvents;
  if (total == 0) {
    return 'Smooth pace, gentle braking, and steady turns from start to finish.';
  }
  return '$total abrupt moment${total == 1 ? '' : 's'} pulled your score down on this trip.';
}

String _formatDuration(Duration duration) {
  final mins = duration.inMinutes;
  if (mins < 1) {
    final secs = duration.inSeconds.clamp(1, 59);
    return '${secs}s';
  }
  if (mins < 60) return '$mins min';
  final hours = duration.inHours;
  final rem = mins.remainder(60);
  return rem == 0 ? '${hours}h' : '${hours}h ${rem}m';
}

String _formatTripMetaDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final month = months[(date.month - 1).clamp(0, 11)];
  final hour24 = date.hour;
  final period = hour24 >= 12 ? 'PM' : 'AM';
  final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
  final min = date.minute.toString().padLeft(2, '0');
  return '$month ${date.day} · $hour12:$min $period';
}

// ─── Section Header ─────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;

  const _SectionHeader({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _ScoreTag extends StatelessWidget {
  final int eventsCount;
  const _ScoreTag({required this.eventsCount});

  @override
  Widget build(BuildContext context) {
    final text = eventsCount == 0
        ? '0 rough moments'
        : '$eventsCount rough moment${eventsCount == 1 ? '' : 's'}';
    final color = eventsCount == 0 ? _kTeal : _kAmber;
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: color.withValues(alpha: 0.85),
      ),
    );
  }
}

// ─── 1. Hero Takeaway Card ──────────────────────────────────

class _HeroVerdictCard extends StatelessWidget {
  final TripFeedbackReport report;
  const _HeroVerdictCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final scoreAccent = _accentForScore(report.overallScore);
    final headline = _fallbackHeadline(report);
    final summary = _fallbackSummary(report);
    final hasRoute =
        report.routeLabel != null && report.routeLabel!.trim().isNotEmpty;
    final dateLabel = _formatTripMetaDate(report.tripDate);

    return Container(
      decoration: BoxDecoration(
        color: _kSurfaceBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scoreAccent.withValues(alpha: 0.10),
            _kSurfaceBg,
            _kSurfaceBg,
          ],
          stops: const [0.0, 0.42, 1.0],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Route & time strip
                Row(
                  children: [
                    if (hasRoute) ...[
                      Icon(
                        Icons.route_rounded,
                        size: 13,
                        color: _kAmber.withValues(alpha: 0.9),
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          report.routeLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ] else
                      const Spacer(),
                    Text(
                      dateLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Main takeaway + Score pill
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            headline,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              letterSpacing: -0.3,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            summary,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: Colors.white.withValues(alpha: 0.70),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    _ScoreBadge(
                      grade: report.grade,
                      score: report.overallScore,
                      accent: scoreAccent,
                    ),
                  ],
                ),

                if (report.avgSpeedKmh > 0 || report.maxSpeedKmh > 0) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Avg ${report.avgSpeedKmh.round()} km/h  ·  Peak ${report.maxSpeedKmh.round()} km/h  ·  ${report.level.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.62),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Hairline divider
          Divider(
            height: 1,
            thickness: 1,
            color: Colors.white.withValues(alpha: 0.08),
          ),

          // 3-Column Wheelz-style telemetry strip
          IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _HeroMetricCell(
                    label: 'DISTANCE',
                    value: '${report.distanceKm.toStringAsFixed(1)} km',
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                Expanded(
                  child: _HeroMetricCell(
                    label: 'DRIVE TIME',
                    value: _formatDuration(report.duration),
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
                Expanded(
                  child: _HeroMetricCell(
                    label: 'STEADY RIDE',
                    value: '${report.breakdown.smoothDrivingPercent.round()}%',
                    accent: _accentForScore(
                      report.breakdown.smoothDrivingPercent,
                    ),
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

class _ScoreBadge extends StatelessWidget {
  final String grade;
  final double score;
  final Color accent;

  const _ScoreBadge({
    required this.grade,
    required this.score,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 68),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            grade,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.05,
              color: accent,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${score.round()}/100',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.78),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroMetricCell extends StatelessWidget {
  final String label;
  final String value;
  final Color? accent;

  const _HeroMetricCell({
    required this.label,
    required this.value,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: accent ?? Colors.white,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: Colors.white.withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 2. Unified 4-Pillar Driving Panel ──────────────────────

class _DrivingPillarsPanel extends StatelessWidget {
  final TripScoreBreakdown breakdown;
  const _DrivingPillarsPanel({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final brakingTotal =
        breakdown.harshBrakingCount + breakdown.suddenStopCount;

    final rows = [
      _PillarData(
        icon: Icons.speed_rounded,
        title: 'Steady Flow',
        subtitle: _flowReason(breakdown),
        score: breakdown.smoothDriving,
      ),
      _PillarData(
        icon: Icons.pan_tool_alt_rounded,
        title: 'Braking Control',
        subtitle: brakingTotal == 0
            ? 'No hard stops on this drive'
            : '$brakingTotal hard stop${brakingTotal == 1 ? '' : 's'} detected',
        score: breakdown.safeBraking,
      ),
      _PillarData(
        icon: Icons.trending_up_rounded,
        title: 'Starts & Throttle',
        subtitle: breakdown.harshAccelerationCount == 0
            ? 'Even, gradual pull-aways'
            : '${breakdown.harshAccelerationCount} quick launch${breakdown.harshAccelerationCount == 1 ? '' : 'es'} from stops',
        score: breakdown.smoothAcceleration,
      ),
      _PillarData(
        icon: Icons.turn_right_rounded,
        title: 'Turns & Control',
        subtitle: breakdown.sharpTurnCount == 0
            ? 'Composed speed through bends'
            : '${breakdown.sharpTurnCount} fast corner${breakdown.sharpTurnCount == 1 ? '' : 's'} taken tight',
        score: breakdown.stability,
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: _kSurfaceBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            _PillarRow(data: rows[i]),
            if (i < rows.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: Colors.white.withValues(alpha: 0.07),
              ),
          ],
        ],
      ),
    );
  }

  String _flowReason(TripScoreBreakdown b) {
    final pct = b.smoothDrivingPercent.round();
    if (b.speedingCount > 0) {
      return 'Over pace ${b.speedingCount}x · $pct% steady';
    }
    if (b.phoneUsageCount > 0) {
      return 'Phone handling noted · $pct% steady';
    }
    if (pct >= 90) {
      return '$pct% calm cruising with steady speed';
    }
    return '$pct% steady driving across this route';
  }
}

class _PillarData {
  final IconData icon;
  final String title;
  final String subtitle;
  final double score;

  const _PillarData({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.score,
  });
}

class _PillarRow extends StatelessWidget {
  final _PillarData data;
  const _PillarRow({required this.data});

  @override
  Widget build(BuildContext context) {
    final accent = _accentForScore(data.score);
    final statusWord = _statusWordForScore(data.score);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(data.icon, size: 16, color: accent),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      data.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      data.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.56),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$statusWord · ${data.score.round()}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (data.score / 100).clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: 0.08),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 3. Unified Observations Panel ──────────────────────────

class _MomentsPanel extends StatelessWidget {
  final List<CoachInsight> insights;
  const _MomentsPanel({required this.insights});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kSurfaceBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < insights.length; i++) ...[
            _MomentRow(insight: insights[i]),
            if (i < insights.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 16,
                endIndent: 16,
                color: Colors.white.withValues(alpha: 0.07),
              ),
          ],
        ],
      ),
    );
  }
}

class _MomentRow extends StatelessWidget {
  final CoachInsight insight;
  const _MomentRow({required this.insight});

  Color get _priorityColor {
    switch (insight.priority) {
      case InsightPriority.critical:
        return _kRed;
      case InsightPriority.important:
        return _kOrange;
      case InsightPriority.moderate:
        return _kAmber;
      case InsightPriority.positive:
        return _kTeal;
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _priorityColor;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: accent.withValues(alpha: 0.25)),
            ),
            child: Text(insight.emoji, style: const TextStyle(fontSize: 16)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  insight.title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  insight.message,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                ),
                if (insight.actionableAdvice != null &&
                    insight.actionableAdvice!.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _kInnerBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: accent.withValues(alpha: 0.22)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            insight.actionableAdvice!,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.38,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── 4. Focused Next Drive Action Callout ───────────────────

class _NextDriveFocusCard extends StatelessWidget {
  final List<String> tips;
  const _NextDriveFocusCard({required this.tips});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kSurfaceBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _kAmber.withValues(alpha: 0.26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < tips.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _kAmber.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: _kAmber,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tips[i],
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: Colors.white.withValues(alpha: 0.86),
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

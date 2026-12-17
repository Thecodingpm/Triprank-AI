import 'dart:math' as math;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/analytics/viewmodel/analytics_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';

// ─── TripRank Matte Dark Palette (matches Dash & Trip Recap) ─
const Color _kBg = Colors.black;
const Color _kCard = Color(0xFF101216);
const Color _kTile = Color(0x0BFFFFFF); // white @ 4.5%
const Color _kBorder = Color(0x17FFFFFF); // white @ 9%
const Color _kMuted = Color(0xFF9CA3AF);
const Color _kGold = Color(0xFFF5B935);

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(analyticsProvider);
    final premium = ref.watch(premiumServiceProvider);
    final isPro = premium.hasFeature(PremiumFeature.advancedAnalytics);
    final router = GoRouter.maybeOf(context);
    final canPop = router?.canPop() ?? Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  if (canPop) ...[
                    GestureDetector(
                      onTap: () {
                        if (router != null && router.canPop()) {
                          router.pop();
                        } else {
                          Navigator.of(context).maybePop();
                        }
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _kCard,
                          border: Border.all(color: _kBorder),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white70,
                          size: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  const Expanded(
                    child: Text(
                      'Stats',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: _PeriodSegmentedPill(
                        selected: state.period,
                        isPro: isPro,
                        onChanged: (p) => ref
                            .read(analyticsProvider.notifier)
                            .changePeriod(p),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Body ──
            Expanded(
              child: state.isLoading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white38,
                        strokeWidth: 2,
                      ),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _OverviewCard(state: state),
                          const SizedBox(height: 12),
                          _HighlightsRow(state: state),
                          const SizedBox(height: 18),
                          const _SectionLabel('SCORE TREND'),
                          const SizedBox(height: 8),
                          _ScoreTrendCard(state: state),
                          const SizedBox(height: 18),
                          const _SectionLabel('DAILY DISTANCE'),
                          const SizedBox(height: 8),
                          _DailyDistanceCard(state: state),
                          const SizedBox(height: 18),
                          const _SectionLabel('CATEGORY SCORES'),
                          const SizedBox(height: 8),
                          _CategoryGridCard(state: state),
                          const SizedBox(height: 18),
                          const _SectionLabel('LATEST DRIVE SPEED'),
                          const SizedBox(height: 8),
                          _SpeedProfileCard(state: state),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Header Period Switcher ─────────────────────────────────

class _PeriodSegmentedPill extends StatelessWidget {
  final AnalyticsPeriod selected;
  final bool isPro;
  final ValueChanged<AnalyticsPeriod> onChanged;

  const _PeriodSegmentedPill({
    required this.selected,
    required this.isPro,
    required this.onChanged,
  });

  bool _isLocked(AnalyticsPeriod p) {
    if (isPro) return false;
    return p == AnalyticsPeriod.month || p == AnalyticsPeriod.threeMonths;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: AnalyticsPeriod.values.map((p) {
          final isSelected = p == selected;
          final locked = _isLocked(p);
          return GestureDetector(
            onTap: () {
              if (locked) {
                GoRouter.maybeOf(context)?.push(
                  AppRoutes.premium,
                  extra: {'feature': PremiumFeature.advancedAnalytics.name},
                );
              } else {
                HapticFeedback.selectionClick();
                onChanged(p);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _shortLabel(p),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected
                          ? Colors.white
                          : locked
                          ? Colors.white30
                          : _kMuted,
                    ),
                  ),
                  if (locked) ...[
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.lock_outline_rounded,
                      size: 11,
                      color: _kGold,
                    ),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  String _shortLabel(AnalyticsPeriod p) {
    switch (p) {
      case AnalyticsPeriod.week:
        return '7D';
      case AnalyticsPeriod.month:
        return '30D';
      case AnalyticsPeriod.threeMonths:
        return '90D';
    }
  }
}

// ─── Overview Card (matches TripRecapScreen nested structure) ─

class _OverviewCard extends ConsumerWidget {
  final AnalyticsState state;
  const _OverviewCard({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final hasTrips = state.totalTrips > 0;
    final scoreText = hasTrips ? state.avgScore.toStringAsFixed(0) : '--';

    return _ObsidianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Score + Trips Count
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Driver score',
                      style: TextStyle(
                        color: _kMuted,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: scoreText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 42,
                                fontWeight: FontWeight.w600,
                                height: 1.0,
                                letterSpacing: -1,
                              ),
                            ),
                            const TextSpan(
                              text: ' /100',
                              style: TextStyle(
                                color: _kMuted,
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _kTile,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Text(
                    '${state.totalTrips} trip${state.totalTrips == 1 ? '' : 's'} · ${_formatDuration(state.totalDrivingTime)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // 3-Column Metrics Tile (exact TripRecapScreen layout)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
            decoration: BoxDecoration(
              color: _kTile,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _kBorder),
            ),
            child: IntrinsicHeight(
              child: Row(
                children: [
                  Expanded(
                    child: _RecessedStatCell(
                      icon: Icons.route_rounded,
                      iconColor: const Color(0xFF60A5FA),
                      label: 'DISTANCE',
                      value: unit.formatDistanceValue(state.totalDistanceKm),
                      unitLabel: unit.distanceLabelLower,
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                  Expanded(
                    child: _RecessedStatCell(
                      icon: Icons.speed_rounded,
                      iconColor: _kGold,
                      label: 'AVG SPEED',
                      value: unit.formatSpeedValue(state.avgSpeedKmh),
                      unitLabel: unit.speedLabelLower,
                    ),
                  ),
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                  Expanded(
                    child: _RecessedStatCell(
                      icon: Icons.bolt_rounded,
                      iconColor: const Color(0xFFF87171),
                      label: 'MAX SPEED',
                      value: unit.formatSpeedValue(state.maxSpeedKmh),
                      unitLabel: unit.speedLabelLower,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Segmented Driving Mix Bar (matches TripRecap SPEED DISTRIBUTION bar)
          const SizedBox(height: 12),
          _DrivingMixTile(breakdown: state.eventBreakdown),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}

class _RecessedStatCell extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String unitLabel;

  const _RecessedStatCell({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.unitLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: iconColor),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _kMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: ' $unitLabel',
                    style: const TextStyle(
                      color: _kMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DrivingMixTile extends StatelessWidget {
  final EventBreakdown breakdown;
  const _DrivingMixTile({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final items = [
      (
        label: 'Smooth',
        count: breakdown.smoothDriving,
        color: const Color(0xFF2DD4BF),
      ),
      (label: 'Brake', count: breakdown.harshBraking, color: _kGold),
      (
        label: 'Accel',
        count: breakdown.harshAcceleration,
        color: const Color(0xFFFB923C),
      ),
      (
        label: 'Turns',
        count: breakdown.sharpTurns,
        color: const Color(0xFF4ADE80),
      ),
      (
        label: 'Speed',
        count: breakdown.speeding,
        color: const Color(0xFFEF4444),
      ),
      (
        label: 'Phone',
        count: breakdown.phoneUsage,
        color: const Color(0xFFA78BFA),
      ),
    ];
    final total = breakdown.total;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _kTile,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'DRIVING MIX',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _kMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                total == 0 ? 'No events' : '$total total',
                style: const TextStyle(
                  color: _kMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 10,
              child: total == 0
                  ? Container(color: Colors.white.withValues(alpha: 0.08))
                  : Row(
                      children: [
                        for (final item in items)
                          if (item.count > 0)
                            Expanded(
                              flex: item.count,
                              child: Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 0.5,
                                ),
                                color: item.color,
                              ),
                            ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final item in items)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: item.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${item.label} ${item.count}',
                      style: TextStyle(
                        color: item.count > 0 ? Colors.white : _kMuted,
                        fontSize: 11,
                        fontWeight: item.count > 0
                            ? FontWeight.w600
                            : FontWeight.w500,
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

// ─── Secondary 2-Up Highlights Row ──────────────────────────

class _HighlightsRow extends ConsumerWidget {
  final AnalyticsState state;
  const _HighlightsRow({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final bestScore = state.scoreTrend.isEmpty
        ? null
        : state.scoreTrend.reduce(math.max);

    return Row(
      children: [
        Expanded(
          child: _ObsidianCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '30-DAY DISTANCE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _kMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  unit.formatDistance(state.monthlyDistanceKm, decimals: 1),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _ObsidianCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'BEST TRIP SCORE',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _kMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  bestScore == null ? '--' : '${bestScore.round()}/100',
                  style: TextStyle(
                    color: bestScore == null ? _kMuted : _kGold,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Score Trend Chart ───────────────────────────────────────

class _ScoreTrendCard extends StatefulWidget {
  final AnalyticsState state;
  const _ScoreTrendCard({required this.state});

  @override
  State<_ScoreTrendCard> createState() => _ScoreTrendCardState();
}

class _ScoreTrendCardState extends State<_ScoreTrendCard> {
  int? _lastTouchedIndex;

  @override
  Widget build(BuildContext context) {
    final trend = widget.state.scoreTrend;
    return _ObsidianCard(
      child: SizedBox(
        height: 176,
        child: trend.isEmpty
            ? const _EmptyChart(message: 'No completed trips yet')
            : LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: Colors.white.withValues(alpha: 0.06),
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 26,
                        interval: math.max(
                          1,
                          (trend.length / 6).ceilToDouble(),
                        ),
                        getTitlesWidget: (value, _) => Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '#${value.toInt() + 1}',
                            style: const TextStyle(
                              fontSize: 10,
                              color: _kMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 30,
                        interval: 25,
                        getTitlesWidget: (value, _) => Text(
                          value.toInt().toString(),
                          style: const TextStyle(fontSize: 10, color: _kMuted),
                        ),
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: trend
                          .asMap()
                          .entries
                          .map((e) => FlSpot(e.key.toDouble(), e.value))
                          .toList(),
                      isCurved: true,
                      curveSmoothness: 0.25,
                      color: Colors.white,
                      barWidth: 2.2,
                      isStrokeCapRound: true,
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white.withValues(alpha: 0.12),
                            Colors.white.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                      dotData: FlDotData(
                        show: trend.length <= 14,
                        getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                          radius: 3,
                          color: _kGold,
                          strokeWidth: 1.5,
                          strokeColor: _kCard,
                        ),
                      ),
                    ),
                  ],
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => const Color(0xFF1A1D24),
                      getTooltipItems: (spots) => spots.map((spot) {
                        return LineTooltipItem(
                          '${spot.y.round()}/100',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        );
                      }).toList(),
                    ),
                    touchCallback: (event, response) {
                      final idx =
                          response?.lineBarSpots?.firstOrNull?.spotIndex;
                      if (idx != null && idx != _lastTouchedIndex) {
                        _lastTouchedIndex = idx;
                        HapticFeedback.selectionClick();
                      }
                      if (event is FlPanEndEvent || event is FlTapUpEvent) {
                        _lastTouchedIndex = null;
                      }
                    },
                  ),
                  minY: 0,
                  maxY: 100,
                ),
              ),
      ),
    );
  }
}

// ─── Daily Distance Chart ────────────────────────────────────

class _DailyDistanceCard extends ConsumerWidget {
  final AnalyticsState state;
  const _DailyDistanceCard({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final days = state.dailyStats;
    return _ObsidianCard(
      child: SizedBox(
        height: 168,
        child: days.isEmpty
            ? const _EmptyChart(message: 'No daily distance yet')
            : BarChart(
                BarChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: Colors.white.withValues(alpha: 0.06),
                      strokeWidth: 1,
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 38,
                        getTitlesWidget: (value, _) => Text(
                          '${value.toInt()} ${unit.distanceLabelLower}',
                          style: const TextStyle(fontSize: 9.5, color: _kMuted),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (value, _) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= days.length) {
                            return const SizedBox.shrink();
                          }
                          final d = days[idx].date;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              '${d.day}/${d.month}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: _kMuted,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: days.asMap().entries.map((e) {
                    return BarChartGroupData(
                      x: e.key,
                      barRods: [
                        BarChartRodData(
                          toY: unit.distance(e.value.distanceKm),
                          width: days.length > 14 ? 8 : 14,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.white.withValues(alpha: 0.22),
                              Colors.white.withValues(alpha: 0.9),
                            ],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => const Color(0xFF1A1D24),
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        return BarTooltipItem(
                          '${rod.toY.toStringAsFixed(1)} ${unit.distanceLabelLower}',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

// ─── Category Scores Grid ────────────────────────────────────

class _CategoryGridCard extends StatelessWidget {
  final AnalyticsState state;
  const _CategoryGridCard({required this.state});

  @override
  Widget build(BuildContext context) {
    final hasTrips = state.totalTrips > 0;
    final items = [
      ('Braking', state.brakingScore),
      ('Accel', state.accelerationScore),
      ('Turns', state.corneringScore),
      ('Speed', state.speedScore),
      ('Focus', state.focusScore),
      ('Smoothness', state.smoothnessScore),
    ];

    return _ObsidianCard(
      padding: const EdgeInsets.all(12),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
          mainAxisExtent: 64,
        ),
        itemBuilder: (context, index) {
          final item = items[index];
          final valueText = hasTrips ? '${item.$2.round()}' : '--';
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: _kTile,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _kBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _kMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      valueText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: hasTrips ? (item.$2 / 100).clamp(0.0, 1.0) : 0.0,
                    minHeight: 3,
                    backgroundColor: Colors.white.withValues(alpha: 0.08),
                    valueColor: const AlwaysStoppedAnimation<Color>(_kGold),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ─── Speed Profile Card ──────────────────────────────────────

class _SpeedProfileCard extends ConsumerWidget {
  final AnalyticsState state;
  const _SpeedProfileCard({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final profile = state.speedProfile;

    return _ObsidianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (state.maxSpeedKmh > 0) ...[
            Row(
              children: [
                const Text(
                  'Peak speed',
                  style: TextStyle(
                    color: _kMuted,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                Text(
                  unit.formatSpeed(state.maxSpeedKmh),
                  style: const TextStyle(
                    color: _kGold,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            height: 164,
            child: profile.isEmpty
                ? const _EmptyChart(message: 'No speed data yet')
                : LineChart(
                    LineChartData(
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: Colors.white.withValues(alpha: 0.06),
                          strokeWidth: 1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 32,
                            getTitlesWidget: (value, _) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(
                                fontSize: 10,
                                color: _kMuted,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 22,
                            interval: _xInterval(profile),
                            getTitlesWidget: (value, _) {
                              if (value == 0) return const SizedBox.shrink();
                              return Text(
                                '${value.toInt()}m',
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: _kMuted,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: profile
                              .map(
                                (p) => FlSpot(
                                  p.minuteOffset,
                                  unit.speed(p.speedKmh),
                                ),
                              )
                              .toList(),
                          isCurved: true,
                          curveSmoothness: 0.25,
                          color: _kGold,
                          barWidth: 2.2,
                          isStrokeCapRound: true,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                _kGold.withValues(alpha: 0.16),
                                _kGold.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => const Color(0xFF1A1D24),
                          getTooltipItems: (spots) => spots.map((spot) {
                            return LineTooltipItem(
                              '${spot.y.round()} ${unit.speedLabelLower}',
                              const TextStyle(
                                color: _kGold,
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      minY: 0,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  double _xInterval(List<SpeedDataPoint> profile) {
    if (profile.isEmpty) return 1;
    final maxMin = profile.last.minuteOffset;
    if (maxMin <= 5) return 1;
    if (maxMin <= 15) return 3;
    if (maxMin <= 30) return 5;
    return 10;
  }
}

// ─── Shared Containers ───────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: _kMuted,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
        ),
      ),
    );
  }
}

class _ObsidianCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _ObsidianCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kBorder),
      ),
      child: child,
    );
  }
}

class _EmptyChart extends StatelessWidget {
  final String message;
  const _EmptyChart({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        message,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: _kMuted,
        ),
      ),
    );
  }
}

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/analytics/viewmodel/analytics_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';

// ─── Shared design tokens (this screen) ──────────────────────
// Matches the app's actual neutral black/gray palette (same tones as the
// Dashboard screen) — no blue, which was never part of the app's theme.
const Color _kBg = Colors.black;
const Color _kCardTop = Color(0xFF151515);
const Color _kCardBottom = Color(0xFF0D0D0D);
const Color _kCardBorder = Color(0xFF262626);
const Color _kAccent = Colors.white;
const double _kCardRadius = 16.0;

class AnalyticsScreen extends ConsumerWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(analyticsProvider);
    final premium = ref.watch(premiumServiceProvider);
    final isPro = premium.hasFeature(PremiumFeature.advancedAnalytics);

    return Scaffold(
      backgroundColor: _kBg,
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                // ── Header ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                  child: Row(
                    children: [
                      if (context.canPop()) ...[
                        GestureDetector(
                          onTap: () => context.pop(),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.fromBorderSide(
                                BorderSide(color: _kCardBorder),
                              ),
                            ),
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white54,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                      const Text(
                        'ANALYTICS',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 4,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                // ── Content ──
                Expanded(
                  child: state.isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white24,
                            strokeWidth: 2,
                          ),
                        )
                      : SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ── Period selector ──
                              _PeriodSelector(
                                selected: state.period,
                                isPro: isPro,
                                onChanged: (p) => ref
                                    .read(analyticsProvider.notifier)
                                    .changePeriod(p),
                              ),
                              const SizedBox(height: 24),

                              // ── Hero stats row ──
                              _HeroStatsRow(state: state),
                              const SizedBox(height: 12),
                              _SecondaryStatsRow(state: state),
                              const SizedBox(height: 20),

                              // ── Score trend chart ──
                              _SectionHeader(
                                title: 'SCORE TREND',
                                subtitle:
                                    'Your driver score after each completed trip, most recent on the right.',
                              ),
                              const SizedBox(height: 12),
                              _ScoreTrendChart(state: state),
                              const SizedBox(height: 28),

                              // ── Speed profile chart ──
                              _SectionHeader(
                                title: 'SPEED PROFILE',
                                subtitle:
                                    'Your speed over time during your most recent trip.',
                              ),
                              const SizedBox(height: 12),
                              _SpeedProfileChart(state: state),
                              const SizedBox(height: 28),

                              // ── Driving events chart ──
                              _SectionHeader(
                                title: 'DRIVING EVENTS',
                                subtitle:
                                    'How many times each was detected across trips in this period. Tap a bar for the exact count.',
                              ),
                              const SizedBox(height: 12),
                              _EventBreakdownChart(state: state),
                              const SizedBox(height: 28),

                              // ── Daily distance chart ──
                              _SectionHeader(
                                title: 'DAILY DISTANCE',
                                subtitle:
                                    'Distance driven on each day in this period.',
                              ),
                              const SizedBox(height: 12),
                              _DailyDistanceChart(state: state),
                              const SizedBox(height: 28),

                              // ── Score breakdown ──
                              _SectionHeader(
                                title: 'SCORE BREAKDOWN',
                                subtitle:
                                    'Each category scored 0–100 from this period\'s trips — higher means safer driving in that category.',
                              ),
                              const SizedBox(height: 12),
                              _ScoreBreakdown(state: state),
                              const SizedBox(height: 40),
                            ],
                          ),
                        ),
                ),

                // ── Content End ──
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Period Selector ──────────────────────────────────────

class _PeriodSelector extends StatelessWidget {
  final AnalyticsPeriod selected;
  final bool isPro;
  final ValueChanged<AnalyticsPeriod> onChanged;

  const _PeriodSelector({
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
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_kCardTop, _kCardBottom],
        ),
        border: Border.all(color: _kCardBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: AnalyticsPeriod.values.map((p) {
          final isSelected = p == selected;
          final locked = _isLocked(p);
          return Expanded(
            child: GestureDetector(
              onTap: () {
                if (locked) {
                  context.push(
                    AppRoutes.premium,
                    extra: {'feature': PremiumFeature.advancedAnalytics.name},
                  );
                } else {
                  HapticFeedback.selectionClick();
                  onChanged(p);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _periodLabel(p),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          color: isSelected
                              ? Colors.black
                              : locked
                              ? Colors.white24
                              : Colors.white38,
                        ),
                      ),
                      if (locked) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.lock_outline,
                          size: 10,
                          color: Colors.amber.withValues(alpha: 0.8),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  String _periodLabel(AnalyticsPeriod p) {
    switch (p) {
      case AnalyticsPeriod.week:
        return '7 DAYS';
      case AnalyticsPeriod.month:
        return '30 DAYS';
      case AnalyticsPeriod.threeMonths:
        return '90 DAYS';
    }
  }
}

// ─── Hero Stats ───────────────────────────────────────────

class _HeroStatsRow extends ConsumerWidget {
  final AnalyticsState state;
  const _HeroStatsRow({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.speed_rounded,
            value: state.avgScore.toStringAsFixed(1),
            label: 'AVG SCORE',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.route_rounded,
            value: '${state.totalTrips}',
            label: 'TOTAL TRIPS',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.straighten_rounded,
            value: unit.formatDistanceValue(state.totalDistanceKm),
            label: '${unit.distanceLabel} DRIVEN',
          ),
        ),
      ],
    );
  }
}

class _SecondaryStatsRow extends ConsumerWidget {
  final AnalyticsState state;
  const _SecondaryStatsRow({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            icon: Icons.timer_outlined,
            value: _formatDuration(state.totalDrivingTime),
            label: 'DRIVE TIME',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.speed_outlined,
            value: unit.formatSpeedValue(state.avgSpeedKmh),
            label: 'AVG ${unit.speedLabel}',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            icon: Icons.calendar_month_rounded,
            value: unit.formatDistanceValue(state.monthlyDistanceKm),
            // Always a trailing-30-day figure, independent of the period
            // toggle above — labeled explicitly so it doesn't read as
            // "stuck" when you switch to 7/90 days and this number doesn't
            // move with it.
            label: '30-DAY ${unit.distanceLabel}',
          ),
        ),
      ],
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _StatCard({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_kCardTop, _kCardBottom],
        ),
        borderRadius: BorderRadius.circular(_kCardRadius),
        border: Border.all(color: _kCardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, size: 16, color: _kAccent),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: Colors.white,
              letterSpacing: -0.5,
              height: 1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: Colors.white.withValues(alpha: 0.35),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section Header ───────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _SectionHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 8,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.5,
            color: Colors.white.withValues(alpha: 0.35),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              height: 1.3,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Score Trend Chart ────────────────────────────────────

class _ScoreTrendChart extends StatefulWidget {
  final AnalyticsState state;
  const _ScoreTrendChart({required this.state});

  @override
  State<_ScoreTrendChart> createState() => _ScoreTrendChartState();
}

class _ScoreTrendChartState extends State<_ScoreTrendChart> {
  AnalyticsState get state => widget.state;
  int? _lastTouchedIndex;

  @override
  Widget build(BuildContext context) {
    return _ChartCard(
      child: SizedBox(
        height: 200,
        child: state.scoreTrend.isEmpty
            ? _EmptyChart(message: 'Complete trips to see score trends')
            : LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: 25,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: Colors.white.withValues(alpha: 0.05),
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
                        reservedSize: 30,
                        interval: math.max(
                          1,
                          (state.scoreTrend.length / 6).ceilToDouble(),
                        ),
                        getTitlesWidget: (value, meta) {
                          return Text(
                            '#${value.toInt() + 1}',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                          );
                        },
                      ),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        interval: 25,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.toInt().toString(),
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  lineBarsData: [
                    LineChartBarData(
                      spots: state.scoreTrend
                          .asMap()
                          .entries
                          .map((e) => FlSpot(e.key.toDouble(), e.value))
                          .toList(),
                      isCurved: true,
                      curveSmoothness: 0.3,
                      color: _kAccent,
                      barWidth: 2.5,
                      isStrokeCapRound: true,
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            _kAccent.withValues(alpha: 0.15),
                            _kAccent.withValues(alpha: 0.0),
                          ],
                        ),
                      ),
                      dotData: FlDotData(
                        show: state.scoreTrend.length <= 15,
                        getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                          radius: 3,
                          color: _kAccent,
                          strokeWidth: 1.5,
                          strokeColor: _kBg,
                        ),
                      ),
                    ),
                  ],
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => _kCardTop,
                      getTooltipItems: (spots) => spots.map((spot) {
                        return LineTooltipItem(
                          spot.y.toStringAsFixed(1),
                          TextStyle(
                            color: _kAccent,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        );
                      }).toList(),
                    ),
                    getTouchedSpotIndicator: (barData, indicators) {
                      return indicators.map((_) {
                        return TouchedSpotIndicatorData(
                          FlLine(
                            color: _kAccent.withValues(alpha: 0.5),
                            strokeWidth: 1,
                            dashArray: [4, 4],
                          ),
                          FlDotData(
                            getDotPainter: (spot, _, _, _) =>
                                FlDotCirclePainter(
                                  radius: 4.5,
                                  color: Colors.white,
                                  strokeWidth: 2,
                                  strokeColor: _kAccent,
                                ),
                          ),
                        );
                      }).toList();
                    },
                    touchCallback: (event, response) {
                      final index =
                          response?.lineBarSpots?.firstOrNull?.spotIndex;
                      if (index != null && index != _lastTouchedIndex) {
                        _lastTouchedIndex = index;
                        HapticFeedback.selectionClick();
                      }
                      if (event is FlPanEndEvent ||
                          event is FlPanCancelEvent ||
                          event is FlTapUpEvent ||
                          event is FlTapCancelEvent ||
                          event is FlPointerExitEvent) {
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

// ─── Speed Profile Chart ──────────────────────────────────

class _SpeedProfileChart extends ConsumerWidget {
  final AnalyticsState state;
  const _SpeedProfileChart({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    return _ChartCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'LAST TRIP SPEED',
                style: TextStyle(
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
              if (state.maxSpeedKmh > 0)
                Text(
                  'MAX  ${unit.formatSpeed(state.maxSpeedKmh)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    letterSpacing: 1,
                    color: Colors.white70,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            child: state.speedProfile.isEmpty
                ? _EmptyChart(message: 'No speed profile data')
                : LineChart(
                    LineChartData(
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (value) => FlLine(
                          color: Colors.white.withValues(alpha: 0.05),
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
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: TextStyle(
                                fontSize: 9,
                                color: Colors.white.withValues(alpha: 0.3),
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: _xInterval(),
                            getTitlesWidget: (value, meta) {
                              if (value == 0) return const SizedBox.shrink();
                              return Text(
                                '${value.toInt()}m',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.white.withValues(alpha: 0.3),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: state.speedProfile
                              .map(
                                (p) => FlSpot(
                                  p.minuteOffset,
                                  unit.speed(p.speedKmh),
                                ),
                              )
                              .toList(),
                          isCurved: true,
                          curveSmoothness: 0.2,
                          color: Colors.white70,
                          barWidth: 2,
                          isStrokeCapRound: true,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.08),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => _kCardTop,
                          getTooltipItems: (spots) => spots.map((spot) {
                            return LineTooltipItem(
                              '${spot.y.toStringAsFixed(0)} ${unit.speedLabelLower}',
                              const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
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

  double _xInterval() {
    if (state.speedProfile.isEmpty) return 1;
    final maxMin = state.speedProfile.last.minuteOffset;
    if (maxMin <= 5) return 1;
    if (maxMin <= 15) return 3;
    if (maxMin <= 30) return 5;
    return 10;
  }
}

// ─── Event Breakdown Chart ────────────────────────────────

class _EventBreakdownChart extends StatelessWidget {
  final AnalyticsState state;
  const _EventBreakdownChart({required this.state});

  @override
  Widget build(BuildContext context) {
    final eb = state.eventBreakdown;

    return _ChartCard(
      child: Column(
        children: [
          // Bar chart
          SizedBox(
            height: 180,
            child: eb.total == 0
                ? _EmptyChart(message: 'No driving events recorded')
                : BarChart(
                    BarChartData(
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: _barInterval(eb),
                        getDrawingHorizontalLine: (value) => FlLine(
                          color: Colors.white.withValues(alpha: 0.05),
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
                            reservedSize: 28,
                            interval: _barInterval(eb),
                            getTitlesWidget: (value, meta) => Text(
                              '${value.toInt()}',
                              style: TextStyle(
                                fontSize: 10,
                                color: Colors.white.withValues(alpha: 0.3),
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 42,
                            getTitlesWidget: (value, meta) {
                              const labels = [
                                'BRAKE',
                                'ACCEL',
                                'TURN',
                                'SPEED',
                                'PHONE',
                                'SMOOTH',
                              ];
                              final idx = value.toInt();
                              if (idx < 0 || idx >= labels.length) {
                                return const SizedBox.shrink();
                              }
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const SizedBox(height: 6),
                                  Text(
                                    labels[idx],
                                    style: TextStyle(
                                      fontSize: 7,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1,
                                      color: Colors.white.withValues(
                                        alpha: 0.35,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      barGroups: _buildBarGroups(eb),
                      barTouchData: BarTouchData(
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => _kCardTop,
                          getTooltipItem: (group, groupIndex, rod, rodIndex) {
                            const names = [
                              'Harsh Braking',
                              'Hard Accel',
                              'Sharp Turns',
                              'Speeding',
                              'Phone Use',
                              'Smooth',
                            ];
                            return BarTooltipItem(
                              '${names[groupIndex]}\n${rod.toY.toInt()}',
                              const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 14),
          // Legend
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _LegendDot(color: Colors.white70, label: 'Braking'),
              _LegendDot(color: _kAccent, label: 'Accel'),
              _LegendDot(color: Colors.white38, label: 'Turns'),
              _LegendDot(
                color: _kAccent.withValues(alpha: 0.6),
                label: 'Speed',
              ),
              _LegendDot(color: Colors.white24, label: 'Phone'),
              _LegendDot(color: _kAccent, label: 'Smooth'),
            ],
          ),
        ],
      ),
    );
  }

  double _barInterval(EventBreakdown eb) {
    final maxVal = [
      eb.harshBraking,
      eb.harshAcceleration,
      eb.sharpTurns,
      eb.speeding,
      eb.phoneUsage,
      eb.smoothDriving,
    ].reduce(math.max);
    if (maxVal <= 5) return 1;
    if (maxVal <= 20) return 5;
    return 10;
  }

  List<BarChartGroupData> _buildBarGroups(EventBreakdown eb) {
    final data = [
      (eb.harshBraking, Colors.white70),
      (eb.harshAcceleration, _kAccent),
      (eb.sharpTurns, Colors.white38),
      (eb.speeding, _kAccent.withValues(alpha: 0.6)),
      (eb.phoneUsage, Colors.white24),
      (eb.smoothDriving, _kAccent),
    ];

    return data.asMap().entries.map((e) {
      return BarChartGroupData(
        x: e.key,
        barRods: [
          BarChartRodData(
            toY: e.value.$1.toDouble(),
            width: 22,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(6),
              topRight: Radius.circular(6),
            ),
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [e.value.$2.withValues(alpha: 0.3), e.value.$2],
            ),
          ),
        ],
      );
    }).toList();
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 8,
            fontWeight: FontWeight.w700,
            letterSpacing: 1,
            color: Colors.white.withValues(alpha: 0.35),
          ),
        ),
      ],
    );
  }
}

// ─── Daily Distance Chart ─────────────────────────────────

class _DailyDistanceChart extends ConsumerWidget {
  final AnalyticsState state;
  const _DailyDistanceChart({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    return _ChartCard(
      child: SizedBox(
        height: 180,
        child: state.dailyStats.isEmpty
            ? _EmptyChart(message: 'No daily data yet')
            : BarChart(
                BarChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (value) => FlLine(
                      color: Colors.white.withValues(alpha: 0.05),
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
                        reservedSize: 36,
                        getTitlesWidget: (value, meta) => Text(
                          '${value.toInt()} ${unit.distanceLabelLower}',
                          style: TextStyle(
                            fontSize: 9,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= state.dailyStats.length) {
                            return const SizedBox.shrink();
                          }
                          final d = state.dailyStats[idx].date;
                          return Text(
                            '${d.day}/${d.month}',
                            style: TextStyle(
                              fontSize: 9,
                              color: Colors.white.withValues(alpha: 0.3),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  barGroups: state.dailyStats.asMap().entries.map((e) {
                    return BarChartGroupData(
                      x: e.key,
                      barRods: [
                        BarChartRodData(
                          toY: unit.distance(e.value.distanceKm),
                          width: state.dailyStats.length > 14 ? 8 : 16,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(4),
                            topRight: Radius.circular(4),
                          ),
                          gradient: const LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [_kCardBorder, _kAccent],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => _kCardTop,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        return BarTooltipItem(
                          '${rod.toY.toStringAsFixed(1)} ${unit.distanceLabelLower}',
                          const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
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

// ─── Score Breakdown ──────────────────────────────────────

class _ScoreBreakdown extends StatelessWidget {
  final AnalyticsState state;
  const _ScoreBreakdown({required this.state});

  @override
  Widget build(BuildContext context) {
    final scores = [
      ('BRAKING', state.brakingScore),
      ('ACCELERATION', state.accelerationScore),
      ('CORNERING', state.corneringScore),
      ('SPEED', state.speedScore),
      ('FOCUS', state.focusScore),
      ('SMOOTHNESS', state.smoothnessScore),
    ];

    return _ChartCard(
      child: Column(
        children: scores.map((s) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 90,
                  child: Text(
                    s.$1,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      color: Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Stack(
                      children: [
                        Container(
                          height: 10,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        FractionallySizedBox(
                          widthFactor: (s.$2 / 100).clamp(0.0, 1.0),
                          child: Container(
                            height: 10,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  _kAccent.withValues(alpha: 0.4),
                                  _kAccent,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(4),
                              boxShadow: [
                                BoxShadow(
                                  color: _kAccent.withValues(alpha: 0.15),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 32,
                  child: Text(
                    s.$2.toStringAsFixed(0),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _kAccent,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ─── Chart Card Container ─────────────────────────────────

class _ChartCard extends StatelessWidget {
  final Widget child;
  const _ChartCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_kCardTop, _kCardBottom],
        ),
        borderRadius: BorderRadius.circular(_kCardRadius),
        border: Border.all(color: _kCardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }
}

// ─── Empty Chart Placeholder ──────────────────────────────

class _EmptyChart extends StatelessWidget {
  final String message;
  const _EmptyChart({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.bar_chart_rounded,
            size: 28,
            color: Colors.white.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 8),
          Text(
            message.toUpperCase(),
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.5,
              color: Colors.white.withValues(alpha: 0.25),
            ),
          ),
        ],
      ),
    );
  }
}

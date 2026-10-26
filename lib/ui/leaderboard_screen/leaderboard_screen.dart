import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/features/leaderboards/models/leaderboard_entry.dart';
import 'package:trip_pulse_ai/features/leaderboards/viewmodel/leaderboard_viewmodel.dart';
import 'package:trip_pulse_ai/ui/widgets/ranked_avatar.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/ui/premium_screen/enroad_paywall_view.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Leaderboard Screen — Tesla × Strava Dark Edition
// Pure black, precise typography, thin arcs, grid background
// ─────────────────────────────────────────────────────────────────────────────

class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(leaderboardProvider);
    final premium = ref.watch(premiumServiceProvider);
    final isPro = premium.hasFeature(PremiumFeature.leaderboardAccess);

    if (!isPro) {
      return EnroadPaywallView(
        allowDismiss: false,
        hero: PaywallHero.rank,
        onClose: () {},
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Quiet depth without the old technical grid treatment.
          const _RankBackground(),

          SafeArea(
            child: Column(
              children: [
                // ── Header ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 20, 28, 0),
                  child: Row(
                    children: [
                      if (context.canPop()) ...[
                        GestureDetector(
                          onTap: () => context.pop(),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF222222),
                              ),
                            ),
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white54,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                      ],
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LEADERBOARD',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 4,
                              color: Colors.white.withValues(alpha: 0.35),
                              height: 1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _boardSubtitle(state.boardType),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => ref
                            .read(leaderboardProvider.notifier)
                            .loadLeaderboard(),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF222222)),
                          ),
                          child: const Icon(
                            Icons.refresh_rounded,
                            color: Colors.white54,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // ── Board type tabs ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: _BoardTypeTabs(
                    selected: state.boardType,
                    onChanged: (t) => ref
                        .read(leaderboardProvider.notifier)
                        .changeBoardType(t),
                  ),
                ),

                const SizedBox(height: 10),

                // ── Ranking criteria selector (Miles / Score / XP / Speed) ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: _CriteriaSelector(
                    selected: state.criteria,
                    onChanged: (c) => ref
                        .read(leaderboardProvider.notifier)
                        .changeCriteria(c),
                    isPremium: isPro,
                    unit: ref.watch(unitProvider),
                    onToggleUnit: () =>
                        ref.read(unitProvider.notifier).toggle(),
                  ),
                ),

                const SizedBox(height: 10),

                // ── Period selector ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: _PeriodSelector(
                    selected: state.period,
                    onChanged: (p) =>
                        ref.read(leaderboardProvider.notifier).changePeriod(p),
                  ),
                ),

                const SizedBox(height: 14),

                // ── Content ──
                Expanded(
                  child: state.isLoading
                      ? _buildLoading()
                      : state.errorMessage != null
                      ? _buildError(state.errorMessage!, ref)
                      : state.entries.isEmpty
                      ? _buildEmpty(state.boardType)
                      : _LeaderboardBody(
                          entries: state.entries,
                          criteria: state.criteria,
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

  String _boardSubtitle(LeaderboardType type) {
    switch (type) {
      case LeaderboardType.city:
        return 'City Rankings';
      case LeaderboardType.country:
        return 'National Rankings';
      case LeaderboardType.region:
        return 'Regional Rankings';
      case LeaderboardType.global:
        return 'Global Rankings';
    }
  }

  Widget _buildLoading() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'LOADING',
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
              color: Colors.white.withValues(alpha: 0.25),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError(String message, WidgetRef ref) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 36,
            color: Colors.white.withValues(alpha: 0.15),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: () =>
                ref.read(leaderboardProvider.notifier).loadLeaderboard(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF333333)),
              ),
              child: Text(
                'RETRY',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                  color: Colors.white.withValues(alpha: 0.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(LeaderboardType boardType) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '—',
            style: TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.w100,
              color: Colors.white.withValues(alpha: 0.1),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'NO DRIVERS YET',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
              color: Colors.white.withValues(alpha: 0.25),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Be the first in your ${boardType.label.toLowerCase()}',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.2),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Background
// ─────────────────────────────────────────────────────────────────────────────

class _RankBackground extends StatelessWidget {
  const _RankBackground();

  @override
  Widget build(BuildContext context) {
    return const Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF111113), Color(0xFF070708), Colors.black],
            stops: [0, 0.42, 1],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Board Type Tabs — sharp, minimal segmented selector
// ─────────────────────────────────────────────────────────────────────────────

class _BoardTypeTabs extends StatelessWidget {
  final LeaderboardType selected;
  final ValueChanged<LeaderboardType> onChanged;

  const _BoardTypeTabs({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: Color(0xFF222222)),
        ),
      ),
      child: Row(
        children: LeaderboardType.values.map((type) {
          final isActive = type == selected;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(type),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isActive ? Colors.white : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    Icon(
                      _iconFor(type),
                      size: 16,
                      color: isActive
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.2),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      type.label.toUpperCase(),
                      style: TextStyle(
                        fontSize: 7,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: isActive
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.25),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  IconData _iconFor(LeaderboardType type) {
    switch (type) {
      case LeaderboardType.city:
        return Icons.location_city_rounded;
      case LeaderboardType.country:
        return Icons.flag_rounded;
      case LeaderboardType.region:
        return Icons.public_rounded;
      case LeaderboardType.global:
        return Icons.language_rounded;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Period Selector — underscore-style tabs
// ─────────────────────────────────────────────────────────────────────────────

class _PeriodSelector extends StatelessWidget {
  final LeaderboardPeriod selected;
  final ValueChanged<LeaderboardPeriod> onChanged;

  const _PeriodSelector({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: LeaderboardPeriod.values.map((period) {
        final isActive = period == selected;
        return Padding(
          padding: const EdgeInsets.only(right: 20),
          child: GestureDetector(
            onTap: () => onChanged(period),
            behavior: HitTestBehavior.opaque,
            child: Column(
              children: [
                Text(
                  period.label.toUpperCase(),
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                    color: isActive
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: isActive ? 16 : 0,
                  height: 2,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Criteria Selector — Segmented Pill for Distance / Score / XP / Speed
// ─────────────────────────────────────────────────────────────────────────────

class _CriteriaSelector extends StatelessWidget {
  final RankingCriteria selected;
  final ValueChanged<RankingCriteria> onChanged;
  final bool isPremium;
  final UnitState unit;
  final VoidCallback? onToggleUnit;

  const _CriteriaSelector({
    required this.selected,
    required this.onChanged,
    required this.isPremium,
    required this.unit,
    this.onToggleUnit,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E1E28)),
      ),
      child: Row(
        children: [
          _buildItem(
            context: context,
            criteria: RankingCriteria.totalDistance,
            title: unit.isMetric ? 'KM RANK' : 'MILES RANK',
            icon: Icons.alt_route_rounded,
            showUnitToggleHint: true,
          ),
          _buildItem(
            context: context,
            criteria: RankingCriteria.topSpeed,
            title: 'SPEED RANK',
            icon: Icons.speed_rounded,
            isEliteLocked: !isPremium,
          ),
        ],
      ),
    );
  }

  Widget _buildItem({
    required BuildContext context,
    required RankingCriteria criteria,
    required String title,
    required IconData icon,
    bool isEliteLocked = false,
    bool showUnitToggleHint = false,
  }) {
    final isActive = criteria == selected;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (isActive &&
              criteria == RankingCriteria.totalDistance &&
              onToggleUnit != null) {
            // Tapping active distance tab toggles KM <-> Miles!
            onToggleUnit!();
            return;
          }
          onChanged(criteria);
        },
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: isActive ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 12,
                    color: isActive ? Colors.black : Colors.white54,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    title,
                    style: TextStyle(
                      color: isActive ? Colors.black : Colors.white54,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                    ),
                  ),
                  if (showUnitToggleHint && isActive) ...[
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.swap_horiz_rounded,
                      size: 11,
                      color: Colors.black54,
                    ),
                  ],
                  // Locked Pro criterion uses the same neutral visual language.
                  if (isEliteLocked) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: isActive
                            ? Colors.black.withValues(alpha: 0.12)
                            : const Color(0xFF2C2C2E),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: isActive ? Colors.black26 : Colors.white24,
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            size: 7,
                            color: Colors.white70,
                          ),
                          SizedBox(width: 2),
                          Text(
                            'PRO',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 7,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Leaderboard Body — main scrollable list with podium
// =============================================================================

class _LeaderboardBody extends StatelessWidget {
  final List<LeaderboardEntry> entries;
  final RankingCriteria criteria;

  const _LeaderboardBody({required this.entries, required this.criteria});

  @override
  Widget build(BuildContext context) {
    final rankedEntries = entries.where((entry) => entry.rank > 0).toList();
    final currentUser = entries
        .where((entry) => entry.isCurrentUser)
        .firstOrNull;
    final topThree = rankedEntries.length >= 3
        ? rankedEntries.sublist(0, 3)
        : <LeaderboardEntry>[];
    final rest = rankedEntries.length > 3
        ? rankedEntries.sublist(3)
        : rankedEntries.length < 3
        ? rankedEntries
        : <LeaderboardEntry>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 16),
      children: [
        // ── Podium top 3 ──
        if (topThree.length >= 3) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _Podium(entries: topThree, criteria: criteria),
          ),
          const SizedBox(height: 16),
        ],

        // ── Your rank sticky card ──
        if (currentUser != null &&
            (currentUser.rank == 0 || currentUser.rank > 3)) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _YourRankCard(entry: currentUser, criteria: criteria),
          ),
          const SizedBox(height: 8),
        ],

        if (rankedEntries.isEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 32, 32, 20),
            child: Column(
              children: [
                Icon(
                  criteria == RankingCriteria.topSpeed
                      ? Icons.speed_rounded
                      : Icons.route_rounded,
                  size: 30,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
                const SizedBox(height: 12),
                const Text(
                  'No qualifying drives yet',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Complete a recorded drive to enter this ranking.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],

        // ── Rest of list ──
        ...rest.map(
          (entry) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 3),
            child: _RankRow(entry: entry, criteria: criteria),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Podium — 3 arc gauges side by side
// ─────────────────────────────────────────────────────────────────────────────

class _Podium extends StatelessWidget {
  final List<LeaderboardEntry> entries;
  final RankingCriteria criteria;

  const _Podium({required this.entries, required this.criteria});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 300,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // 2nd place
          Expanded(
            child: _PodiumSlot(
              entry: entries[1],
              criteria: criteria,
              rank: 2,
              height: 230,
            ),
          ),
          const SizedBox(width: 6),
          // 1st place
          Expanded(
            child: _PodiumSlot(
              entry: entries[0],
              criteria: criteria,
              rank: 1,
              height: 300,
            ),
          ),
          const SizedBox(width: 6),
          // 3rd place
          Expanded(
            child: _PodiumSlot(
              entry: entries[2],
              criteria: criteria,
              rank: 3,
              height: 210,
            ),
          ),
        ],
      ),
    );
  }
}

class _PodiumSlot extends ConsumerWidget {
  final LeaderboardEntry entry;
  final RankingCriteria criteria;
  final int rank;
  final double height;

  const _PodiumSlot({
    required this.entry,
    required this.criteria,
    required this.rank,
    required this.height,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final isFirst = rank == 1;
    final gaugeSize = isFirst ? 80.0 : 64.0;
    final metricValue = entry.valueFor(criteria);
    final progress = switch (criteria) {
      RankingCriteria.driverScore => metricValue / 100,
      RankingCriteria.totalDistance => metricValue / 1000,
      RankingCriteria.challengePoints => metricValue / 1000,
      RankingCriteria.topSpeed => metricValue / 280,
    };

    return SizedBox(
      height: height,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // Rank number & Metallic Trophy Medal
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                rank == 1
                    ? Icons.emoji_events_rounded
                    : Icons.military_tech_rounded,
                color: rank == 1
                    ? const Color(0xFFFFD166)
                    : (rank == 2
                          ? const Color(0xFFE0E0E0)
                          : const Color(0xFFCD7F32)),
                size: isFirst ? 16 : 13,
              ),
              const SizedBox(width: 3),
              Text(
                '#$rank',
                style: TextStyle(
                  fontSize: isFirst ? 13 : 10.5,
                  fontWeight: FontWeight.w900,
                  color: rank == 1
                      ? const Color(0xFFFFD166)
                      : (rank == 2
                            ? const Color(0xFFE0E0E0)
                            : const Color(0xFFCD7F32)),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Ranked avatar
          RankedAvatar(
            avatarId: entry.avatarId,
            size: isFirst ? 48 : 36,
            xp: entry.xp,
            isPro: entry.isPro,
          ),
          const SizedBox(height: 6),

          // Arc gauge with score / distance / xp
          SizedBox(
            width: gaugeSize,
            height: gaugeSize,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (context, progress, _) {
                final displayVal = switch (criteria) {
                  RankingCriteria.driverScore =>
                    entry.driverScore.toInt().toString(),
                  RankingCriteria.totalDistance =>
                    unit.distance(entry.totalDistanceKm).toStringAsFixed(0),
                  RankingCriteria.challengePoints =>
                    entry.challengePoints.toString(),
                  RankingCriteria.topSpeed =>
                    unit.speed(entry.maxSpeedKmh).toStringAsFixed(0),
                };
                return CustomPaint(
                  painter: _MiniArcPainter(
                    progress: progress,
                    isFirst: isFirst,
                  ),
                  child: Center(
                    child: Text(
                      displayVal,
                      style: TextStyle(
                        fontSize: isFirst
                            ? (displayVal.length > 3 ? 16 : 22)
                            : (displayVal.length > 3 ? 12 : 17),
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 8),

          // Name
          Text(
            entry.displayName,
            style: TextStyle(
              fontSize: isFirst ? 12 : 10,
              fontWeight: FontWeight.w700,
              color: entry.isCurrentUser
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.6),
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),

          const SizedBox(height: 3),

          // Value
          Text(
            criteria.valueLabel(entry, unit),
            style: TextStyle(
              fontSize: isFirst ? 11 : 9,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: -0.3,
              color: Colors.white.withValues(alpha: 0.35),
            ),
          ),

          const SizedBox(height: 8),

          // Podium bar
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: isFirst
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.15),
                    width: isFirst ? 2 : 1,
                  ),
                  left: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                  right: BorderSide(
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
                color: Colors.white.withValues(alpha: isFirst ? 0.04 : 0.02),
              ),
              child: Center(
                child: Text(
                  '#$rank',
                  style: TextStyle(
                    fontSize: isFirst ? 20 : 16,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    color: Colors.white.withValues(alpha: 0.08),
                    letterSpacing: -1,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Mini Arc Painter (for podium gauges) ─────────────────

class _MiniArcPainter extends CustomPainter {
  final double progress;
  final bool isFirst;

  _MiniArcPainter({required this.progress, required this.isFirst});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;

    const startAngle = math.pi * (150 / 180);
    const sweepFull = math.pi * (240 / 180);

    // Background track
    final bgPaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepFull,
      false,
      bgPaint,
    );

    // Active arc
    if (progress > 0) {
      final activePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = isFirst ? 3.0 : 2.0
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepFull * progress,
        false,
        activePaint,
      );

      if (isFirst) {
        // Glow for 1st place
        final glowPaint = Paint()
          ..color = Colors.white.withValues(alpha: 0.2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8.0
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          startAngle,
          sweepFull * progress,
          false,
          glowPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MiniArcPainter old) => old.progress != progress;
}

// ─────────────────────────────────────────────────────────────────────────────
// Your Rank Card
// ─────────────────────────────────────────────────────────────────────────────

class _YourRankCard extends ConsumerWidget {
  final LeaderboardEntry entry;
  final RankingCriteria criteria;

  const _YourRankCard({required this.entry, required this.criteria});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        border: Border.all(color: const Color(0xFF333333)),
      ),
      child: Row(
        children: [
          // Rank
          SizedBox(
            width: 36,
            child: Text(
              entry.rank > 0 ? '#${entry.rank}' : '—',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                color: Colors.white,
                letterSpacing: -0.5,
              ),
            ),
          ),

          // Avatar
          RankedAvatar(
            avatarId: entry.avatarId,
            size: 36,
            xp: entry.xp,
            isPro: entry.isPro,
          ),
          const SizedBox(width: 12),

          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.rank > 0 ? 'YOU' : 'YOU · UNRANKED',
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  entry.displayName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),

          // Score
          Text(
            criteria.valueLabel(entry, unit),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Rank Row — minimal list item
// ─────────────────────────────────────────────────────────────────────────────

class _RankRow extends ConsumerWidget {
  final LeaderboardEntry entry;
  final RankingCriteria criteria;

  const _RankRow({required this.entry, required this.criteria});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final isUser = entry.isCurrentUser;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: 0.04)),
        ),
        color: isUser ? Colors.white.withValues(alpha: 0.03) : null,
      ),
      child: Row(
        children: [
          // Rank number
          SizedBox(
            width: 36,
            child: Text(
              '${entry.rank}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                fontStyle: FontStyle.italic,
                color: isUser
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.25),
                letterSpacing: -0.5,
              ),
            ),
          ),

          // Avatar
          RankedAvatar(
            avatarId: entry.avatarId,
            size: 32,
            xp: entry.xp,
            isPro: entry.isPro,
          ),
          const SizedBox(width: 10),

          // Name + city
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.displayName,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isUser
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.6),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (entry.city != null && entry.city!.isNotEmpty)
                  Text(
                    entry.city!,
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
              ],
            ),
          ),

          // Score
          Text(
            criteria.valueLabel(entry, unit),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              color: isUser
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.5),
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}

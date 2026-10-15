import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_recap_models.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'providers/drive_together_recap_provider.dart';
import 'widgets/drive_together_share_sheet.dart';

/// Factual, social, non-competitive summary of a completed Drive Together session.
class DriveTogetherRecapScreen extends ConsumerWidget {
  final String sessionId;

  const DriveTogetherRecapScreen({super.key, required this.sessionId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recapAsync = ref.watch(driveTogetherRecapProvider(sessionId));
    final unit = ref.watch(unitProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF090A0D),
      body: SafeArea(
        child: recapAsync.when(
          loading: () => const Center(
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2,
            ),
          ),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Colors.white54,
                    size: 36,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Unable to load Drive Together recap.',
                    style: TextStyle(color: Colors.white70, fontSize: 15),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () =>
                        ref.invalidate(driveTogetherRecapProvider(sessionId)),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (recap) {
            if (recap == null) {
              return const Center(
                child: Text(
                  'Session not found.',
                  style: TextStyle(color: Colors.white54, fontSize: 15),
                ),
              );
            }

            String? currentUid;
            try {
              currentUid = ref.read(driveTogetherRepositoryProvider).currentUid;
            } catch (_) {}

            return Column(
              children: [
                _Header(
                  onBack: () => Navigator.of(context).pop(),
                  onShare: () =>
                      DriveTogetherShareSheet.show(context, recap: recap),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SessionTitle(recap: recap),
                        const SizedBox(height: 20),
                        _SummaryStatsCard(recap: recap, unit: unit),
                        const SizedBox(height: 24),
                        _ParticipantsSection(
                          recap: recap,
                          currentUid: currentUid,
                          unit: unit,
                        ),
                        if (recap.highlights.isNotEmpty) ...[
                          const SizedBox(height: 24),
                          _HighlightsSection(recap: recap),
                        ],
                        const SizedBox(height: 28),
                        _BottomActions(
                          recap: recap,
                          currentUid: currentUid,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onShare;

  const _Header({required this.onBack, required this.onShare});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: onBack,
          ),
          IconButton(
            icon: const Icon(
              Icons.share_outlined,
              color: Colors.white,
              size: 22,
            ),
            onPressed: onShare,
          ),
        ],
      ),
    );
  }
}

class _SessionTitle extends StatelessWidget {
  final DriveTogetherRecap recap;

  const _SessionTitle({required this.recap});

  @override
  Widget build(BuildContext context) {
    final session = recap.session;
    final destination = session.destination;
    final date = session.startedAt ?? session.createdAt ?? DateTime.now();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF1E212B),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF2E3342)),
              ),
              child: const Text(
                'DRIVE TOGETHER',
                style: TextStyle(
                  color: Color(0xFFE5A93C),
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF1A2E20),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'COMPLETED',
                style: TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          destination != null ? destination.name : 'Convoy Drive',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          DateFormat('EEEE, MMMM d • h:mm a').format(date),
          style: const TextStyle(
            color: Color(0xFF8E8E93),
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _SummaryStatsCard extends StatelessWidget {
  final DriveTogetherRecap recap;
  final UnitState unit;

  const _SummaryStatsCard({required this.recap, required this.unit});

  @override
  Widget build(BuildContext context) {
    final totalDistance = recap.totalGroupDistanceKm;
    final longestDuration = recap.longestDuration;
    final driversCount = recap.results.length;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF13151C),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF222634)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _StatColumn(
              label: 'GROUP DISTANCE',
              value: unit.formatDistanceValue(totalDistance),
              unit: unit.distanceLabelLower,
            ),
          ),
          Container(width: 1, height: 40, color: const Color(0xFF262A38)),
          Expanded(
            child: _StatColumn(
              label: 'DURATION',
              value: _durationValue(longestDuration),
              unit: _durationUnit(longestDuration),
            ),
          ),
          Container(width: 1, height: 40, color: const Color(0xFF262A38)),
          Expanded(
            child: _StatColumn(
              label: 'DRIVERS',
              value: '$driversCount',
              unit: 'convoy',
            ),
          ),
        ],
      ),
    );
  }

  String _durationValue(Duration d) {
    if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}';
    return '${d.inMinutes}';
  }

  String _durationUnit(Duration d) {
    if (d.inHours > 0) return 'm';
    return 'min';
  }
}

class _StatColumn extends StatelessWidget {
  final String label;
  final String value;
  final String unit;

  const _StatColumn({
    required this.label,
    required this.value,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8E8E93),
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 3),
            Text(
              unit,
              style: const TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ParticipantsSection extends StatelessWidget {
  final DriveTogetherRecap recap;
  final String? currentUid;
  final UnitState unit;

  const _ParticipantsSection({
    required this.recap,
    required this.currentUid,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'PARTICIPANTS',
          style: TextStyle(
            color: Color(0xFF8E8E93),
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        for (final result in recap.results) ...[
          _ParticipantCard(
            result: result,
            isMe: result.userId == currentUid,
            unit: unit,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ParticipantCard extends StatelessWidget {
  final DriveTogetherParticipantResult result;
  final bool isMe;
  final UnitState unit;

  const _ParticipantCard({
    required this.result,
    required this.isMe,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    final score = result.driverIndex?.round();
    final initial = result.displayName.isNotEmpty
        ? result.displayName[0].toUpperCase()
        : 'D';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF13151C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isMe ? const Color(0xFF38BDF8).withValues(alpha: 0.3) : const Color(0xFF222634),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: const Color(0xFF262A38),
            child: Text(
              initial,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        result.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF38BDF8).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'YOU',
                          style: TextStyle(
                            color: Color(0xFF38BDF8),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  result.hasValidTrip
                      ? '${unit.formatDistance(result.distanceKm)}  •  ${result.duration.inMinutes} min'
                      : (result.isArrived ? 'Arrived at destination' : 'Completed drive'),
                  style: const TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (score != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF1E2433),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF38BDF8), width: 1),
              ),
              child: Column(
                children: [
                  Text(
                    '$score',
                    style: const TextStyle(
                      color: Color(0xFF38BDF8),
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Text(
                    'INDEX',
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF1A2E20),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '✓ Done',
                style: TextStyle(
                  color: Color(0xFF34D399),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HighlightsSection extends StatelessWidget {
  final DriveTogetherRecap recap;

  const _HighlightsSection({required this.recap});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'DRIVE HIGHLIGHTS',
          style: TextStyle(
            color: Color(0xFF8E8E93),
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        for (final highlight in recap.highlights) ...[
          _HighlightCard(highlight: highlight),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _HighlightCard extends StatelessWidget {
  final DriveTogetherHighlight highlight;

  const _HighlightCard({required this.highlight});

  @override
  Widget build(BuildContext context) {
    IconData icon;
    switch (highlight.type) {
      case DriveTogetherHighlightType.bestDriverIndex:
        icon = Icons.verified_user_rounded;
      case DriveTogetherHighlightType.smoothestDrive:
        icon = Icons.auto_graph_rounded;
      case DriveTogetherHighlightType.fewestHardBrakes:
        icon = Icons.speed_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF13151C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF222634)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF272115),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              icon,
              color: const Color(0xFFE5A93C),
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      highlight.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      highlight.metricValueLabel,
                      style: const TextStyle(
                        color: Color(0xFFE5A93C),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${highlight.formattedWinners} ${highlight.isTie ? "(Tie)" : ""}',
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  highlight.description,
                  style: const TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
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

class _BottomActions extends StatelessWidget {
  final DriveTogetherRecap recap;
  final String? currentUid;

  const _BottomActions({required this.recap, required this.currentUid});

  @override
  Widget build(BuildContext context) {
    DriveTogetherParticipantResult? myResult;
    for (final r in recap.results) {
      if (r.userId == currentUid) {
        myResult = r;
        break;
      }
    }

    final hasMyTrip = myResult != null && myResult.tripId != null;

    return Column(
      children: [
        if (hasMyTrip) ...[
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton.icon(
              onPressed: () {
                context.push(
                  '${AppRoutes.tripRecap}/${myResult!.tripId}',
                );
              },
              icon: const Icon(Icons.analytics_outlined, size: 18),
              label: const Text('View My Personal Trip'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
                backgroundColor: const Color(0xFF13151C),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            onPressed: () {
              DriveTogetherShareSheet.show(context, recap: recap);
            },
            icon: const Icon(Icons.share_rounded, size: 18),
            label: const Text('Share Group Drive'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }
}

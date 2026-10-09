import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/driver_battle.dart';
import 'package:trip_pulse_ai/services/share_card_generator/share_card_generator.dart';

class BattleResultScreen extends ConsumerStatefulWidget {
  final DriverBattle battle;

  const BattleResultScreen({super.key, required this.battle});

  @override
  ConsumerState<BattleResultScreen> createState() => _BattleResultScreenState();
}

class _BattleResultScreenState extends ConsumerState<BattleResultScreen> {
  final GlobalKey _cardKey = GlobalKey();
  bool _isSharing = false;

  Future<void> _shareBattleCard() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final code = widget.battle.code;
      await ShareCardGenerator.captureAndShare(
        repaintKey: _cardKey,
        shareText:
            '1v1 Driver Battle on TripRank AI! Room Code: $code ⚔️🚗 Can you beat our score?',
      );
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(unitProvider);
    final b = widget.battle;
    final creator = b.creator;
    final opponent = b.opponent;
    final isCompleted = b.isCompleted;
    final winnerId = b.winnerId;

    final creatorIsWinner = isCompleted && winnerId == creator.userId;
    final opponentIsWinner =
        isCompleted && opponent != null && winnerId == opponent.userId;
    final isTie = isCompleted && winnerId == null;

    return Scaffold(
      backgroundColor: const Color(0xFF08080C),
      body: SafeArea(
        child: Column(
          children: [
            // ── Top Header Bar ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF101016),
                        border: Border.all(color: const Color(0xFF22222E)),
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: Colors.white70,
                        size: 19,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MATCH TELEMETRY',
                          style: TextStyle(
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.5,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'BATTLE #${b.code}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: _shareBattleCard,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF101016),
                        border: Border.all(color: const Color(0xFF22222E)),
                      ),
                      child: _isSharing
                          ? const Center(
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                            )
                          : const Icon(
                              Icons.share_rounded,
                              color: Colors.white70,
                              size: 17,
                            ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Scrollable Match Body ──
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Column(
                  children: [
                    // ── The Capture Card (RepaintBoundary for 9:16 export) ──
                    RepaintBoundary(
                      key: _cardKey,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFF101016),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isCompleted
                                ? (creatorIsWinner || opponentIsWinner
                                      ? Colors.white.withValues(alpha: 0.25)
                                      : const Color(0xFF1E1E2A))
                                : const Color(0xFF1E1E2A),
                          ),
                        ),
                        child: Column(
                          children: [
                            // Brand / Code Header
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.sports_motorsports_rounded,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'TRIPRANK BATTLE',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF161622),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: const Color(0xFF262638),
                                    ),
                                  ),
                                  child: Text(
                                    'CODE: ${b.code}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),

                            // ── Split Avatars & Versus ──
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Left Participant (Creator)
                                Expanded(
                                  child: _buildParticipantHeader(
                                    name: creator.displayName,
                                    score: creator.driverScore,
                                    grade: creator.grade,
                                    isWinner: creatorIsWinner,
                                  ),
                                ),

                                // Center VS icon
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xFF161622),
                                    border: Border.all(
                                      color: const Color(0xFF262638),
                                    ),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      'VS',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  ),
                                ),

                                // Right Participant (Opponent)
                                Expanded(
                                  child: opponent != null
                                      ? _buildParticipantHeader(
                                          name: opponent.displayName,
                                          score: opponent.driverScore,
                                          grade: opponent.grade,
                                          isWinner: opponentIsWinner,
                                        )
                                      : _buildWaitingParticipant(),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),

                            // ── Status Banner (Winner / Waiting) ──
                            if (isCompleted)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 11,
                                  horizontal: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF161622),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFF28283C),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    Text(
                                      isTie
                                          ? '🤝 TIED MATCH'
                                          : '👑 ${creatorIsWinner ? creator.displayName : opponent!.displayName} WINS',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isTie
                                          ? 'Equal driver score & smoothness.'
                                          : '+${((creatorIsWinner ? creator.driverScore - opponent!.driverScore : opponent!.driverScore - creator.driverScore)).abs().toStringAsFixed(1)} Score Margin',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF14141E),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: const Color(0xFF222232),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.sensors_rounded,
                                      color: Colors.white70,
                                      size: 15,
                                    ),
                                    SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Share code to complete battle',
                                        style: TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 20),

                            // ── Telemetry Metric Comparisons ──
                            _buildMetricComparison(
                              title: 'Driver Score',
                              valA: creator.driverScore.toStringAsFixed(0),
                              valB:
                                  opponent?.driverScore.toStringAsFixed(0) ??
                                  '-',
                              valANum: creator.driverScore,
                              valBNum: opponent?.driverScore ?? 0,
                              maxVal: 100,
                              higherIsBetter: true,
                            ),
                            const SizedBox(height: 14),
                            _buildMetricComparison(
                              title: 'Smoothness',
                              valA: '${creator.smoothness.toStringAsFixed(0)}%',
                              valB: opponent != null
                                  ? '${opponent.smoothness.toStringAsFixed(0)}%'
                                  : '-',
                              valANum: creator.smoothness,
                              valBNum: opponent?.smoothness ?? 0,
                              maxVal: 100,
                              higherIsBetter: true,
                            ),
                            const SizedBox(height: 14),
                            _buildMetricComparison(
                              title: 'Top Speed',
                              valA: unit.formatSpeed(creator.topSpeedKmh),
                              valB: opponent != null
                                  ? unit.formatSpeed(opponent.topSpeedKmh)
                                  : '-',
                              valANum: unit.speed(creator.topSpeedKmh),
                              valBNum: opponent != null
                                  ? unit.speed(opponent.topSpeedKmh)
                                  : 0,
                              maxVal: unit.isMetric ? 200 : 125,
                              higherIsBetter: true,
                            ),
                            const SizedBox(height: 14),
                            _buildMetricComparison(
                              title: 'Harsh Brakes',
                              valA: '${creator.harshBrakingCount}',
                              valB: opponent != null
                                  ? '${opponent.harshBrakingCount}'
                                  : '-',
                              valANum: creator.harshBrakingCount.toDouble(),
                              valBNum:
                                  opponent?.harshBrakingCount.toDouble() ?? 0,
                              maxVal: 10,
                              higherIsBetter: false,
                            ),
                            const SizedBox(height: 18),

                            // Watermark
                            const Text(
                              'Track your drives with TripRank AI',
                              style: TextStyle(
                                color: Colors.white24,
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Primary Action Buttons (Clean Black & White) ──
                    ElevatedButton.icon(
                      onPressed: _shareBattleCard,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.share_rounded, size: 17),
                      label: const Text(
                        'SHARE BATTLE STORY',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () => context.pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        backgroundColor: const Color(0xFF101016),
                        side: const BorderSide(color: Color(0xFF222230)),
                        minimumSize: const Size(double.infinity, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text(
                        'Back to Battles',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildParticipantHeader({
    required String name,
    required double score,
    required String grade,
    required bool isWinner,
  }) {
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF161622),
                border: Border.all(
                  color: isWinner ? Colors.white : const Color(0xFF2C2C3E),
                  width: isWinner ? 1.5 : 1.0,
                ),
              ),
              child: const Icon(
                Icons.person_rounded,
                size: 26,
                color: Colors.white70,
              ),
            ),
            if (isWinner)
              const Positioned(
                top: -8,
                right: 0,
                child: Icon(
                  Icons.emoji_events_rounded,
                  color: Color(0xFFFFD166),
                  size: 18,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          name,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              score.toStringAsFixed(0),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFF1C1C28),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF2C2C3E)),
              ),
              child: Text(
                grade,
                style: const TextStyle(
                  fontSize: 9.5,
                  color: Colors.white70,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWaitingParticipant() {
    return Column(
      children: [
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF14141E),
            border: Border.all(color: const Color(0xFF242436)),
          ),
          child: Icon(
            Icons.person_add_rounded,
            size: 22,
            color: Colors.white.withValues(alpha: 0.3),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Waiting...',
          style: TextStyle(
            color: Colors.white38,
            fontSize: 12,
            fontStyle: FontStyle.italic,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          '--/100',
          style: TextStyle(
            color: Colors.white24,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricComparison({
    required String title,
    required String valA,
    required String valB,
    required double valANum,
    required double valBNum,
    required double maxVal,
    required bool higherIsBetter,
  }) {
    final aWins = higherIsBetter
        ? valANum > valBNum
        : (valBNum > 0 && valANum < valBNum);
    final bWins = higherIsBetter
        ? valBNum > valANum
        : (valANum > 0 && valBNum < valANum);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              valA,
              style: TextStyle(
                color: aWins ? Colors.white : Colors.white60,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              title.toUpperCase(),
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
            Text(
              valB,
              style: TextStyle(
                color: bWins ? Colors.white : Colors.white60,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            // Left Bar
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(3),
                  bottomLeft: Radius.circular(3),
                ),
                child: LinearProgressIndicator(
                  value: (valANum / maxVal).clamp(0.04, 1.0),
                  backgroundColor: const Color(0xFF161622),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    aWins ? Colors.white : const Color(0xFF38384C),
                  ),
                  minHeight: 4,
                ),
              ),
            ),
            const SizedBox(width: 4),
            // Right Bar
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(3),
                  bottomRight: Radius.circular(3),
                ),
                child: LinearProgressIndicator(
                  value: (valBNum / maxVal).clamp(0.04, 1.0),
                  backgroundColor: const Color(0xFF161622),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    bWins ? Colors.white : const Color(0xFF38384C),
                  ),
                  minHeight: 4,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/driver_battle.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';

class BattleCard extends StatelessWidget {
  final DriverBattle battle;
  final String currentUid;
  final VoidCallback onTap;

  const BattleCard({
    super.key,
    required this.battle,
    required this.currentUid,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isCompleted = battle.isCompleted;
    final isUserCreator = battle.creator.userId == currentUid;
    final userParticipant = isUserCreator ? battle.creator : battle.opponent;
    final otherParticipant = isUserCreator ? battle.opponent : battle.creator;
    final isWinner = battle.isWinner(currentUid);
    final isTie = battle.isTie;
    final isWaiting = battle.status == BattleStatus.waiting;

    final dateStr = DateFormat('MMM d, h:mm a').format(battle.createdAt);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isCompleted
              ? (isWinner
                    ? Colors.white.withValues(alpha: 0.3)
                    : const Color(0xFF1E1E28))
              : const Color(0xFF262638),
          width: 1.0,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: Colors.white.withValues(alpha: 0.05),
          highlightColor: Colors.white.withValues(alpha: 0.02),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Top Status Row ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Status Badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isCompleted
                            ? (isWinner
                                  ? const Color(0xFF1E1E2C)
                                  : (isTie
                                        ? const Color(0xFF181822)
                                        : const Color(0xFF1C1418)))
                            : const Color(0xFF161622),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isCompleted
                              ? (isWinner
                                    ? Colors.white24
                                    : (isTie
                                          ? const Color(0xFF2E2E3E)
                                          : const Color(0xFF3E2228)))
                              : const Color(0xFF2A2A3E),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isCompleted
                                ? (isWinner
                                      ? Icons.emoji_events_rounded
                                      : (isTie
                                            ? Icons.handshake_rounded
                                            : Icons.close_rounded))
                                : Icons.sensors_rounded,
                            size: 12,
                            color: isCompleted
                                ? (isWinner
                                      ? const Color(0xFFFFD166)
                                      : (isTie
                                            ? Colors.white70
                                            : const Color(0xFFFF7B7B)))
                                : Colors.white70,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isCompleted
                                ? (isWinner
                                      ? 'VICTORY'
                                      : (isTie ? 'TIED MATCH' : 'DEFEAT'))
                                : 'WAITING FOR OPPONENT',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.6,
                              color: isCompleted
                                  ? (isWinner
                                        ? Colors.white
                                        : (isTie
                                              ? Colors.white70
                                              : const Color(0xFFFF7B7B)))
                                  : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Room Code Chip
                    GestureDetector(
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: battle.code));
                        showAppToast(
                          context,
                          message: 'Room code copied to clipboard!',
                          icon: Icons.check_circle_outline_rounded,
                          iconColor: Colors.white,
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0C0C12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF222230)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              battle.code,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.copy_rounded,
                              color: Colors.white38,
                              size: 11,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Versus Avatars & Scores ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // You / Creator
                    Expanded(
                      child: _buildDriverBlock(
                        name: userParticipant?.displayName ?? 'You',
                        score: userParticipant?.driverScore,
                        grade: userParticipant?.grade ?? 'B',
                        smoothness: userParticipant?.smoothness,
                        isWinner: isCompleted && isWinner,
                        isLeft: true,
                      ),
                    ),

                    // Center VS Badge
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF161622),
                          border: Border.all(color: const Color(0xFF262638)),
                        ),
                        child: const Center(
                          child: Text(
                            'VS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: Colors.white70,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Opponent
                    Expanded(
                      child: _buildDriverBlock(
                        name:
                            otherParticipant?.displayName ??
                            (isWaiting ? 'Opponent' : 'Driver'),
                        score: otherParticipant?.driverScore,
                        grade: otherParticipant?.grade,
                        smoothness: otherParticipant?.smoothness,
                        isWinner: isCompleted && !isWinner && !isTie,
                        isLeft: false,
                        isPending: isWaiting,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                const Divider(color: Color(0xFF1A1A26), height: 1),
                const SizedBox(height: 8),

                // ── Footer Date & Action Prompt ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      dateStr,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Colors.white38,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isCompleted
                              ? 'View Full Telemetry'
                              : 'Share Battle Code',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 9,
                          color: Colors.white70,
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDriverBlock({
    required String name,
    required double? score,
    required String? grade,
    required double? smoothness,
    required bool isWinner,
    required bool isLeft,
    bool isPending = false,
  }) {
    return Column(
      crossAxisAlignment: isLeft
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        // Name + Trophy Icon
        Row(
          mainAxisAlignment: isLeft
              ? MainAxisAlignment.start
              : MainAxisAlignment.end,
          children: [
            if (!isLeft && isWinner)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.emoji_events_rounded,
                  size: 14,
                  color: Color(0xFFFFD166),
                ),
              ),
            Flexible(
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: isPending ? Colors.white38 : Colors.white,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isLeft && isWinner)
              const Padding(
                padding: EdgeInsets.only(left: 4),
                child: Icon(
                  Icons.emoji_events_rounded,
                  size: 14,
                  color: Color(0xFFFFD166),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),

        // Score display
        if (score != null && !isPending) ...[
          Row(
            mainAxisAlignment: isLeft
                ? MainAxisAlignment.start
                : MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                score.toStringAsFixed(0),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 2),
              const Text(
                ' pts',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.white38,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (grade != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1E2C),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFF2C2C3E)),
                  ),
                  child: Text(
                    grade,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (smoothness != null) ...[
            const SizedBox(height: 1),
            Text(
              '${smoothness.toStringAsFixed(0)}% smooth',
              style: const TextStyle(fontSize: 10, color: Colors.white38),
            ),
          ],
        ] else ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF161622),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF262638)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 9,
                  height: 9,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.5,
                    color: Colors.white70,
                  ),
                ),
                SizedBox(width: 5),
                Text(
                  'Waiting...',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Colors.white54,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

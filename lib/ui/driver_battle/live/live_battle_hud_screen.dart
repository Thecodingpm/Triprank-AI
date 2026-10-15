import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/features/driver_battle/viewmodel/live_battle_viewmodel.dart';
import 'package:trip_pulse_ai/features/speedometer/viewmodel/speedometer_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/share_card_generator/share_card_generator.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/ui/driver_battle/widgets/live_delta_bar.dart';
import 'package:trip_pulse_ai/ui/driver_battle/live/widgets/matchup_countdown_overlay.dart';

class LiveBattleHudScreen extends ConsumerStatefulWidget {
  const LiveBattleHudScreen({super.key});

  @override
  ConsumerState<LiveBattleHudScreen> createState() =>
      _LiveBattleHudScreenState();
}

class _LiveBattleHudScreenState extends ConsumerState<LiveBattleHudScreen> {
  final GlobalKey _cardKey = GlobalKey();
  Timer? _telemetryStreamTimer;
  double _distanceSimulated = 0.0;
  bool _isSharing = false;

  @override
  void initState() {
    super.initState();
    // Start streaming telemetry packets every 1 second
    _telemetryStreamTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _sendLiveTelemetry();
    });
  }

  @override
  void dispose() {
    _telemetryStreamTimer?.cancel();
    super.dispose();
  }

  void _sendLiveTelemetry() {
    final liveState = ref.read(liveBattleViewModelProvider);
    if (!liveState.isRacing) return;

    final speedState = ref.read(speedometerProvider);
    final recState = ref.read(tripRecordingProvider);

    final speed = speedState.currentSpeedKmh;
    // Calculate distance traveled in meters based on real velocity
    if (speed > 0) {
      _distanceSimulated += (speed * 1000 / 3600);
    }
    final distanceMeters = recState.totalDistanceKm > 0
        ? recState.totalDistanceKm * 1000
        : _distanceSimulated;

    ref
        .read(liveBattleViewModelProvider.notifier)
        .sendTelemetry(
          speedKmh: speed,
          distanceMeters: distanceMeters,
          score: (recState.liveAnalytics?.overallScore ?? 95).toDouble(),
        );
  }

  Future<void> _shareResult(String code) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await ShareCardGenerator.captureAndShare(
        repaintKey: _cardKey,
        shareText:
            'Live Sprint Battle completed on TripRank AI! Room #$code 🏎️💨 Can you beat my time?',
      );
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveState = ref.watch(liveBattleViewModelProvider);
    final speedState = ref.watch(speedometerProvider);
    final unit = ref.watch(unitProvider);
    final userProfile = ref.watch(userProfileServiceProvider);
    final session = liveState.session;
    final currentUid = userProfile.currentUserId ?? '';

    if (session == null) {
      return const Scaffold(
        backgroundColor: Color(0xFF08080C),
        body: Center(
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      );
    }

    final isHost = session.host.userId == currentUid;
    final myDriver = isHost ? session.host : session.opponent;
    final opponentDriver = isHost ? session.opponent : session.host;
    final isCompleted = session.isCompleted;
    final isWinner = session.isWinner(currentUid);

    final countdown = liveState.countdownRemaining;
    final myDistance = myDriver?.distanceMeters ?? 0.0;
    final targetDistance = session.targetDistanceMeters;
    final progress = targetDistance > 0
        ? (myDistance / targetDistance).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      backgroundColor: const Color(0xFF08080C),
      body: SafeArea(
        child: Stack(
          children: [
            // ── Main Live Cockpit HUD ──
            RepaintBoundary(
              key: _cardKey,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: Column(
                  children: [
                    // Header Bar
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF161622),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF28283C)),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.radio_button_checked_rounded,
                                color: Colors.white,
                                size: 12,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'LIVE RACE #${session.code}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => context.pop(),
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF101016),
                              border: Border.all(
                                color: const Color(0xFF22222E),
                              ),
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              color: Colors.white70,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),

                    // ── Large Speedometer Cockpit Dial (Tap to toggle MPH / KM/H) ──
                    GestureDetector(
                      onTap: () => ref.read(unitProvider.notifier).toggle(),
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        children: [
                          Text(
                            unit.formatSpeedValue(speedState.currentSpeedKmh),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 84,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              letterSpacing: -2.0,
                              height: 0.9,
                            ),
                          ),
                          Text(
                            unit.speedLabel,
                            style: const TextStyle(
                              color: Colors.white38,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 4.0,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── Live Delta Bar ──
                    LiveDeltaBar(
                      distanceLeadMeters: liveState.distanceLeadMeters,
                      mySpeed: myDriver?.currentSpeedKmh ?? 0,
                      opponentSpeed: opponentDriver?.currentSpeedKmh ?? 0,
                    ),
                    const SizedBox(height: 20),

                    // ── Dual-Lane Head-to-Head Ghost Track ──
                    if (targetDistance > 0) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF101016),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF222232)),
                        ),
                        child: Column(
                          children: [
                            // Top Lane: YOU
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'YOU',
                                    style: TextStyle(
                                      color: Colors.black,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: progress,
                                      minHeight: 8,
                                      backgroundColor: const Color(0xFF1C1C2A),
                                      valueColor:
                                          const AlwaysStoppedAnimation<Color>(
                                            Colors.white,
                                          ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${myDistance.toStringAsFixed(0)}m',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            // Bottom Lane: OPPONENT GHOST
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF181824),
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: const Color(0xFF28283A),
                                    ),
                                  ),
                                  child: Text(
                                    opponentDriver?.displayName.toUpperCase() ??
                                        'RIVAL',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: targetDistance > 0
                                          ? ((opponentDriver?.distanceMeters ??
                                                        0) /
                                                    targetDistance)
                                                .clamp(0.0, 1.0)
                                          : 0.0,
                                      minHeight: 8,
                                      backgroundColor: const Color(0xFF1C1C2A),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        liveState.distanceLeadMeters >= 0
                                            ? const Color(0xFF4A4A5E)
                                            : const Color(0xFFFF5252),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${(opponentDriver?.distanceMeters ?? 0).toStringAsFixed(0)}m',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            // Target Distance & Live Lead status
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'TARGET: ${targetDistance.toStringAsFixed(0)}M',
                                  style: const TextStyle(
                                    color: Colors.white38,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                Text(
                                  liveState.distanceLeadMeters >= 0
                                      ? '+${liveState.distanceLeadMeters.toStringAsFixed(0)}M AHEAD'
                                      : '${liveState.distanceLeadMeters.toStringAsFixed(0)}M BEHIND',
                                  style: TextStyle(
                                    color: liveState.distanceLeadMeters >= 0
                                        ? const Color(0xFF00E676)
                                        : const Color(0xFFFF5252),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],

                    const Spacer(),

                    // ── Manual Finish / Emergency Stop Button ──
                    if (!isCompleted)
                      OutlinedButton(
                        onPressed: () {
                          final liveState = ref.read(
                            liveBattleViewModelProvider,
                          );
                          final session = liveState.session;
                          final target = session?.targetDistanceMeters ?? 1000;
                          final isHost = session?.host.userId == currentUid;
                          final myDist =
                              (isHost
                                  ? session?.host.distanceMeters
                                  : session?.opponent?.distanceMeters) ??
                              _distanceSimulated;

                          if (myDist >= target * 0.95) {
                            ref
                                .read(liveBattleViewModelProvider.notifier)
                                .finishRace(15000);
                          } else {
                            ref
                                .read(liveBattleViewModelProvider.notifier)
                                .forfeitRace();
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white60,
                          side: const BorderSide(color: Color(0xFF222230)),
                          minimumSize: const Size(double.infinity, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'FORFEIT / STOP SPRINT',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── 1v1 Matchup Intro & 3-2-1 Synchronized Countdown Overlay ──
            if (countdown > 0)
              Positioned.fill(
                child: MatchupCountdownOverlay(
                  countdown: countdown,
                  myDriver: myDriver,
                  opponentDriver: opponentDriver,
                  targetDistanceMeters: targetDistance,
                ),
              ),

            // ── Instant Finish Celebration Overlay ──
            if (isCompleted)
              Container(
                color: Colors.black.withValues(alpha: 0.94),
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF161622),
                          border: Border.all(
                            color: isWinner
                                ? Colors.white
                                : const Color(0xFF2C2C3E),
                            width: 1.5,
                          ),
                        ),
                        child: Icon(
                          isWinner
                              ? Icons.emoji_events_rounded
                              : Icons.sports_motorsports_rounded,
                          color: isWinner
                              ? const Color(0xFFFFD166)
                              : Colors.white70,
                          size: 56,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        isWinner ? '👑 VICTORY' : 'MATCH COMPLETED',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isWinner
                            ? 'You crossed the target distance first!'
                            : 'Opponent crossed the target distance first.',
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 24),
                      // Rematch Button
                      ElevatedButton.icon(
                        onPressed: () {
                          ref
                              .read(liveBattleViewModelProvider.notifier)
                              .requestRematch();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF59E0B),
                          foregroundColor: Colors.black,
                          minimumSize: const Size(double.infinity, 48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.replay_rounded, size: 18),
                        label: const Text(
                          'REMATCH ⚡',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () => _shareResult(session.code),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFF282838)),
                          minimumSize: const Size(double.infinity, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: const Text(
                          'SHARE VICTORY STORY',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () => context.pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white60,
                          side: const BorderSide(color: Color(0xFF1E1E28)),
                          minimumSize: const Size(double.infinity, 42),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text(
                          'Back to Battles',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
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

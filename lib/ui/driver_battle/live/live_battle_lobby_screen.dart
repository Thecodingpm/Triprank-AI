import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/live_battle_session.dart';
import 'package:trip_pulse_ai/features/driver_battle/viewmodel/live_battle_viewmodel.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/driver_battle/live/live_battle_hud_screen.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';

class LiveBattleLobbyScreen extends ConsumerStatefulWidget {
  const LiveBattleLobbyScreen({super.key});

  @override
  ConsumerState<LiveBattleLobbyScreen> createState() =>
      _LiveBattleLobbyScreenState();
}

class _LiveBattleLobbyScreenState extends ConsumerState<LiveBattleLobbyScreen> {
  bool _hasNavigatedToHud = false;

  @override
  Widget build(BuildContext context) {
    final liveState = ref.watch(liveBattleViewModelProvider);
    final userProfile = ref.watch(userProfileServiceProvider);
    final session = liveState.session;
    final currentUid = userProfile.currentUserId ?? '';

    // Automatically transition into Cockpit HUD when countdown begins
    if (session != null &&
        (session.status == LiveBattleStatus.countdown ||
            session.status == LiveBattleStatus.active) &&
        !_hasNavigatedToHud) {
      _hasNavigatedToHud = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LiveBattleHudScreen()),
        );
      });
    }

    if (session == null) {
      return Scaffold(
        backgroundColor: const Color(0xFF08080C),
        appBar: AppBar(
          backgroundColor: const Color(0xFF08080C),
          leading: IconButton(
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () => context.pop(),
          ),
        ),
        body: const Center(
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      );
    }

    final isHost = session.host.userId == currentUid;
    final myDriver = isHost ? session.host : session.opponent;
    final isReady = myDriver?.isReady ?? false;

    return Scaffold(
      backgroundColor: const Color(0xFF08080C),
      body: SafeArea(
        child: Column(
          children: [
            // ── Top App Bar ──
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () async {
                      await ref
                          .read(liveBattleViewModelProvider.notifier)
                          .cancelSession();
                      if (context.mounted) context.pop();
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF101016),
                        border: Border.all(color: const Color(0xFF22222E)),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 19,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'TELEMETRY LOBBY',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.5,
                          color: Colors.white38,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'LIVE SPRINT LOBBY',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // ── Scrollable Body ──
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Room Code Card ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF101016),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF1E1E2A)),
                      ),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF161622),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFF262638),
                              ),
                            ),
                            child: const Text(
                              'ROOM ACCESS CODE',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            session.code,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 6,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: session.code),
                                  );
                                  showAppToast(
                                    context,
                                    message: 'Code ${session.code} copied!',
                                    icon: Icons.check_rounded,
                                    iconColor: Colors.white,
                                  );
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white70,
                                  side: const BorderSide(
                                    color: Color(0xFF282838),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                icon: const Icon(Icons.copy_rounded, size: 14),
                                label: const Text(
                                  'Copy Code',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              ElevatedButton.icon(
                                onPressed: () {
                                  Share.share(
                                    'Join my live driving sprint on TripRank AI! Room Code: ${session.code} 🏎️💨',
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  elevation: 0,
                                ),
                                icon: const Icon(Icons.share_rounded, size: 14),
                                label: const Text(
                                  'Share Code',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ── Target Distance Banner ──
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF101016),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFF1E1E2A)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: const Color(0xFF161622),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.straighten_rounded,
                              color: Colors.white70,
                              size: 16,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TARGET DISTANCE',
                                  style: TextStyle(
                                    color: Colors.white38,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  session.targetDistanceMeters == 400
                                      ? '400 Meters (1/4 Mile Drag)'
                                      : (session.targetDistanceMeters == 1000
                                            ? '1,000 Meters (1 KM Sprint)'
                                            : 'Open Convoy Cruise'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Drivers Ready Section ──
                    Row(
                      children: [
                        Container(
                          width: 3,
                          height: 12,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'DRIVERS IN LOBBY',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Host Driver
                    _buildDriverLobbyTile(
                      name: session.host.displayName,
                      isHost: true,
                      isReady: session.host.isReady,
                      isYou: isHost,
                    ),
                    const SizedBox(height: 8),

                    // Opponent Driver OR Matchmaking Banner
                    if (session.opponent != null)
                      _buildDriverLobbyTile(
                        name: session.opponent!.displayName,
                        isHost: false,
                        isReady: session.opponent!.isReady,
                        isYou: !isHost,
                      )
                    else if (session.isPrivate)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 22,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF101016),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF1E1E2A)),
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF161622),
                                border: Border.all(
                                  color: const Color(0xFF28283C),
                                ),
                              ),
                              child: const Icon(
                                Icons.lock_rounded,
                                color: Color(0xFF00F5D4),
                                size: 20,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'PRIVATE ROOM ACTIVE',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.0,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Share room code "${session.code}" with a friend.\nNo bots or strangers will join.',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11.5,
                                height: 1.4,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: const Color(0xFF101016),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF1E1E2A)),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  liveState.botMatchmakingCountdown > 0
                                      ? 'Searching... Auto-matching online driver in ${liveState.botMatchmakingCountdown}s'
                                      : 'Finding driver match...',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Instant Match button
                            ElevatedButton.icon(
                              onPressed: liveState.isMatchingWithBot
                                  ? null
                                  : () => ref
                                        .read(
                                          liveBattleViewModelProvider.notifier,
                                        )
                                        .matchWithBot(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF181824),
                                foregroundColor: Colors.white,
                                side: const BorderSide(
                                  color: Color(0xFF2C2C40),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                elevation: 0,
                              ),
                              icon: liveState.isMatchingWithBot
                                  ? const SizedBox(
                                      width: 12,
                                      height: 12,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.8,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.bolt_rounded,
                                      size: 16,
                                      color: Color(0xFF00F5D4),
                                    ),
                              label: const Text(
                                '⚡ INSTANT MATCH DRIVER',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 11.5,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    const SizedBox(height: 28),

                    // ── Ready Action Button ──
                    ElevatedButton.icon(
                      onPressed: () {
                        ref
                            .read(liveBattleViewModelProvider.notifier)
                            .toggleReady(!isReady);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isReady
                            ? const Color(0xFF1A1A24)
                            : Colors.white,
                        foregroundColor: isReady ? Colors.white : Colors.black,
                        side: isReady
                            ? const BorderSide(color: Colors.white30)
                            : BorderSide.none,
                        minimumSize: const Size(double.infinity, 50),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      icon: Icon(
                        isReady
                            ? Icons.check_circle_rounded
                            : Icons.sports_motorsports_rounded,
                        size: 19,
                      ),
                      label: Text(
                        isReady
                            ? 'READY (TAP TO UN-READY)'
                            : 'TAP WHEN READY TO RACE',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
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

  Widget _buildDriverLobbyTile({
    required String name,
    required bool isHost,
    required bool isReady,
    required bool isYou,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isReady
              ? Colors.white.withValues(alpha: 0.25)
              : const Color(0xFF1E1E2A),
          width: 1.0,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF161622),
              border: Border.all(color: const Color(0xFF28283C)),
            ),
            child: const Icon(
              Icons.sports_motorsports_rounded,
              color: Colors.white70,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isYou)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C28),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFF2C2C3E)),
                        ),
                        child: const Text(
                          'YOU',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 8.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isHost ? 'Host Driver • Ready' : 'Challenger • Online',
                  style: const TextStyle(color: Colors.white38, fontSize: 10.5),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isReady
                  ? const Color(0xFF161622)
                  : const Color(0xFF14141E),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isReady ? Colors.white38 : const Color(0xFF242436),
              ),
            ),
            child: Text(
              isReady ? 'READY' : 'WAITING',
              style: TextStyle(
                color: isReady ? Colors.white : Colors.white38,
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

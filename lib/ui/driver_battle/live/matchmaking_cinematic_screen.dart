import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/driver_battle/viewmodel/live_battle_viewmodel.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/driver_battle/live/live_battle_hud_screen.dart';

class MatchmakingCinematicScreen extends ConsumerStatefulWidget {
  final double targetDistanceMeters;
  final String? existingRoomCode;

  const MatchmakingCinematicScreen({
    super.key,
    required this.targetDistanceMeters,
    this.existingRoomCode,
  });

  @override
  ConsumerState<MatchmakingCinematicScreen> createState() =>
      _MatchmakingCinematicScreenState();
}

class _MatchmakingCinematicScreenState
    extends ConsumerState<MatchmakingCinematicScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _countAnimCtrl;

  // Player & Opponent details
  String _myName = 'YOU';
  int _myScore = 88;
  String _oppName = 'RIVAL DRIVER';
  int _oppScore = 84;

  int _countdownNumber = 3;
  bool _isGo = false;

  final List<String> _rivalNames = [
    'Liam Vance',
    'Elena Rostova',
    'Marcus Chen',
    'Sarah Jenkins',
    'Kai Tanaka',
    'Oliver Smith',
    'Lucas Miller',
    'Maya Patel',
    'Daniel Thorne',
    'Noah Bennett',
    'Chloe Dubois',
    'Ethan Walker',
  ];

  @override
  void initState() {
    super.initState();

    _countAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _initMatchAndCountdown();
  }

  Future<void> _initMatchAndCountdown() async {
    // 1. Load user display name and pick opponent
    final userProfile = ref.read(userProfileServiceProvider);
    final name = await userProfile.getDisplayName();
    final random = Random();

    if (mounted) {
      setState(() {
        _myName = name.isNotEmpty ? name : 'YOU';
        _myScore = 85 + random.nextInt(10);
        _oppName = _rivalNames[random.nextInt(_rivalNames.length)];
        _oppScore = 80 + random.nextInt(15);
      });
    }

    // 2. Initialize live session in background
    final vm = ref.read(liveBattleViewModelProvider.notifier);
    if (widget.existingRoomCode == null) {
      final session = await vm.createLiveRoom(
        targetDistanceMeters: widget.targetDistanceMeters,
        isPrivate: false,
      );
      if (session != null && session.opponent == null) {
        await vm.matchWithBot();
      }
    }

    final updatedSession = ref.read(liveBattleViewModelProvider).session;
    if (updatedSession?.opponent != null && mounted) {
      setState(() {
        _oppName = updatedSession!.opponent!.displayName;
      });
    }

    // 3. Clean fast countdown: 3 -> 2 -> 1 -> GO!
    await Future.delayed(const Duration(milliseconds: 400));

    for (int i = 3; i >= 0; i--) {
      if (!mounted) return;
      setState(() {
        _countdownNumber = i;
        _isGo = (i == 0);
      });

      if (i > 0) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.heavyImpact();
      }

      _countAnimCtrl.forward(from: 0.0);
      await Future.delayed(const Duration(milliseconds: 900));
    }

    if (!mounted) return;

    // 4. Launch Live Battle HUD
    vm.toggleReady(true);

    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        pageBuilder: (_, _, _) => const LiveBattleHudScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  void dispose() {
    _countAnimCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targetDistStr = widget.targetDistanceMeters > 0
        ? '${widget.targetDistanceMeters.toStringAsFixed(0)}M TARGET'
        : 'OPEN CRUISE';

    return Scaffold(
      backgroundColor: const Color(0xFF08080C),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            children: [
              // ── Minimal Top Header ──
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF12121A),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF20202E)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.flash_on_rounded,
                          color: Color(0xFFF59E0B),
                          size: 14,
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          '1V1 SPRINT',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 1,
                          height: 10,
                          color: const Color(0xFF2A2A3A),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          targetDistStr,
                          style: const TextStyle(
                            color: Color(0xFF00F5D4),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF12121A),
                        border: Border.all(color: const Color(0xFF20202E)),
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

              const Spacer(flex: 2),

              // ── Clean Versus Matchup (Names of Both Players) ──
              Row(
                children: [
                  // Player 1 (YOU)
                  Expanded(
                    child: _DriverCard(
                      name: _myName,
                      score: _myScore,
                      tag: 'YOU',
                      isUser: true,
                    ),
                  ),

                  // Center Minimal VS
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF14141E),
                        border: Border.all(
                          color: const Color(0xFF2A2A3C),
                          width: 1.5,
                        ),
                      ),
                      child: const Center(
                        child: Text(
                          'VS',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Player 2 (OPPONENT)
                  Expanded(
                    child: _DriverCard(
                      name: _oppName,
                      score: _oppScore,
                      tag: 'RIVAL',
                      isUser: false,
                    ),
                  ),
                ],
              ),

              const Spacer(flex: 3),

              // ── F1 Starting Lights ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF101016),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF20202C)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(5, (index) {
                    final isGo = _isGo;
                    final isLit = _isLightLit(index, _countdownNumber);
                    final color = isGo
                        ? const Color(0xFF00E676)
                        : const Color(0xFFFF3B30);

                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isLit || isGo ? color : const Color(0xFF1C1C26),
                        border: Border.all(
                          color: isLit || isGo
                              ? color.withValues(alpha: 0.9)
                              : const Color(0xFF282836),
                          width: 1.5,
                        ),
                        boxShadow: isLit || isGo
                            ? [
                                BoxShadow(
                                  color: color.withValues(alpha: 0.6),
                                  blurRadius: 10,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                    );
                  }),
                ),
              ),

              const SizedBox(height: 32),

              // ── Clean Bouncy Countdown Number ──
              AnimatedBuilder(
                animation: _countAnimCtrl,
                builder: (context, _) {
                  final scale = Tween<double>(begin: 1.3, end: 1.0).evaluate(
                    CurvedAnimation(
                      parent: _countAnimCtrl,
                      curve: Curves.easeOut,
                    ),
                  );

                  return Transform.scale(
                    scale: scale,
                    child: _isGo
                        ? const Text(
                            'GO!',
                            style: TextStyle(
                              color: Color(0xFF00E676),
                              fontSize: 76,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              letterSpacing: 2.0,
                              height: 0.9,
                            ),
                          )
                        : Text(
                            '$_countdownNumber',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 96,
                              fontWeight: FontWeight.w900,
                              fontStyle: FontStyle.italic,
                              height: 0.9,
                            ),
                          ),
                  );
                },
              ),

              const SizedBox(height: 10),

              Text(
                _isGo ? 'LIGHTS OUT • DRIVE!' : 'GET READY',
                style: const TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4.0,
                ),
              ),

              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
    );
  }

  bool _isLightLit(int lightIndex, int countdown) {
    if (countdown > 3) return false;
    if (countdown == 3) return lightIndex < 2;
    if (countdown == 2) return lightIndex < 4;
    if (countdown == 1) return true;
    return false;
  }
}

class _DriverCard extends StatelessWidget {
  final String name;
  final int score;
  final String tag;
  final bool isUser;

  const _DriverCard({
    required this.name,
    required this.score,
    required this.tag,
    required this.isUser,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isUser ? Colors.white24 : const Color(0xFF20202E),
          width: 1.0,
        ),
      ),
      child: Column(
        children: [
          // Helmet Avatar
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF161622),
              border: Border.all(color: const Color(0xFF28283A)),
            ),
            child: const Center(
              child: Icon(
                Icons.sports_motorsports_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tag
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: isUser ? Colors.white : const Color(0xFF1C1C2A),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              tag,
              style: TextStyle(
                color: isUser ? Colors.black : Colors.white70,
                fontSize: 8.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 8),

          // Name
          Text(
            name.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.3,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),

          // Drive Score
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFF161622),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF242436)),
            ),
            child: Text(
              'SCORE $score',
              style: const TextStyle(
                color: Color(0xFF00F5D4),
                fontSize: 10,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

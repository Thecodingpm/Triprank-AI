import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:trip_pulse_ai/features/driver_battle/models/live_battle_session.dart';

class MatchupCountdownOverlay extends StatefulWidget {
  final int countdown;
  final LiveDriverState? myDriver;
  final LiveDriverState? opponentDriver;
  final double targetDistanceMeters;

  const MatchupCountdownOverlay({
    super.key,
    required this.countdown,
    required this.myDriver,
    required this.opponentDriver,
    required this.targetDistanceMeters,
  });

  @override
  State<MatchupCountdownOverlay> createState() =>
      _MatchupCountdownOverlayState();
}

class _MatchupCountdownOverlayState extends State<MatchupCountdownOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<Offset> _leftSlide;
  late Animation<Offset> _rightSlide;
  late Animation<double> _scaleVs;
  late Animation<double> _fade;

  int _lastHapticCountdown = -1;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _leftSlide = Tween<Offset>(begin: const Offset(-1.0, 0.0), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
        );

    _rightSlide = Tween<Offset>(begin: const Offset(1.0, 0.0), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
        );

    _scaleVs = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.2, 1.0, curve: Curves.easeOutBack),
      ),
    );

    _fade = CurvedAnimation(parent: _animController, curve: Curves.easeIn);

    _animController.forward();
    _triggerHaptic(widget.countdown);
  }

  @override
  void didUpdateWidget(MatchupCountdownOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.countdown != oldWidget.countdown) {
      _triggerHaptic(widget.countdown);
    }
  }

  void _triggerHaptic(int count) {
    if (count == _lastHapticCountdown) return;
    _lastHapticCountdown = count;

    if (count > 0 && count <= 3) {
      HapticFeedback.mediumImpact();
    } else if (count == 0) {
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final myName = widget.myDriver?.displayName ?? 'YOU';
    final oppName = widget.opponentDriver?.displayName ?? 'RIVAL';
    final targetDist = widget.targetDistanceMeters > 0
        ? '${widget.targetDistanceMeters.toStringAsFixed(0)}M'
        : '1,000M';

    return Container(
      color: const Color(0xFF08080C).withValues(alpha: 0.96),
      child: SafeArea(
        child: FadeTransition(
          opacity: _fade,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              children: [
                const SizedBox(height: 8),

                // ── Minimal Top Header ──
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF121218),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF22222E)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        '1V1 SPRINT MATCHUP',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        width: 1,
                        height: 10,
                        color: const Color(0xFF2A2A3A),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        targetDist,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                ),

                const Spacer(flex: 2),

                // ── Clean Versus Matchup Cards ──
                Row(
                  children: [
                    // Player 1 (You)
                    Expanded(
                      child: SlideTransition(
                        position: _leftSlide,
                        child: _CleanDriverCard(
                          name: myName,
                          tag: 'YOU',
                          isUser: true,
                        ),
                      ),
                    ),

                    // Center Minimal "VS"
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: ScaleTransition(
                        scale: _scaleVs,
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF14141E),
                            border: Border.all(
                              color: const Color(0xFF2C2C3E),
                              width: 1.5,
                            ),
                          ),
                          child: const Center(
                            child: Text(
                              'VS',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Player 2 (Opponent)
                    Expanded(
                      child: SlideTransition(
                        position: _rightSlide,
                        child: _CleanDriverCard(
                          name: oppName,
                          tag: 'RIVAL',
                          isUser: false,
                        ),
                      ),
                    ),
                  ],
                ),

                const Spacer(flex: 3),

                // ── F1 Start Gantry Lights ──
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
                      final isLit = _isLightLit(index, widget.countdown);
                      final isGo = widget.countdown == 0;
                      final activeColor = isGo
                          ? const Color(0xFF00E676)
                          : const Color(0xFFFF3B30);

                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isLit || isGo
                              ? activeColor
                              : const Color(0xFF1C1C26),
                          border: Border.all(
                            color: isLit || isGo
                                ? activeColor.withValues(alpha: 0.8)
                                : const Color(0xFF282836),
                            width: 1.5,
                          ),
                          boxShadow: isLit || isGo
                              ? [
                                  BoxShadow(
                                    color: activeColor.withValues(alpha: 0.5),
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

                const SizedBox(height: 24),

                // ── Clean Big Animated Countdown Number ──
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, animation) {
                    return ScaleTransition(
                      scale: Tween<double>(begin: 1.25, end: 1.0).animate(
                        CurvedAnimation(
                          parent: animation,
                          curve: Curves.easeOut,
                        ),
                      ),
                      child: FadeTransition(opacity: animation, child: child),
                    );
                  },
                  child: widget.countdown == 0
                      ? const Text(
                          'GO!',
                          key: ValueKey('go'),
                          style: TextStyle(
                            color: Color(0xFF00E676),
                            fontSize: 84,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            letterSpacing: 2.0,
                            height: 0.9,
                          ),
                        )
                      : Text(
                          widget.countdown.toString(),
                          key: ValueKey(widget.countdown),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 96,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            height: 0.9,
                          ),
                        ),
                ),

                const SizedBox(height: 8),

                Text(
                  widget.countdown == 0 ? 'LIGHTS OUT!' : 'GET READY',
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

class _CleanDriverCard extends StatelessWidget {
  final String name;
  final String tag;
  final bool isUser;

  const _CleanDriverCard({
    required this.name,
    required this.tag,
    required this.isUser,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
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

          // Tag Badge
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
          const SizedBox(height: 6),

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
        ],
      ),
    );
  }
}

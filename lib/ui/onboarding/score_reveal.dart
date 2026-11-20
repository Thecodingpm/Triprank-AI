import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ─────────────────────────────────────────────────────────────────────────────
// "Your projected score" screen's hero interaction — the one spot in
// onboarding that's interactive rather than just animating at the user.
//
// Hold the button (TripRank's own glyph, not a generic icon) and a white
// circle grows from the button's own center — not a flat fade — until it
// covers the whole screen, exactly as the hold completes. The button
// inverts black-on-white as it fills, haptics pulse every ~20% of the
// hold and land a heavy thud at 100%, and letting go early springs the
// circle back down instead of completing. Full white holds for a beat,
// then fades to reveal the score.
// ─────────────────────────────────────────────────────────────────────────────

class ScoreRevealCard extends StatefulWidget {
  final int low;
  final int high;
  final String description;
  final VoidCallback onRevealed;

  const ScoreRevealCard({
    super.key,
    required this.low,
    required this.high,
    required this.description,
    required this.onRevealed,
  });

  @override
  State<ScoreRevealCard> createState() => _ScoreRevealCardState();
}

class _ScoreRevealCardState extends State<ScoreRevealCard>
    with TickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
    reverseDuration: const Duration(milliseconds: 300),
  );
  // Eased forward (deliberate, building), but a slight overshoot on the
  // way back down — the closest a Curve gets to a real spring release.
  late final Animation<double> _progress = CurvedAnimation(
    parent: _hold,
    curve: Curves.easeInOutCubic,
    reverseCurve: Curves.easeOutBack,
  )..addStatusListener(_onHoldStatus);

  late final AnimationController _press = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );

  late final AnimationController _fadeOut = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  late final AnimationController _countUp = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool _revealed = false;
  bool _keepHolding = false;
  int _lastHapticStep = 0;

  final GlobalKey _buttonKey = GlobalKey();
  Offset? _buttonCenter;

  OverlayEntry? _veilEntry;
  bool _veilRemoved = false;

  @override
  void initState() {
    super.initState();
    _hold.addListener(_onHoldTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.disableAnimationsOf(context)) {
        _hold.duration = Duration.zero;
        _hold.reverseDuration = Duration.zero;
      }
      _insertVeil();
    });
  }

  Offset _resolveButtonCenter() {
    final box = _buttonKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      final size = MediaQuery.sizeOf(context);
      return Offset(size.width / 2, size.height * 0.7);
    }
    final topLeft = box.localToGlobal(Offset.zero);
    return topLeft + box.size.center(Offset.zero);
  }

  double _maxRadiusFrom(Offset center, Size screen) {
    final corners = [
      Offset.zero,
      Offset(screen.width, 0),
      Offset(0, screen.height),
      Offset(screen.width, screen.height),
    ];
    return corners
        .map((c) => (c - center).distance)
        .reduce(math.max);
  }

  void _insertVeil() {
    if (!mounted) return;
    final entry = OverlayEntry(
      builder: (context) {
        final screen = MediaQuery.sizeOf(context);
        return IgnorePointer(
          child: AnimatedBuilder(
            animation: Listenable.merge([_hold, _fadeOut]),
            builder: (context, _) {
              if (_revealed) {
                final alpha = 1 - _fadeOut.value;
                if (alpha <= 0) return const SizedBox.shrink();
                return SizedBox.expand(
                  child: ColoredBox(
                    color: Colors.white.withValues(alpha: alpha),
                  ),
                );
              }
              if (_progress.value <= 0) return const SizedBox.shrink();
              _buttonCenter ??= _resolveButtonCenter();
              final center = _buttonCenter!;
              final radius =
                  _progress.value * _maxRadiusFrom(center, screen);
              return ClipPath(
                clipper: _CircleRevealClipper(center: center, radius: radius),
                child: const SizedBox.expand(
                  child: ColoredBox(color: Colors.white),
                ),
              );
            },
          ),
        );
      },
    );
    _veilEntry = entry;
    Overlay.of(context).insert(entry);
  }

  void _removeVeil() {
    if (_veilRemoved) return;
    _veilRemoved = true;
    _veilEntry?.remove();
  }

  void _onHoldTick() {
    // A pulse every ~20% of the way there; the 100% thud is handled
    // separately by the status listener so it isn't also counted here.
    final step = (_progress.value * 5).floor().clamp(0, 4);
    if (step != _lastHapticStep && step > 0) {
      _lastHapticStep = step;
      HapticFeedback.selectionClick();
    }
    if (_progress.value <= 0.001) _lastHapticStep = 0;
  }

  void _onHoldStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_revealed) _reveal();
  }

  Future<void> _reveal() async {
    HapticFeedback.heavyImpact();
    // A short beat at solid white before it clears — long enough to read
    // as a deliberate flash, not just a blip.
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (!mounted) return;
    setState(() => _revealed = true);
    widget.onRevealed();
    _countUp.forward();
    _fadeOut.forward().whenComplete(_removeVeil);
  }

  void _startHold() {
    if (_revealed) return;
    HapticFeedback.lightImpact();
    setState(() => _keepHolding = true);
    _press.forward();
    _hold.forward();
  }

  void _cancelHold() {
    if (_revealed) return;
    if (_hold.status != AnimationStatus.completed) {
      HapticFeedback.lightImpact();
      _hold.reverse();
    }
    _press.reverse();
    setState(() => _keepHolding = false);
  }

  @override
  void dispose() {
    _hold.removeListener(_onHoldTick);
    _removeVeil();
    _hold.dispose();
    _press.dispose();
    _fadeOut.dispose();
    _countUp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _revealed ? _revealedContent() : _holdButton();
  }

  Widget _holdButton() {
    return GestureDetector(
      onTapDown: (_) => _startHold(),
      onTapUp: (_) => _cancelHold(),
      onTapCancel: _cancelHold,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: Text(
              _keepHolding
                  ? 'Keep holding…'
                  : 'Press and hold to reveal your score',
              key: ValueKey(_keepHolding),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 22),
          // Flat white circle, "Hold" label instead of the glyph, with a
          // soft shadow to lift it off the black background.
          AnimatedBuilder(
            animation: _press,
            builder: (context, _) {
              final scale = 1 - 0.06 * _press.value;
              return Transform.scale(
                scale: scale,
                child: Container(
                  key: _buttonKey,
                  width: 80,
                  height: 80,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.16),
                        blurRadius: 30,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                  child: const Text(
                    'Hold',
                    style: TextStyle(
                      color: Colors.black,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _revealedContent() {
    return AnimatedBuilder(
      animation: _countUp,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_countUp.value);
        final done = _countUp.isCompleted;
        final current = (widget.high * t).round();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'PROJECTED SCORE',
              style: TextStyle(
                color: Color(0xFF8A8A8A),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              done ? '${widget.low}–${widget.high}' : '$current',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 52,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
            const SizedBox(height: 16),
            Opacity(
              opacity: done ? 1 : 0,
              child: Text(
                widget.description,
                style: const TextStyle(
                  color: Color(0xFFB4B4B4),
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _CircleRevealClipper extends CustomClipper<Path> {
  final Offset center;
  final double radius;

  _CircleRevealClipper({required this.center, required this.radius});

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(covariant _CircleRevealClipper oldClipper) =>
      oldClipper.radius != radius || oldClipper.center != center;
}

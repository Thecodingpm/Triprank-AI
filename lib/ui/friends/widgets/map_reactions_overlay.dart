import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Available map social reactions.
enum MapReactionType {
  tomato('🍅', 'Tomato Splat', 'splatted with a tomato!'),
  honk('🔊', 'Honk Horn', 'honked at!'),
  smoke('💨', 'Smoke Cloud', 'sent a cloud of smoke!'),
  coffee('☕', 'Coffee Break', 'invited for coffee!'),
  boost('🔥', 'Nitro Boost', 'boosted with nitro flames!');

  final String emoji;
  final String label;
  final String verb;

  const MapReactionType(this.emoji, this.label, this.verb);
}

/// Controller to trigger throwable reactions on the map.
class MapReactionsController extends ChangeNotifier {
  ActiveReaction? _currentReaction;

  ActiveReaction? get currentReaction => _currentReaction;

  void trigger({
    required MapReactionType type,
    required Offset from,
    required Offset to,
    required String friendName,
  }) {
    _currentReaction = ActiveReaction(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: type,
      from: from,
      to: to,
      friendName: friendName,
    );
    notifyListeners();
  }

  void clear() {
    _currentReaction = null;
    notifyListeners();
  }
}

class ActiveReaction {
  final String id;
  final MapReactionType type;
  final Offset from;
  final Offset to;
  final String friendName;

  ActiveReaction({
    required this.id,
    required this.type,
    required this.from,
    required this.to,
    required this.friendName,
  });
}

/// Fullscreen overlay that renders flying items (e.g. tomatoes) along
/// parabolic arcs and plays explosive splat / shockwave animations upon impact.
class MapReactionsOverlay extends StatefulWidget {
  final MapReactionsController controller;

  const MapReactionsOverlay({super.key, required this.controller});

  @override
  State<MapReactionsOverlay> createState() => _MapReactionsOverlayState();
}

class _MapReactionsOverlayState extends State<MapReactionsOverlay>
    with TickerProviderStateMixin {
  AnimationController? _flightController;
  AnimationController? _splatController;
  ActiveReaction? _active;
  bool _hasLanded = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChange);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChange);
    _flightController?.dispose();
    _splatController?.dispose();
    super.dispose();
  }

  void _onControllerChange() {
    final reaction = widget.controller.currentReaction;
    if (reaction == null || reaction == _active) return;

    _active = reaction;
    _hasLanded = false;

    _flightController?.dispose();
    _splatController?.dispose();

    // Flight takes 650ms for a satisfying toss
    _flightController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..addListener(() {
        if (mounted) setState(() {});
      });

    // Splat effect lasts 2400ms then fades out
    _splatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..addListener(() {
        if (mounted) setState(() {});
      });

    _flightController!.forward().then((_) {
      if (!mounted) return;
      _triggerImpact(reaction);
    });
  }

  void _triggerImpact(ActiveReaction reaction) {
    setState(() => _hasLanded = true);

    if (reaction.type == MapReactionType.tomato) {
      HapticFeedback.heavyImpact();
    } else if (reaction.type == MapReactionType.honk) {
      HapticFeedback.heavyImpact();
      Future.delayed(const Duration(milliseconds: 140), () {
        HapticFeedback.mediumImpact();
      });
    } else {
      HapticFeedback.mediumImpact();
    }

    _splatController?.forward().then((_) {
      if (!mounted) return;
      widget.controller.clear();
      setState(() {
        _active = null;
        _hasLanded = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_active == null) return const SizedBox.shrink();

    final flightVal = _flightController?.value ?? 0.0;
    final splatVal = _splatController?.value ?? 0.0;

    return IgnorePointer(
      child: Stack(
        children: [
          // 1. Flying item along bezier curve
          if (!_hasLanded && _flightController != null)
            _buildFlyingItem(_active!, flightVal),

          // 2. Landing splat / impact effect
          if (_hasLanded && _splatController != null)
            _buildImpactEffect(_active!, splatVal),

          // 3. Floating Notification Pill
          if (_hasLanded && splatVal < 0.85)
            _buildFloatingBanner(_active!, splatVal),
        ],
      ),
    );
  }

  Widget _buildFlyingItem(ActiveReaction reaction, double t) {
    // Parabolic arc formula with elevation apex
    final p0 = reaction.from;
    final p2 = reaction.to;
    // Apex goes higher than both points
    final midX = (p0.dx + p2.dx) / 2.0;
    final minY = math.min(p0.dy, p2.dy);
    final apexY = math.max(60.0, minY - 180.0);
    final p1 = Offset(midX, apexY);

    // Quadratic Bezier: B(t) = (1-t)^2 * p0 + 2(1-t)t * p1 + t^2 * p2
    final oneMinusT = 1.0 - t;
    final curX = (oneMinusT * oneMinusT * p0.dx) +
        (2 * oneMinusT * t * p1.dx) +
        (t * t * p2.dx);
    final curY = (oneMinusT * oneMinusT * p0.dy) +
        (2 * oneMinusT * t * p1.dy) +
        (t * t * p2.dy);

    // Dynamic rotation & scale
    final rotation = t * 4 * math.pi;
    final scale = 1.0 + 0.65 * math.sin(t * math.pi);

    return Positioned(
      left: curX - 24,
      top: curY - 24,
      child: Transform.rotate(
        angle: rotation,
        child: Transform.scale(
          scale: scale,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 10 * scale,
                  offset: Offset(0, 8 * scale),
                ),
              ],
            ),
            child: Center(
              child: Text(
                reaction.type.emoji,
                style: const TextStyle(fontSize: 34),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImpactEffect(ActiveReaction reaction, double t) {
    final target = reaction.to;

    switch (reaction.type) {
      case MapReactionType.tomato:
        return Positioned(
          left: target.dx - 80,
          top: target.dy - 75,
          child: CustomPaint(
            size: const Size(160, 160),
            painter: _TomatoSplatPainter(progress: t),
          ),
        );
      case MapReactionType.honk:
        return Positioned(
          left: target.dx - 90,
          top: target.dy - 90,
          child: CustomPaint(
            size: const Size(180, 180),
            painter: _HonkShockwavePainter(progress: t),
          ),
        );
      case MapReactionType.boost:
        return Positioned(
          left: target.dx - 80,
          top: target.dy - 80,
          child: CustomPaint(
            size: const Size(160, 160),
            painter: _NitroFlamePainter(progress: t),
          ),
        );
      case MapReactionType.smoke:
      case MapReactionType.coffee:
        return Positioned(
          left: target.dx - 70,
          top: target.dy - 70,
          child: _FloatingEmojiBurst(
            emoji: reaction.type.emoji,
            progress: t,
          ),
        );
    }
  }

  Widget _buildFloatingBanner(ActiveReaction reaction, double t) {
    final opacity = (1.0 - (t / 0.85)).clamp(0.0, 1.0);

    return Positioned(
      top: 60,
      left: 20,
      right: 20,
      child: Opacity(
        opacity: opacity,
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF14171E).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.15),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(reaction.type.emoji, style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Text(
                  '${reaction.friendName} was ${reaction.type.verb}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Custom Painters for Splat, Shockwave, and Particles
// ─────────────────────────────────────────────────────────────────────────────

class _TomatoSplatPainter extends CustomPainter {
  final double progress; // 0.0 to 1.0

  _TomatoSplatPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // Expansion phase (0.0 to 0.25), hold (0.25 to 0.6), fade out (0.6 to 1.0)
    final scale = progress < 0.25
        ? (progress / 0.25).clamp(0.0, 1.0)
        : 1.0;
    final alpha = progress > 0.6
        ? (1.0 - ((progress - 0.6) / 0.4)).clamp(0.0, 1.0)
        : 1.0;

    final basePaint = Paint()
      ..color = const Color(0xFFE52020).withValues(alpha: 0.88 * alpha)
      ..style = PaintingStyle.fill;

    final darkPaint = Paint()
      ..color = const Color(0xFFB51010).withValues(alpha: 0.95 * alpha)
      ..style = PaintingStyle.fill;

    final seedPaint = Paint()
      ..color = const Color(0xFFFFD000).withValues(alpha: 0.75 * alpha)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(scale);

    // 1. Main juicy splatter blob
    final splatPath = Path();
    splatPath.moveTo(-28, -10);
    splatPath.cubicTo(-38, -32, -12, -44, 4, -36);
    splatPath.cubicTo(24, -46, 42, -22, 36, -4);
    splatPath.cubicTo(48, 16, 26, 38, 6, 32);
    splatPath.cubicTo(-14, 44, -36, 28, -32, 10);
    splatPath.close();
    canvas.drawPath(splatPath, basePaint);

    // 2. Inner darker pulp
    final innerPath = Path();
    innerPath.moveTo(-16, -6);
    innerPath.cubicTo(-22, -18, -4, -26, 4, -20);
    innerPath.cubicTo(16, -26, 26, -10, 20, 2);
    innerPath.cubicTo(26, 12, 12, 22, 2, 18);
    innerPath.cubicTo(-8, 24, -20, 14, -18, 4);
    innerPath.close();
    canvas.drawPath(innerPath, darkPaint);

    // 3. Seeds
    canvas.drawCircle(const Offset(-6, -8), 2.5, seedPaint);
    canvas.drawCircle(const Offset(8, -4), 2.8, seedPaint);
    canvas.drawCircle(const Offset(0, 10), 2.2, seedPaint);

    // 4. Splatter droplets around
    canvas.drawCircle(const Offset(-42, -22), 4.5, basePaint);
    canvas.drawCircle(const Offset(38, -34), 5.0, basePaint);
    canvas.drawCircle(const Offset(46, 18), 3.8, basePaint);
    canvas.drawCircle(const Offset(-38, 32), 4.2, basePaint);
    canvas.drawCircle(const Offset(22, 42), 3.5, basePaint);

    // 5. Dripping trails
    final dripProgress = (progress * 1.5).clamp(0.0, 1.0);
    final dripPaint = Paint()
      ..color = const Color(0xFFC81515).withValues(alpha: 0.9 * alpha)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      const Offset(-12, 24),
      Offset(-12, 24 + (28 * dripProgress)),
      dripPaint,
    );
    canvas.drawLine(
      const Offset(14, 20),
      Offset(14, 20 + (36 * dripProgress)),
      dripPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TomatoSplatPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _HonkShockwavePainter extends CustomPainter {
  final double progress;

  _HonkShockwavePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2.0;

    for (int i = 0; i < 3; i++) {
      final ringProgress = (progress - (i * 0.18)).clamp(0.0, 1.0);
      if (ringProgress <= 0.0) continue;

      final radius = ringProgress * maxRadius;
      final alpha = (1.0 - ringProgress).clamp(0.0, 1.0);

      final wavePaint = Paint()
        ..color = const Color(0xFF007AFF).withValues(alpha: 0.7 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5 * (1.0 - ringProgress);

      canvas.drawCircle(center, radius, wavePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _HonkShockwavePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _NitroFlamePainter extends CustomPainter {
  final double progress;

  _NitroFlamePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final scale = (1.0 + (progress * 0.8)).clamp(0.0, 1.8);
    final alpha = (1.0 - progress).clamp(0.0, 1.0);

    final flamePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFD600).withValues(alpha: 0.9 * alpha),
          const Color(0xFFFF3B30).withValues(alpha: 0.7 * alpha),
          Colors.transparent,
        ],
        stops: const [0.2, 0.6, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: 45 * scale));

    canvas.drawCircle(center, 45 * scale, flamePaint);
  }

  @override
  bool shouldRepaint(covariant _NitroFlamePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _FloatingEmojiBurst extends StatelessWidget {
  final String emoji;
  final double progress;

  const _FloatingEmojiBurst({required this.emoji, required this.progress});

  @override
  Widget build(BuildContext context) {
    final scale = (1.0 + (progress * 0.9)).clamp(1.0, 2.0);
    final alpha = (1.0 - progress).clamp(0.0, 1.0);
    final translateY = -progress * 60.0;

    return Opacity(
      opacity: alpha,
      child: Transform.translate(
        offset: Offset(0, translateY),
        child: Transform.scale(
          scale: scale,
          child: Center(
            child: Text(
              emoji,
              style: const TextStyle(fontSize: 48),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:math';
import 'package:flutter/material.dart';

/// Screen 4: Badge and progress ring animation — achievements.
class AchievementAnimation extends StatefulWidget {
  const AchievementAnimation({super.key});

  @override
  State<AchievementAnimation> createState() => _AchievementAnimationState();
}

class _AchievementAnimationState extends State<AchievementAnimation>
    with TickerProviderStateMixin {
  late final AnimationController _ringController;
  late final AnimationController _badgeController;
  late final AnimationController _sparkleController;
  late final AnimationController _floatController;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    _badgeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _sparkleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ringController.dispose();
    _badgeController.dispose();
    _sparkleController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _ringController,
        _badgeController,
        _sparkleController,
        _floatController,
      ]),
      builder: (context, _) {
        return CustomPaint(
          size: const Size(320, 320),
          painter: _AchievementPainter(
            ringProgress: _ringController.value,
            badgeScale: _badgeController.value,
            sparkleProgress: _sparkleController.value,
            floatOffset: _floatController.value,
          ),
        );
      },
    );
  }
}

class _AchievementPainter extends CustomPainter {
  final double ringProgress;
  final double badgeScale;
  final double sparkleProgress;
  final double floatOffset;

  _AchievementPainter({
    required this.ringProgress,
    required this.badgeScale,
    required this.sparkleProgress,
    required this.floatOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Background radial glow
    canvas.drawCircle(
      Offset(cx, cy),
      150,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(
              0xFFFFD166,
            ).withValues(alpha: 0.06 + floatOffset * 0.03),
            const Color(0xFF7C6FF7).withValues(alpha: 0.03),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 150)),
    );

    // Outer rotating progress ring
    _drawProgressRing(canvas, cx, cy, 110, 3.5, ringProgress);

    // Middle rotating ring (opposite direction)
    _drawProgressRing(canvas, cx, cy, 95, 2.5, 1.0 - ringProgress);

    // Inner filled ring
    _drawInnerRing(canvas, cx, cy);

    // Central badge
    _drawBadge(canvas, cx, cy);

    // Sparkle particles
    _drawSparkles(canvas, cx, cy);

    // Floating mini badges
    _drawFloatingBadges(canvas, cx, cy);
  }

  void _drawProgressRing(
    Canvas canvas,
    double cx,
    double cy,
    double radius,
    double width,
    double progress,
  ) {
    // Track
    canvas.drawCircle(
      Offset(cx, cy),
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = const Color(0xFF22223A).withValues(alpha: 0.5),
    );

    // Progress arc
    final startAngle = -pi / 2 + progress * pi * 2;
    final sweepAngle = pi * 1.4;

    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      startAngle,
      sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: startAngle,
          endAngle: startAngle + sweepAngle,
          colors: const [
            Color(0xFF7C6FF7),
            Color(0xFF26D9D1),
            Color(0xFF2ED8A3),
          ],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: radius)),
    );

    // Glow at the leading edge
    final edgeAngle = startAngle + sweepAngle;
    final edgeX = cx + cos(edgeAngle) * radius;
    final edgeY = cy + sin(edgeAngle) * radius;
    canvas.drawCircle(
      Offset(edgeX, edgeY),
      6,
      Paint()
        ..color = const Color(0xFF2ED8A3).withValues(alpha: 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  void _drawInnerRing(Canvas canvas, double cx, double cy) {
    const radius = 72.0;
    final fillAngle = (0.7 + floatOffset * 0.15) * pi * 2;

    // Ring track
    canvas.drawCircle(
      Offset(cx, cy),
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = const Color(0xFF22223A),
    );

    // Filled arc
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: radius),
      -pi / 2,
      fillAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          startAngle: -pi / 2,
          endAngle: -pi / 2 + fillAngle,
          colors: const [
            Color(0xFFFFD166),
            Color(0xFFFF85A2),
            Color(0xFF7C6FF7),
          ],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: radius)),
    );
  }

  void _drawBadge(Canvas canvas, double cx, double cy) {
    final scale = 0.9 + badgeScale * 0.1;
    final floatY = -4 + floatOffset * 8;

    canvas.save();
    canvas.translate(cx, cy + floatY);
    canvas.scale(scale);

    // Badge glow
    canvas.drawCircle(
      Offset.zero,
      40,
      Paint()
        ..color = const Color(
          0xFFFFD166,
        ).withValues(alpha: 0.12 + badgeScale * 0.06)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
    );

    // Badge background (hexagon-ish)
    final badgePath = _hexagonPath(36);
    canvas.drawPath(
      badgePath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFD166), Color(0xFFF39C12)],
        ).createShader(const Rect.fromLTWH(-36, -36, 72, 72)),
    );

    // Badge inner
    final innerBadge = _hexagonPath(28);
    canvas.drawPath(
      innerBadge,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFEE4A2), Color(0xFFFFD166)],
        ).createShader(const Rect.fromLTWH(-28, -28, 56, 56)),
    );

    // Star icon in center
    _drawStar(canvas, Offset.zero, 16, const Color(0xFFE67E22));

    canvas.restore();
  }

  Path _hexagonPath(double radius) {
    final path = Path();
    for (int i = 0; i < 6; i++) {
      final angle = -pi / 2 + i * pi / 3;
      final x = cos(angle) * radius;
      final y = sin(angle) * radius;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }

  void _drawStar(Canvas canvas, Offset center, double radius, Color color) {
    final path = Path();
    for (int i = 0; i < 5; i++) {
      final outerAngle = -pi / 2 + i * (2 * pi / 5);
      final innerAngle = outerAngle + pi / 5;
      final outerX = center.dx + cos(outerAngle) * radius;
      final outerY = center.dy + sin(outerAngle) * radius;
      final innerX = center.dx + cos(innerAngle) * radius * 0.4;
      final innerY = center.dy + sin(innerAngle) * radius * 0.4;
      if (i == 0) {
        path.moveTo(outerX, outerY);
      } else {
        path.lineTo(outerX, outerY);
      }
      path.lineTo(innerX, innerY);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _drawSparkles(Canvas canvas, double cx, double cy) {
    final random = Random(42);
    for (int i = 0; i < 12; i++) {
      final angle = sparkleProgress * pi * 2 + i * (pi * 2 / 12);
      final r = 90.0 + random.nextDouble() * 50;
      final x = cx + cos(angle) * r;
      final y = cy + sin(angle) * r;
      final alpha = (sin(sparkleProgress * pi * 2 + i) * 0.5 + 0.5).clamp(
        0.0,
        1.0,
      );
      final sparkleSize = 1.5 + random.nextDouble() * 2;

      // Cross sparkle
      final sparkPaint = Paint()
        ..color = [
          const Color(0xFFFFD166),
          const Color(0xFF7C6FF7),
          const Color(0xFF26D9D1),
          Colors.white,
        ][i % 4].withValues(alpha: alpha * 0.7)
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x - sparkleSize, y),
        Offset(x + sparkleSize, y),
        sparkPaint,
      );
      canvas.drawLine(
        Offset(x, y - sparkleSize),
        Offset(x, y + sparkleSize),
        sparkPaint,
      );
    }
  }

  void _drawFloatingBadges(Canvas canvas, double cx, double cy) {
    final badges = [
      (
        offset: Offset(cx - 105, cy - 60),
        color: const Color(0xFF26D9D1),
        icon: '✓',
      ),
      (
        offset: Offset(cx + 110, cy + 30),
        color: const Color(0xFFFF85A2),
        icon: '★',
      ),
      (
        offset: Offset(cx - 60, cy + 105),
        color: const Color(0xFF2ED8A3),
        icon: '◆',
      ),
    ];

    for (int i = 0; i < badges.length; i++) {
      final badge = badges[i];
      final yOff = sin(floatOffset * pi + i * 1.2) * 6;
      final pos = Offset(badge.offset.dx, badge.offset.dy + yOff);
      final scale = 0.85 + badgeScale * 0.15;

      // Mini badge glow
      canvas.drawCircle(
        pos,
        14 * scale,
        Paint()
          ..color = badge.color.withValues(alpha: 0.15)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );

      // Mini badge
      canvas.drawCircle(
        pos,
        12 * scale,
        Paint()..color = badge.color.withValues(alpha: 0.8),
      );
      canvas.drawCircle(
        pos,
        8 * scale,
        Paint()..color = badge.color.withValues(alpha: 0.3),
      );
    }
  }

  @override
  bool shouldRepaint(_AchievementPainter oldDelegate) => true;
}

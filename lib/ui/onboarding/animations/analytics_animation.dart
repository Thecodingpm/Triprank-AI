import 'dart:math';
import 'package:flutter/material.dart';

/// Screen 2: Graphs and analytics animations — bars rising, line chart drawing.
class AnalyticsAnimation extends StatefulWidget {
  const AnalyticsAnimation({super.key});

  @override
  State<AnalyticsAnimation> createState() => _AnalyticsAnimationState();
}

class _AnalyticsAnimationState extends State<AnalyticsAnimation>
    with TickerProviderStateMixin {
  late final AnimationController _barsController;
  late final AnimationController _lineController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _barsController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    _lineController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _barsController.dispose();
    _lineController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _barsController,
        _lineController,
        _pulseController,
      ]),
      builder: (context, _) {
        return CustomPaint(
          size: const Size(320, 320),
          painter: _AnalyticsPainter(
            barsProgress: _barsController.value,
            lineProgress: _lineController.value,
            pulse: _pulseController.value,
          ),
        );
      },
    );
  }
}

class _AnalyticsPainter extends CustomPainter {
  final double barsProgress;
  final double lineProgress;
  final double pulse;

  _AnalyticsPainter({
    required this.barsProgress,
    required this.lineProgress,
    required this.pulse,
  });

  static const _barHeights = [0.55, 0.8, 0.45, 0.7, 0.9, 0.6, 0.75];
  static const _barColors = [
    Color(0xFF7C6FF7),
    Color(0xFF26D9D1),
    Color(0xFFFF85A2),
    Color(0xFF7C6FF7),
    Color(0xFF2ED8A3),
    Color(0xFFFFD166),
    Color(0xFF26D9D1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Subtle background glow
    canvas.drawCircle(
      Offset(cx, cy),
      140,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF26D9D1).withValues(alpha: 0.08 + pulse * 0.05),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 140)),
    );

    // Dashboard frame (rounded rect)
    final frameRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: 260, height: 200),
      const Radius.circular(16),
    );
    canvas.drawRRect(
      frameRect,
      Paint()
        ..color = const Color(0xFF191927).withValues(alpha: 0.8)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      frameRect,
      Paint()
        ..color = const Color(0xFF7C6FF7).withValues(alpha: 0.2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Bar chart
    _drawBars(canvas, size);

    // Line chart overlay
    _drawLineChart(canvas, size);

    // Floating data points
    _drawDataPoints(canvas, size);

    // Mini score ring top-right corner
    _drawScoreRing(canvas, size);
  }

  void _drawBars(Canvas canvas, Size size) {
    final barCount = _barHeights.length;
    final chartLeft = size.width / 2 - 110;
    final chartBottom = size.height / 2 + 70;
    const barWidth = 20.0;
    const gap = 12.0;
    const maxBarH = 120.0;

    for (int i = 0; i < barCount; i++) {
      final targetH = _barHeights[i] * maxBarH;
      // Stagger the animation per bar
      final h = targetH * (0.5 + 0.5 * sin(barsProgress * pi * 2 + i * 0.8));
      final actualH = h.clamp(targetH * 0.3, targetH);

      final x = chartLeft + i * (barWidth + gap);
      final barRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, chartBottom - actualH, barWidth, actualH),
        const Radius.circular(6),
      );

      // Bar glow
      canvas.drawRRect(
        barRect,
        Paint()
          ..color = _barColors[i].withValues(alpha: 0.15)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );

      // Bar fill
      canvas.drawRRect(
        barRect,
        Paint()
          ..shader =
              LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [_barColors[i].withValues(alpha: 0.6), _barColors[i]],
              ).createShader(
                Rect.fromLTWH(x, chartBottom - actualH, barWidth, actualH),
              ),
      );
    }
  }

  void _drawLineChart(Canvas canvas, Size size) {
    final chartLeft = size.width / 2 - 110;
    final chartBottom = size.height / 2 + 70;
    const maxH = 120.0;
    const points = [0.4, 0.65, 0.35, 0.8, 0.55, 0.9, 0.7];

    final path = Path();
    for (int i = 0; i < points.length; i++) {
      final x = chartLeft + 10 + i * 32.0;
      final oscillation = sin(lineProgress * pi * 2 + i * 0.6) * 0.1;
      final y = chartBottom - (points[i] + oscillation) * maxH;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        final prevX = chartLeft + 10 + (i - 1) * 32.0;
        final prevOsc = sin(lineProgress * pi * 2 + (i - 1) * 0.6) * 0.1;
        final prevY = chartBottom - (points[i - 1] + prevOsc) * maxH;
        path.cubicTo(prevX + 16, prevY, x - 16, y, x, y);
      }
    }

    // Line glow
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFF26D9D1).withValues(alpha: 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Line core
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF26D9D1),
    );
  }

  void _drawDataPoints(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Floating metric labels
    for (int i = 0; i < 3; i++) {
      final angle = lineProgress * pi * 2 + i * (pi * 2 / 3);
      final radius = 125.0 + pulse * 8;
      final px = cx + cos(angle) * radius;
      final py = cy + sin(angle) * radius * 0.5;

      canvas.drawCircle(
        Offset(px, py),
        4,
        Paint()
          ..color = [
            const Color(0xFF7C6FF7),
            const Color(0xFF26D9D1),
            const Color(0xFFFF85A2),
          ][i].withValues(alpha: 0.6 + pulse * 0.3)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawCircle(
        Offset(px, py),
        2.5,
        Paint()..color = Colors.white.withValues(alpha: 0.8),
      );
    }
  }

  void _drawScoreRing(Canvas canvas, Size size) {
    final ringCx = size.width / 2 + 100;
    final ringCy = size.height / 2 - 70;
    const ringRadius = 22.0;

    // Ring background
    canvas.drawCircle(
      Offset(ringCx, ringCy),
      ringRadius,
      Paint()
        ..color = const Color(0xFF191927).withValues(alpha: 0.9)
        ..style = PaintingStyle.fill,
    );

    // Ring arc
    final sweepAngle = (0.6 + pulse * 0.15) * pi * 2;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(ringCx, ringCy), radius: ringRadius),
      -pi / 2,
      sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..shader =
            const SweepGradient(
              colors: [Color(0xFF2ED8A3), Color(0xFF26D9D1), Color(0xFF7C6FF7)],
            ).createShader(
              Rect.fromCircle(
                center: Offset(ringCx, ringCy),
                radius: ringRadius,
              ),
            ),
    );

    // Score text
    final textPainter = TextPainter(
      text: const TextSpan(
        text: '86',
        style: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(ringCx - textPainter.width / 2, ringCy - textPainter.height / 2),
    );
  }

  @override
  bool shouldRepaint(_AnalyticsPainter oldDelegate) => true;
}

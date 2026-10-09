import 'dart:math';
import 'package:flutter/material.dart';

class NeonSpeedometerGauge extends StatefulWidget {
  final double currentSpeed;
  final double maxSpeed;

  const NeonSpeedometerGauge({
    super.key,
    required this.currentSpeed,
    this.maxSpeed = 200,
  });

  @override
  State<NeonSpeedometerGauge> createState() => _NeonSpeedometerGaugeState();
}

class _NeonSpeedometerGaugeState extends State<NeonSpeedometerGauge>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _speedAnimation;
  double _previousSpeed = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _speedAnimation = Tween<double>(
      begin: 0,
      end: widget.currentSpeed,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward();
  }

  @override
  void didUpdateWidget(NeonSpeedometerGauge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentSpeed != widget.currentSpeed) {
      _previousSpeed = _speedAnimation.value;
      _speedAnimation = Tween<double>(
        begin: _previousSpeed,
        end: widget.currentSpeed,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
      _controller
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _speedAnimation,
      builder: (context, _) {
        final speed = _speedAnimation.value;
        return CustomPaint(
          painter: _NeonGaugePainter(speed: speed, maxSpeed: widget.maxSpeed),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  speed.toStringAsFixed(0),
                  style: TextStyle(
                    fontSize: 64,
                    fontWeight: FontWeight.w800,
                    color: _speedColor(speed),
                    shadows: [
                      Shadow(
                        color: _speedColor(speed).withValues(alpha: 0.8),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                ),
                Text(
                  'km/h',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.5),
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static Color _speedColor(double speed) {
    if (speed > 120) return const Color(0xFFFF4757);
    if (speed > 80) return const Color(0xFFFF9F43);
    return const Color(0xFF00F5D4);
  }
}

class _NeonGaugePainter extends CustomPainter {
  final double speed;
  final double maxSpeed;

  _NeonGaugePainter({required this.speed, required this.maxSpeed});

  static const double _startAngle = 135 * pi / 180;
  static const double _totalAngle = 270 * pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 24;
    final clampedSpeed = speed.clamp(0.0, maxSpeed);
    final sweepAngle = _totalAngle * (clampedSpeed / maxSpeed);

    _drawOuterGlow(canvas, center, radius);
    _drawBackgroundArc(canvas, center, radius);
    _drawSpeedArc(canvas, center, radius, sweepAngle);
    _drawTickMarks(canvas, center, radius);
    _drawNeedle(canvas, center, radius, sweepAngle);
    _drawCenterDot(canvas, center);
  }

  void _drawOuterGlow(Canvas canvas, Offset center, double radius) {
    final glowColor = _arcColor;
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 32
      ..color = glowColor.withValues(alpha: 0.06)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      _startAngle,
      _totalAngle,
      false,
      glowPaint,
    );
  }

  void _drawBackgroundArc(Canvas canvas, Offset center, double radius) {
    final bgPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.06);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      _startAngle,
      _totalAngle,
      false,
      bgPaint,
    );
  }

  void _drawSpeedArc(
    Canvas canvas,
    Offset center,
    double radius,
    double sweepAngle,
  ) {
    if (speed <= 0) return;

    final color = _arcColor;

    // Main arc
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: _startAngle,
        endAngle: _startAngle + sweepAngle,
        colors: [color.withValues(alpha: 0.3), color],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      _startAngle,
      sweepAngle,
      false,
      arcPaint,
    );

    // Neon glow layer
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      _startAngle,
      sweepAngle,
      false,
      glowPaint,
    );
  }

  void _drawTickMarks(Canvas canvas, Offset center, double radius) {
    final tickCount = (maxSpeed / 20).round();
    for (int i = 0; i <= tickCount; i++) {
      final angle = _startAngle + (_totalAngle * i / tickCount);
      final isMajor = i % 5 == 0 || i == tickCount;
      final tickLength = isMajor ? 14.0 : 7.0;

      final outerPoint = Offset(
        center.dx + (radius + 10) * cos(angle),
        center.dy + (radius + 10) * sin(angle),
      );
      final innerPoint = Offset(
        center.dx + (radius + 10 - tickLength) * cos(angle),
        center.dy + (radius + 10 - tickLength) * sin(angle),
      );

      final tickPaint = Paint()
        ..color = Colors.white.withValues(alpha: isMajor ? 0.5 : 0.2)
        ..strokeWidth = isMajor ? 2.0 : 1.0
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(innerPoint, outerPoint, tickPaint);

      // Speed labels at major ticks
      if (isMajor) {
        final labelValue = (maxSpeed * i / tickCount).round();
        final labelOffset = Offset(
          center.dx + (radius - 22) * cos(angle),
          center.dy + (radius - 22) * sin(angle),
        );
        final tp = TextPainter(
          text: TextSpan(
            text: '$labelValue',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.4),
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, labelOffset - Offset(tp.width / 2, tp.height / 2));
      }
    }
  }

  void _drawNeedle(
    Canvas canvas,
    Offset center,
    double radius,
    double sweepAngle,
  ) {
    final needleAngle = _startAngle + sweepAngle;
    final needleLength = radius - 30;

    final tip = Offset(
      center.dx + needleLength * cos(needleAngle),
      center.dy + needleLength * sin(needleAngle),
    );

    // Needle shadow/glow
    final glowPaint = Paint()
      ..color = _arcColor.withValues(alpha: 0.4)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawLine(center, tip, glowPaint);

    // Main needle line
    final needlePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, tip, needlePaint);
  }

  void _drawCenterDot(Canvas canvas, Offset center) {
    // Outer glow
    canvas.drawCircle(
      center,
      8,
      Paint()
        ..color = _arcColor.withValues(alpha: 0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    // Inner dot
    canvas.drawCircle(center, 5, Paint()..color = Colors.white);
  }

  Color get _arcColor {
    if (speed > 120) return const Color(0xFFFF4757);
    if (speed > 80) return const Color(0xFFFF9F43);
    return const Color(0xFF00F5D4);
  }

  @override
  bool shouldRepaint(_NeonGaugePainter old) =>
      speed != old.speed || maxSpeed != old.maxSpeed;
}

import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';

/// Compact speed gauge overlay shown during trip replay.
/// Displays current speed with an animated arc and neon glow.
class ReplaySpeedGauge extends ConsumerWidget {
  final double speedKmh;
  final double? maxSpeed;
  final double size;

  const ReplaySpeedGauge({
    super.key,
    required this.speedKmh,
    this.maxSpeed,
    this.size = 100,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final displaySpeed = unit.speed(speedKmh);
    final effectiveMaxSpeed = maxSpeed ?? (unit.isMetric ? 160.0 : 100.0);

    return GestureDetector(
      onTap: () => ref.read(unitProvider.notifier).toggle(),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _SpeedArcPainter(
            speed: displaySpeed,
            maxSpeed: effectiveMaxSpeed,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(end: displaySpeed),
                  duration: const Duration(milliseconds: 200),
                  builder: (_, value, _) => Text(
                    value.toStringAsFixed(0),
                    style: TextStyle(
                      fontSize: size * 0.28,
                      fontWeight: FontWeight.w800,
                      color: _speedColor(speedKmh),
                      height: 1,
                      shadows: [
                        Shadow(
                          color: _speedColor(speedKmh).withValues(alpha: 0.5),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                  ),
                ),
                Text(
                  unit.speedLabelLower,
                  style: TextStyle(
                    fontSize: size * 0.1,
                    color: Colors.white.withValues(alpha: 0.4),
                    fontWeight: FontWeight.w500,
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

class _SpeedArcPainter extends CustomPainter {
  final double speed;
  final double maxSpeed;

  _SpeedArcPainter({required this.speed, required this.maxSpeed});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;
    const startAngle = 2.3; // ~132°
    const sweepTotal = 4.6; // ~263° arc
    final fraction = (speed / maxSpeed).clamp(0.0, 1.0);
    final sweepAngle = sweepTotal * fraction;
    final color = _speedColor(speed);

    // Track (dimmed)
    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepTotal,
      false,
      trackPaint,
    );

    // Active arc glow
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.2)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      glowPaint,
    );

    // Active arc
    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      arcPaint,
    );

    // Tip dot
    final tipAngle = startAngle + sweepAngle;
    final tipX = center.dx + radius * cos(tipAngle);
    final tipY = center.dy + radius * sin(tipAngle);
    final tipPaint = Paint()..color = color;
    canvas.drawCircle(Offset(tipX, tipY), 4, tipPaint);
    final tipGlow = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawCircle(Offset(tipX, tipY), 6, tipGlow);
  }

  @override
  bool shouldRepaint(covariant _SpeedArcPainter old) => old.speed != speed;
}

Color _speedColor(double speedKmh) {
  if (speedKmh < 40) return const Color(0xFF4DB8FF);
  if (speedKmh < 80) return Colors.white;
  if (speedKmh < 120) return const Color(0xFFFF9F43);
  return const Color(0xFFFF4757);
}

import 'dart:math';
import 'package:flutter/material.dart';

class ScoreGauge extends StatelessWidget {
  final double score;
  final double size;
  final Color? color;
  final String? label;
  final String? grade;

  const ScoreGauge({
    super.key,
    required this.score,
    this.size = 120,
    this.color,
    this.label,
    this.grade,
  });

  @override
  Widget build(BuildContext context) {
    final gaugeColor = color ?? _getScoreColor(score);

    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GaugePainter(score: score, color: gaugeColor),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (grade != null)
                Text(
                  grade!,
                  style: TextStyle(
                    fontSize: size * 0.25,
                    fontWeight: FontWeight.bold,
                    color: gaugeColor,
                  ),
                ),
              Text(
                score.toStringAsFixed(0),
                style: TextStyle(
                  fontSize: size * 0.2,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              if (label != null)
                Text(
                  label!,
                  style: TextStyle(fontSize: size * 0.1, color: Colors.white60),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getScoreColor(double s) {
    if (s >= 85) return const Color(0xFF2ED8A3);
    if (s >= 70) return const Color(0xFF26D9D1);
    if (s >= 50) return const Color(0xFFFFD166);
    return const Color(0xFFFF7B7B);
  }
}

class _GaugePainter extends CustomPainter {
  final double score;
  final Color color;

  _GaugePainter({required this.score, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    const startAngle = 135 * pi / 180;
    const totalAngle = 270 * pi / 180;
    final sweepAngle = totalAngle * (score / 100);

    // Background arc
    final bgPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.1);

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      totalAngle,
      false,
      bgPaint,
    );

    // Score arc
    final scorePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        startAngle: startAngle,
        endAngle: startAngle + sweepAngle,
        colors: [color.withValues(alpha: 0.6), color],
      ).createShader(Rect.fromCircle(center: center, radius: radius));

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      scorePaint,
    );
  }

  @override
  bool shouldRepaint(_GaugePainter oldDelegate) =>
      score != oldDelegate.score || color != oldDelegate.color;
}

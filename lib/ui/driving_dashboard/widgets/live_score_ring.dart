import 'dart:math';
import 'package:flutter/material.dart';

class LiveScoreRing extends StatefulWidget {
  final double score;
  final String grade;
  final String levelLabel;

  const LiveScoreRing({
    super.key,
    required this.score,
    required this.grade,
    required this.levelLabel,
  });

  @override
  State<LiveScoreRing> createState() => _LiveScoreRingState();
}

class _LiveScoreRingState extends State<LiveScoreRing>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _scoreColor(widget.score);

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final glowOpacity = 0.15 + (_pulse.value * 0.15);
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.15), width: 1),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: glowOpacity),
                blurRadius: 20,
                spreadRadius: -4,
              ),
            ],
          ),
          child: Row(
            children: [
              SizedBox(
                width: 60,
                height: 60,
                child: CustomPaint(
                  painter: _ScoreRingPainter(
                    progress: widget.score / 100,
                    color: color,
                    glowIntensity: _pulse.value,
                  ),
                  child: Center(
                    child: Text(
                      widget.grade,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: color,
                        shadows: [
                          Shadow(
                            color: color.withValues(alpha: 0.6),
                            blurRadius: 10,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live Score',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.45),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: widget.score),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOut,
                      builder: (_, val, _) => Text(
                        val.toStringAsFixed(1),
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          shadows: [
                            Shadow(
                              color: color.withValues(alpha: 0.5),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      widget.levelLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: color.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _scoreColor(double score) {
    if (score >= 85) return const Color(0xFF00F5D4);
    if (score >= 70) return const Color(0xFF26D9D1);
    if (score >= 50) return const Color(0xFFFFD166);
    return const Color(0xFFFF4757);
  }
}

class _ScoreRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double glowIntensity;

  _ScoreRingPainter({
    required this.progress,
    required this.color,
    required this.glowIntensity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;

    // Background ring
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = Colors.white.withValues(alpha: 0.06),
    );

    // Score arc
    final sweepAngle = 2 * pi * progress;

    // Glow
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.2 + glowIntensity * 0.15)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // Main arc
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -pi / 2,
      sweepAngle,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_ScoreRingPainter old) =>
      progress != old.progress ||
      color != old.color ||
      glowIntensity != old.glowIntensity;
}

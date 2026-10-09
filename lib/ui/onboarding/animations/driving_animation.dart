import 'package:flutter/material.dart';

/// Screen 1: Car driving along a glowing road animation.
class DrivingAnimation extends StatefulWidget {
  const DrivingAnimation({super.key});

  @override
  State<DrivingAnimation> createState() => _DrivingAnimationState();
}

class _DrivingAnimationState extends State<DrivingAnimation>
    with TickerProviderStateMixin {
  late final AnimationController _roadController;
  late final AnimationController _carController;
  late final AnimationController _glowController;

  @override
  void initState() {
    super.initState();
    _roadController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _carController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..repeat(reverse: true);
    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _roadController.dispose();
    _carController.dispose();
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _roadController,
        _carController,
        _glowController,
      ]),
      builder: (context, _) {
        return CustomPaint(
          size: const Size(320, 320),
          painter: _DrivingPainter(
            roadProgress: _roadController.value,
            carBob: _carController.value,
            glowIntensity: _glowController.value,
          ),
        );
      },
    );
  }
}

class _DrivingPainter extends CustomPainter {
  final double roadProgress;
  final double carBob;
  final double glowIntensity;

  _DrivingPainter({
    required this.roadProgress,
    required this.carBob,
    required this.glowIntensity,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Background glow circle
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFF7C6FF7).withValues(alpha: 0.15 + glowIntensity * 0.1),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 160));
    canvas.drawCircle(Offset(cx, cy), 160, glowPaint);

    // Road path (S-curve)
    final roadPath = Path();
    final roadStartY = size.height * 0.85;
    final roadEndY = size.height * 0.15;
    roadPath.moveTo(cx - 40, roadStartY);
    roadPath.cubicTo(
      cx - 80,
      roadStartY - size.height * 0.25,
      cx + 80,
      roadStartY - size.height * 0.5,
      cx + 20,
      roadEndY,
    );

    // Road glow
    final roadGlow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 38
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          const Color(0xFF7C6FF7).withValues(alpha: 0.3),
          const Color(0xFF26D9D1).withValues(alpha: 0.15),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawPath(roadPath, roadGlow);

    // Road surface
    final roadPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [const Color(0xFF22223A), const Color(0xFF191927)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(roadPath, roadPaint);

    // Dashed center line
    _drawDashedLine(canvas, size, roadPath);

    // Moving particles along road
    _drawRoadParticles(canvas, size, roadPath);

    // Car
    _drawCar(canvas, size, roadPath);
  }

  void _drawDashedLine(Canvas canvas, Size size, Path roadPath) {
    final metrics = roadPath.computeMetrics().first;
    final totalLength = metrics.length;
    final dashPaint = Paint()
      ..color = const Color(0xFF7C6FF7).withValues(alpha: 0.5)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    const dashLength = 12.0;
    const gapLength = 16.0;
    double distance =
        (roadProgress * (dashLength + gapLength)) % (dashLength + gapLength);

    while (distance < totalLength) {
      final start = distance;
      final end = (distance + dashLength).clamp(0.0, totalLength);
      final dashPath = metrics.extractPath(start, end);
      canvas.drawPath(dashPath, dashPaint);
      distance += dashLength + gapLength;
    }
  }

  void _drawRoadParticles(Canvas canvas, Size size, Path roadPath) {
    final metrics = roadPath.computeMetrics().first;
    final totalLength = metrics.length;

    for (int i = 0; i < 6; i++) {
      final t = ((roadProgress + i * 0.167) % 1.0);
      final pos = metrics.getTangentForOffset(t * totalLength)?.position;
      if (pos == null) continue;

      final alpha = (1.0 - t).clamp(0.0, 1.0);
      final particleGlow = Paint()
        ..color = const Color(0xFF26D9D1).withValues(alpha: alpha * 0.6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      canvas.drawCircle(pos, 3, particleGlow);

      final particleCore = Paint()
        ..color = Colors.white.withValues(alpha: alpha * 0.8);
      canvas.drawCircle(pos, 1.5, particleCore);
    }
  }

  void _drawCar(Canvas canvas, Size size, Path roadPath) {
    final metrics = roadPath.computeMetrics().first;
    final totalLength = metrics.length;
    // Car position on road — oscillates with carBob
    final carT = 0.35 + carBob * 0.05;
    final tangent = metrics.getTangentForOffset(carT * totalLength);
    if (tangent == null) return;

    final carPos = tangent.position;
    final angle = tangent.angle;

    canvas.save();
    canvas.translate(carPos.dx, carPos.dy);
    canvas.rotate(angle);

    // Car headlight glow
    final headlightPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFD166).withValues(alpha: 0.4 + glowIntensity * 0.2),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: const Offset(18, 0), radius: 30));
    canvas.drawCircle(const Offset(18, 0), 30, headlightPaint);

    // Car body
    final bodyPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-14, -7, 28, 14),
          const Radius.circular(4),
        ),
      );
    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF7C6FF7), Color(0xFF9B8FFF)],
      ).createShader(const Rect.fromLTWH(-14, -7, 28, 14));
    canvas.drawPath(bodyPath, bodyPaint);

    // Car roof
    final roofPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-6, -5.5, 14, 11),
          const Radius.circular(3),
        ),
      );
    canvas.drawPath(roofPath, Paint()..color = const Color(0xFF5B4DD4));

    // Windshield
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6, -4, 4, 8),
        const Radius.circular(1.5),
      ),
      Paint()..color = const Color(0xFF26D9D1).withValues(alpha: 0.6),
    );

    // Tail lights
    canvas.drawCircle(
      const Offset(-14, -5),
      2,
      Paint()..color = const Color(0xFFFF7B7B),
    );
    canvas.drawCircle(
      const Offset(-14, 5),
      2,
      Paint()..color = const Color(0xFFFF7B7B),
    );

    // Headlights
    canvas.drawCircle(
      const Offset(14, -4),
      2,
      Paint()..color = const Color(0xFFFFD166).withValues(alpha: 0.9),
    );
    canvas.drawCircle(
      const Offset(14, 4),
      2,
      Paint()..color = const Color(0xFFFFD166).withValues(alpha: 0.9),
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_DrivingPainter oldDelegate) => true;
}

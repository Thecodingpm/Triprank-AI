import 'package:flutter/material.dart';

/// Screen 3: Map path drawing animation — route replay.
class MapRouteAnimation extends StatefulWidget {
  const MapRouteAnimation({super.key});

  @override
  State<MapRouteAnimation> createState() => _MapRouteAnimationState();
}

class _MapRouteAnimationState extends State<MapRouteAnimation>
    with TickerProviderStateMixin {
  late final AnimationController _pathController;
  late final AnimationController _pinController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pathController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..repeat();
    _pinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pathController.dispose();
    _pinController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        _pathController,
        _pinController,
        _pulseController,
      ]),
      builder: (context, _) {
        return CustomPaint(
          size: const Size(320, 320),
          painter: _MapRoutePainter(
            pathProgress: _pathController.value,
            pinBounce: _pinController.value,
            pulse: _pulseController.value,
          ),
        );
      },
    );
  }
}

class _MapRoutePainter extends CustomPainter {
  final double pathProgress;
  final double pinBounce;
  final double pulse;

  _MapRoutePainter({
    required this.pathProgress,
    required this.pinBounce,
    required this.pulse,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Background map glow
    canvas.drawCircle(
      Offset(cx, cy),
      150,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF7C6FF7).withValues(alpha: 0.07 + pulse * 0.04),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: 150)),
    );

    // Map grid lines
    _drawMapGrid(canvas, size);

    // Route path
    _drawRoute(canvas, size);

    // Start pin
    _drawPin(canvas, Offset(cx - 90, cy + 60), const Color(0xFF2ED8A3), 'A');

    // End pin
    _drawPin(canvas, Offset(cx + 80, cy - 80), const Color(0xFFFF7B7B), 'B');

    // Moving dot along route
    _drawMovingDot(canvas, size);
  }

  void _drawMapGrid(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF22223A).withValues(alpha: 0.5)
      ..strokeWidth = 0.5;

    for (double x = 20; x < size.width; x += 30) {
      canvas.drawLine(Offset(x, 20), Offset(x, size.height - 20), gridPaint);
    }
    for (double y = 20; y < size.height; y += 30) {
      canvas.drawLine(Offset(20, y), Offset(size.width - 20, y), gridPaint);
    }

    // Cross-streets (thicker)
    final streetPaint = Paint()
      ..color = const Color(0xFF22223A).withValues(alpha: 0.8)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    // Horizontal streets
    canvas.drawLine(
      Offset(30, size.height * 0.35),
      Offset(size.width - 30, size.height * 0.35),
      streetPaint,
    );
    canvas.drawLine(
      Offset(30, size.height * 0.65),
      Offset(size.width - 30, size.height * 0.65),
      streetPaint,
    );

    // Vertical streets
    canvas.drawLine(
      Offset(size.width * 0.3, 30),
      Offset(size.width * 0.3, size.height - 30),
      streetPaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.7, 30),
      Offset(size.width * 0.7, size.height - 30),
      streetPaint,
    );
  }

  void _drawRoute(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final routePath = Path();
    routePath.moveTo(cx - 90, cy + 60);
    routePath.cubicTo(cx - 70, cy + 20, cx - 40, cy, cx - 20, cy - 10);
    routePath.cubicTo(cx + 10, cy - 25, cx + 40, cy - 50, cx + 80, cy - 80);

    final metrics = routePath.computeMetrics().first;
    final totalLength = metrics.length;

    // Draw the route up to current progress
    final drawLength = pathProgress * totalLength;
    final visiblePath = metrics.extractPath(0, drawLength);

    // Route glow
    canvas.drawPath(
      visiblePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..color = const Color(0xFF7C6FF7).withValues(alpha: 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Trail gradient
    canvas.drawPath(
      visiblePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..shader = LinearGradient(
          colors: [const Color(0xFF7C6FF7), const Color(0xFF26D9D1)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // Dotted trail behind
    final trailPaint = Paint()
      ..color = const Color(0xFF7C6FF7).withValues(alpha: 0.3)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    double dist = 0;
    while (dist < drawLength) {
      final end = (dist + 4).clamp(0.0, drawLength);
      final segment = metrics.extractPath(dist, end);
      canvas.drawPath(segment, trailPaint);
      dist += 12;
    }
  }

  void _drawPin(Canvas canvas, Offset position, Color color, String label) {
    // Pin shadow
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(position.dx + 2, position.dy + 2),
        width: 16,
        height: 6,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.3),
    );

    // Pin stem
    final pinPath = Path();
    pinPath.moveTo(position.dx, position.dy);
    pinPath.lineTo(position.dx, position.dy - 28);

    canvas.drawPath(
      pinPath,
      Paint()
        ..color = color
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    // Pin head
    final headCenter = Offset(position.dx, position.dy - 34);
    canvas.drawCircle(
      headCenter,
      10,
      Paint()
        ..color = color.withValues(alpha: 0.15)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(headCenter, 8, Paint()..color = color);
    canvas.drawCircle(
      headCenter,
      5,
      Paint()..color = Colors.white.withValues(alpha: 0.3),
    );

    // Label
    final textPainter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(
        headCenter.dx - textPainter.width / 2,
        headCenter.dy - textPainter.height / 2,
      ),
    );
  }

  void _drawMovingDot(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    final routePath = Path();
    routePath.moveTo(cx - 90, cy + 60);
    routePath.cubicTo(cx - 70, cy + 20, cx - 40, cy, cx - 20, cy - 10);
    routePath.cubicTo(cx + 10, cy - 25, cx + 40, cy - 50, cx + 80, cy - 80);

    final metrics = routePath.computeMetrics().first;
    final pos = metrics
        .getTangentForOffset(pathProgress * metrics.length)
        ?.position;
    if (pos == null) return;

    // Pulsing glow
    final glowRadius = 12.0 + pulse * 4;
    canvas.drawCircle(
      pos,
      glowRadius,
      Paint()
        ..color = const Color(0xFF26D9D1).withValues(alpha: 0.15)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );

    // Core dot
    canvas.drawCircle(
      pos,
      5,
      Paint()
        ..shader = const RadialGradient(
          colors: [Colors.white, Color(0xFF26D9D1)],
        ).createShader(Rect.fromCircle(center: pos, radius: 5)),
    );
  }

  @override
  bool shouldRepaint(_MapRoutePainter oldDelegate) => true;
}

import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';

/// Draws the trip route as a speed-colored polyline.
///
/// The route is rendered in two passes:
/// 1. A glow under-layer for depth
/// 2. A crisp top layer with smooth speed-to-color gradients
///
/// The [progress] parameter (0–1) controls how much of the route
/// has been "driven" — the driven portion is full opacity, the
/// remaining portion is dimmed.
class SpeedColoredRoutePainter extends CustomPainter {
  final List<GpsPoint> points;
  final double progress; // 0.0 → 1.0
  final Offset Function(GpsPoint) toScreen;
  final double maxSpeedKmh;
  final double strokeWidth;

  SpeedColoredRoutePainter({
    required this.points,
    required this.progress,
    required this.toScreen,
    this.maxSpeedKmh = 120,
    this.strokeWidth = 5.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;

    final totalSegments = points.length - 1;
    final drivenSegments = (totalSegments * progress).ceil().clamp(
      0,
      totalSegments,
    );

    // Draw future (dimmed) portion first
    _drawSegments(canvas, drivenSegments, totalSegments, dimmed: true);
    // Draw driven portion on top
    _drawSegments(canvas, 0, drivenSegments, dimmed: false);
  }

  void _drawSegments(Canvas canvas, int from, int to, {required bool dimmed}) {
    for (int i = from; i < to && i < points.length - 1; i++) {
      final p1 = toScreen(points[i]);
      final p2 = toScreen(points[i + 1]);
      final speed1 = points[i].speedKmh;
      final speed2 = points[i + 1].speedKmh;
      final color1 = _speedColor(speed1).withValues(alpha: dimmed ? 0.15 : 1.0);
      final color2 = _speedColor(speed2).withValues(alpha: dimmed ? 0.15 : 1.0);

      // Glow pass
      if (!dimmed) {
        final glowPaint = Paint()
          ..shader = ui.Gradient.linear(p1, p2, [
            color1.withValues(alpha: 0.25),
            color2.withValues(alpha: 0.25),
          ])
          ..strokeWidth = strokeWidth + 6
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
        canvas.drawLine(p1, p2, glowPaint);
      }

      // Main line
      final paint = Paint()
        ..shader = ui.Gradient.linear(p1, p2, [color1, color2])
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      canvas.drawLine(p1, p2, paint);
    }
  }

  Color _speedColor(double speedKmh) {
    final t = (speedKmh / maxSpeedKmh).clamp(0.0, 1.0);
    if (t < 0.33) {
      // Cyan → White
      return Color.lerp(const Color(0xFF4DB8FF), Colors.white, t / 0.33)!;
    } else if (t < 0.66) {
      // White → Orange
      return Color.lerp(
        Colors.white,
        const Color(0xFFFF9F43),
        (t - 0.33) / 0.33,
      )!;
    } else {
      // Orange → Red
      return Color.lerp(
        const Color(0xFFFF9F43),
        const Color(0xFFFF4757),
        (t - 0.66) / 0.34,
      )!;
    }
  }

  @override
  bool shouldRepaint(covariant SpeedColoredRoutePainter old) =>
      old.progress != progress || old.points != points;
}

/// Draws the animated car indicator at the current replay position.
class CarIndicatorPainter extends CustomPainter {
  final Offset position;
  final double heading; // degrees, 0 = north
  final Color color;
  final double size;

  CarIndicatorPainter({
    required this.position,
    required this.heading,
    this.color = const Color(0xFF4DB8FF),
    this.size = 18,
  });

  @override
  void paint(Canvas canvas, Size canvasSize) {
    canvas.save();
    canvas.translate(position.dx, position.dy);
    // heading: 0=north, clockwise. Canvas: 0=right. So rotate heading-90 deg.
    canvas.rotate((heading - 90) * pi / 180);

    // Glow circle
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.25)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
    canvas.drawCircle(Offset.zero, size + 4, glowPaint);

    // Outer ring
    final ringPaint = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawCircle(Offset.zero, size, ringPaint);

    // Filled circle
    final bodyPaint = Paint()..color = color;
    canvas.drawCircle(Offset.zero, size * 0.65, bodyPaint);

    // Direction arrow
    final arrowPath = Path()
      ..moveTo(size * 0.9, 0)
      ..lineTo(size * 0.3, -size * 0.35)
      ..lineTo(size * 0.45, 0)
      ..lineTo(size * 0.3, size * 0.35)
      ..close();
    final arrowPaint = Paint()..color = Colors.white;
    canvas.drawPath(arrowPath, arrowPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CarIndicatorPainter old) =>
      old.position != position || old.heading != heading;
}

/// Draws event markers at their positions on the map canvas.
class EventMarkersPainter extends CustomPainter {
  final List<EventMarkerData> markers;

  EventMarkersPainter({required this.markers});

  @override
  void paint(Canvas canvas, Size size) {
    for (final m in markers) {
      _drawMarker(canvas, m);
    }
  }

  void _drawMarker(Canvas canvas, EventMarkerData m) {
    final color = m.color;

    // Outer glow
    final glowPaint = Paint()
      ..color = color.withValues(alpha: 0.2)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(m.position, 14, glowPaint);

    // Background circle
    final bgPaint = Paint()..color = color.withValues(alpha: 0.85);
    canvas.drawCircle(m.position, 10, bgPaint);

    // Icon letter
    final textPainter = TextPainter(
      text: TextSpan(
        text: m.icon,
        style: const TextStyle(fontSize: 12, color: Colors.white),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      m.position - Offset(textPainter.width / 2, textPainter.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant EventMarkersPainter old) =>
      old.markers != markers;
}

class EventMarkerData {
  final Offset position;
  final Color color;
  final String icon;
  final String label;

  const EventMarkerData({
    required this.position,
    required this.color,
    required this.icon,
    required this.label,
  });
}

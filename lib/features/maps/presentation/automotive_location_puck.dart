import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// TripRank's shared graphite location dot and forward bearing cone.
///
/// The same visual is used across Friends and Active Drive so the user's
/// position and direction have one consistent map identity.
class AutomotiveLocationPuck extends StatelessWidget {
  final double heading;
  final double size;

  const AutomotiveLocationPuck({super.key, this.heading = 0, this.size = 96});

  @override
  Widget build(BuildContext context) {
    // The painter is static, so isolate it in its own layer: rotating the pointer
    // every frame then only re-composites a cached raster instead of
    // re-running the blur-heavy paint code.
    return Transform.rotate(
      angle: heading * math.pi / 180,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(size),
          painter: const AutomotiveLocationPuckPainter(),
        ),
      ),
    );
  }
}

class AutomotiveLocationPuckPainter extends CustomPainter {
  const AutomotiveLocationPuckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 96;
    canvas.save();
    canvas.scale(scale);
    const center = Offset(48, 48);

    const outerRadius = 42.0;
    const spreadHalfAngle = 25.0 * math.pi / 180.0;
    const coreSpreadHalfAngle = 14.0 * math.pi / 180.0;

    final widePath = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: outerRadius),
        -math.pi / 2.0 - spreadHalfAngle,
        2 * spreadHalfAngle,
        false,
      )
      ..close();
    canvas.drawPath(
      widePath,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          outerRadius,
          const [
            Color(0x75D9DEE5),
            Color(0x45D9DEE5),
            Color(0x18D9DEE5),
            Color(0x00D9DEE5),
          ],
          const [0.0, 0.40, 0.75, 1.0],
        )
        ..style = PaintingStyle.fill
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    final corePath = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: outerRadius * 0.75),
        -math.pi / 2.0 - coreSpreadHalfAngle,
        2 * coreSpreadHalfAngle,
        false,
      )
      ..close();
    canvas.drawPath(
      corePath,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          outerRadius * 0.75,
          const [Color(0x55EEF1F5), Color(0x25EEF1F5), Color(0x00EEF1F5)],
          const [0.0, 0.50, 1.0],
        )
        ..style = PaintingStyle.fill
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    canvas.drawCircle(
      const Offset(48, 49.2),
      9,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(
      center,
      9.5,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.30)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawCircle(
      center,
      11,
      Paint()
        ..color = const Color(0x40C9CED6)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawCircle(
      center,
      7.5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawCircle(
      center,
      6.3,
      Paint()
        ..shader = ui.Gradient.radial(
          const Offset(46.8, 46.8),
          6,
          const [Color(0xFF6B7078), Color(0xFF3A3D43), Color(0xFF1E2024)],
          const [0.0, 0.65, 1.0],
        ),
    );
    canvas.drawCircle(
      const Offset(46.2, 46.2),
      1.5,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.40)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'dart:math' as math;
import 'package:flutter/material.dart';

enum LogoVariant {
  small, // Icon only
  withText, // Icon only (no text as requested)
}

/// ─────────────────────────────────────────────────────────────────────────────
/// TripRank Icon & Minimalist Animation — Pure Black & White Monogram
///
/// Designed directly from the official app icon geometry (tool/generate_icon.dart):
/// - 5-segment precision tachometer arc
/// - Slender tapered needle sweeping and settling at ~75% (-pi * 0.25)
/// - Center hub with precision core
/// - 100% minimalist, high contrast, pure monochrome (White & OLED Black)
/// - Zero text clutter
/// ─────────────────────────────────────────────────────────────────────────────

class TripRankLogo extends StatelessWidget {
  final LogoVariant variant;
  final double size;
  final Color? color;

  const TripRankLogo({
    super.key,
    this.variant = LogoVariant.small,
    this.size = 120,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.75,
      child: CustomPaint(
        painter: _SpeedoLogoPainter(
          needleAngle: -math.pi * 0.25,
          activeSegments: 4,
          primaryColor: color ?? Colors.white,
          trackColor: const Color(0xFF262626),
        ),
      ),
    );
  }
}


/// Precise painter reproducing the official app icon geometry in pure vector math
class _SpeedoLogoPainter extends CustomPainter {
  final double needleAngle;
  final double activeSegments; // 0.0 to 5.0
  final Color primaryColor;
  final Color trackColor;

  _SpeedoLogoPainter({
    required this.needleAngle,
    required this.activeSegments,
    required this.primaryColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.68;
    final radius = size.width * 0.36;
    final strokeWidth = size.width * 0.056;

    const totalSegments = 5;
    const gapAngle = 0.13; // Crisp, clearly separated mechanical gap
    const totalSweep = math.pi;
    final segmentSweep =
        (totalSweep - (gapAngle * (totalSegments - 1))) / totalSegments;

    final arcRect = Rect.fromCircle(
      center: Offset(cx, cy),
      radius: radius - strokeWidth / 2,
    );

    // ── 1. Draw 5 Arc Segments with Sharp Flat Edges (StrokeCap.butt) ──
    for (int i = 0; i < totalSegments; i++) {
      final startAngle = -math.pi + (i * (segmentSweep + gapAngle));

      // Draw dark baseline track segment
      final trackPaint = Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(arcRect, startAngle, segmentSweep, false, trackPaint);

      // Draw active illuminated segment in pure white
      if (i < activeSegments) {
        final segProgress = (activeSegments - i).clamp(0.0, 1.0);
        final currentSweep = segmentSweep * segProgress;
        if (currentSweep > 0) {
          final activePaint = Paint()
            ..color = primaryColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.butt;
          canvas.drawArc(arcRect, startAngle, currentSweep, false, activePaint);
        }
      }
    }

    // ── 2. Draw Tapered Needle in Pure White ──
    final needleBaseR = size.width * 0.038;
    final needleLen = radius * 0.84;

    final tipX = cx + math.cos(needleAngle) * needleLen;
    final tipY = cy + math.sin(needleAngle) * needleLen;

    final bDx = math.cos(needleAngle + math.pi / 2) * needleBaseR;
    final bDy = math.sin(needleAngle + math.pi / 2) * needleBaseR;

    final needlePath = Path()
      ..moveTo(cx - bDx, cy - bDy)
      ..lineTo(tipX, tipY)
      ..lineTo(cx + bDx, cy + bDy)
      ..close();

    // Subtle dark ambient shadow under the needle
    final needleShadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(needlePath.shift(const Offset(0, 2)), needleShadowPaint);

    // White needle body
    final needlePaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.fill;
    canvas.drawPath(needlePath, needlePaint);

    // ── 3. Center Hub (White Outer, Black Core Hole) ──
    // Outer white hub
    final hubOuterPaint = Paint()
      ..color = primaryColor
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), needleBaseR, hubOuterPaint);

    // Inner pure black core
    final hubInnerPaint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), needleBaseR * 0.42, hubInnerPaint);
  }

  @override
  bool shouldRepaint(covariant _SpeedoLogoPainter oldDelegate) {
    return oldDelegate.needleAngle != needleAngle ||
        oldDelegate.activeSegments != activeSegments ||
        oldDelegate.primaryColor != primaryColor ||
        oldDelegate.trackColor != trackColor;
  }
}

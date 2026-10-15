// Generates a 1024x1024 app icon PNG from the TripRank speedometer logo.
// Run: dart run tool/generate_icon.dart

import 'dart:io';
import 'dart:math';
import 'package:image/image.dart' as img;

void main() {
  const s = 1024;
  final image = img.Image(width: s, height: s);

  // Fill black background
  img.fill(image, color: img.ColorRgba8(0, 0, 0, 255));

  // ── Draw speedometer arc segments ──
  final cx = s / 2;
  final cy = s * 0.58;
  final radius = s * 0.34;
  final strokeWidth = s * 0.05;
  const white = 0xFFFFFFFF;

  const totalSegments = 5;
  const gapAngle = 0.15;
  const totalSweep = pi;
  const segmentSweep =
      (totalSweep - (gapAngle * (totalSegments - 1))) / totalSegments;

  // Draw thick arc segments by drawing many thin arcs
  for (int i = 0; i < totalSegments; i++) {
    final startAngle = -pi + (i * (segmentSweep + gapAngle));
    _drawArcSegment(
      image,
      cx,
      cy,
      radius,
      strokeWidth,
      startAngle,
      segmentSweep,
      white,
    );
  }

  // ── Draw needle at ~75% ──
  const needleAngle = -pi * 0.25;
  final needleBaseR = s * 0.035;
  final needleLen = radius * 0.82;

  final tipX = cx + cos(needleAngle) * needleLen;
  final tipY = cy + sin(needleAngle) * needleLen;

  final bDx = cos(needleAngle + pi / 2) * needleBaseR;
  final bDy = sin(needleAngle + pi / 2) * needleBaseR;

  // Triangle needle
  _fillTriangle(
    image,
    (cx - bDx).round(),
    (cy - bDy).round(),
    tipX.round(),
    tipY.round(),
    (cx + bDx).round(),
    (cy + bDy).round(),
    white,
  );

  // Center hub
  _fillCircle(image, cx.round(), cy.round(), needleBaseR.round(), white);
  _fillCircle(
    image,
    cx.round(),
    cy.round(),
    (needleBaseR * 0.4).round(),
    0xFF000000,
  );

  // ── Draw "TripRankAI" text using simple block letters ──
  // Since we can't render fonts easily, draw "TR" monogram instead
  // Actually let's draw a stylized "TR" with the font package limitation
  // Better approach: just draw the speedometer icon (icon-only for app icon)
  // App icons look best as simple symbols without text

  // Save
  final outputPath = 'assets/icons/app_icon.png';
  final file = File(outputPath);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(img.encodePng(image));
  // ignore: avoid_print
  print('✓ App icon saved to $outputPath (${s}x$s)');
}

void _drawArcSegment(
  img.Image image,
  double cx,
  double cy,
  double radius,
  double strokeWidth,
  double startAngle,
  double sweepAngle,
  int color,
) {
  final c = img.ColorRgba8(
    (color >> 16) & 0xFF,
    (color >> 8) & 0xFF,
    color & 0xFF,
    255,
  );

  // Draw by plotting thick pixels along the arc
  final steps = (sweepAngle * radius * 2).round();
  for (int step = 0; step <= steps; step++) {
    final angle = startAngle + (sweepAngle * step / steps);
    // Draw across the stroke width
    for (
      double r = radius - strokeWidth / 2;
      r <= radius + strokeWidth / 2;
      r += 0.5
    ) {
      final px = (cx + cos(angle) * r).round();
      final py = (cy + sin(angle) * r).round();
      if (px >= 0 && px < image.width && py >= 0 && py < image.height) {
        image.setPixel(px, py, c);
      }
    }
  }
}

void _fillCircle(img.Image image, int cx, int cy, int radius, int color) {
  final c = img.ColorRgba8(
    (color >> 16) & 0xFF,
    (color >> 8) & 0xFF,
    color & 0xFF,
    255,
  );
  for (int dy = -radius; dy <= radius; dy++) {
    for (int dx = -radius; dx <= radius; dx++) {
      if (dx * dx + dy * dy <= radius * radius) {
        final px = cx + dx;
        final py = cy + dy;
        if (px >= 0 && px < image.width && py >= 0 && py < image.height) {
          image.setPixel(px, py, c);
        }
      }
    }
  }
}

void _fillTriangle(
  img.Image image,
  int x0,
  int y0,
  int x1,
  int y1,
  int x2,
  int y2,
  int color,
) {
  final c = img.ColorRgba8(
    (color >> 16) & 0xFF,
    (color >> 8) & 0xFF,
    color & 0xFF,
    255,
  );
  // Bounding box
  final minX = [x0, x1, x2].reduce(min);
  final maxX = [x0, x1, x2].reduce(max);
  final minY = [y0, y1, y2].reduce(min);
  final maxY = [y0, y1, y2].reduce(max);

  for (int py = minY; py <= maxY; py++) {
    for (int px = minX; px <= maxX; px++) {
      if (_pointInTriangle(px, py, x0, y0, x1, y1, x2, y2)) {
        if (px >= 0 && px < image.width && py >= 0 && py < image.height) {
          image.setPixel(px, py, c);
        }
      }
    }
  }
}

bool _pointInTriangle(
  int px,
  int py,
  int x0,
  int y0,
  int x1,
  int y1,
  int x2,
  int y2,
) {
  final d1 = _sign(px, py, x0, y0, x1, y1);
  final d2 = _sign(px, py, x1, y1, x2, y2);
  final d3 = _sign(px, py, x2, y2, x0, y0);
  final hasNeg = (d1 < 0) || (d2 < 0) || (d3 < 0);
  final hasPos = (d1 > 0) || (d2 > 0) || (d3 > 0);
  return !(hasNeg && hasPos);
}

double _sign(int px, int py, int x1, int y1, int x2, int y2) {
  return ((px - x2) * (y1 - y2) - (x1 - x2) * (py - y2)).toDouble();
}

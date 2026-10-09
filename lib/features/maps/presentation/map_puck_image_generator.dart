import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Generates custom 2D location puck images (PNG bytes) for the Mapbox map.
/// Replaces the generic blue dot with the user's customized avatar PFP,
/// vehicle skin, or emoji badge.
class MapPuckImageGenerator {
  static final Map<String, Uint8List> _cache = {};

  /// Generates a high-resolution retina PNG badge for the given map pin identity.
  static Future<Uint8List> generatePuckBytes(Map<String, String> identity) async {
    final pinType = identity['pinType'] ?? 'avatar';
    final avatarId = identity['avatarId'] ?? 'img1';
    final pinEmoji = identity['pinEmoji'] ?? '😎';
    final pinSkin = identity['pinSkin'] ?? 'cyber_puck';

    final cacheKey = '$pinType-$avatarId-$pinEmoji-$pinSkin';
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    Uint8List bytes;
    try {
      if (pinType == 'avatar') {
        bytes = await _generateAvatarBadge(avatarId);
      } else if (pinType == 'emoji') {
        bytes = await _generateEmojiBadge(pinEmoji);
      } else {
        bytes = await _generateVehicleSkinBadge(pinSkin);
      }
    } catch (e) {
      debugPrint('[MapPuckImageGenerator] generation error: $e');
      bytes = await _generateAvatarBadge('img1');
    }

    _cache[cacheKey] = bytes;
    return bytes;
  }

  static Future<Uint8List> _generateAvatarBadge(String avatarId) async {
    final assetPath = 'assets/avatars/$avatarId.jpeg';
    ByteData data;
    try {
      data = await rootBundle.load(assetPath);
    } catch (_) {
      data = await rootBundle.load('assets/avatars/img1.jpeg');
    }

    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(),
      targetWidth: 108,
      targetHeight: 108,
    );
    final fi = await codec.getNextFrame();
    final img = fi.image;

    const double size = 108.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2 + 2);
    const radius = 42.0;

    // 1. Outer electric glow
    final glowPaint = Paint()
      ..color = const Color(0x99007AFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, radius + 2, glowPaint);

    // 2. White outer border ring
    final whiteRing = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawCircle(center, radius, whiteRing);

    // 3. Electric blue accent ring
    final blueRing = Paint()
      ..color = const Color(0xFF007AFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius - 2, blueRing);

    // 4. Circular clip for avatar image
    final clipPath = Path()..addOval(Rect.fromCircle(center: center, radius: radius - 3));
    canvas.save();
    canvas.clipPath(clipPath);

    // Fill dark background first
    final bgPaint = Paint()..color = const Color(0xFF161922);
    canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), bgPaint);

    // Draw the avatar image scaled into the circle
    final srcRect = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    final dstRect = Rect.fromCircle(center: center, radius: radius - 3);
    canvas.drawImageRect(img, srcRect, dstRect, Paint()..filterQuality = FilterQuality.high);
    canvas.restore();

    // 5. Directional Heading Arrow Pip at top (North)
    final arrowPaint = Paint()
      ..color = const Color(0xFF007AFF)
      ..style = PaintingStyle.fill;
    final arrowStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final arrowPath = Path()
      ..moveTo(center.dx, 1.0)
      ..lineTo(center.dx - 7.0, 11.0)
      ..lineTo(center.dx, 8.5)
      ..lineTo(center.dx + 7.0, 11.0)
      ..close();
    canvas.drawPath(arrowPath, arrowPaint);
    canvas.drawPath(arrowPath, arrowStroke);

    final picture = recorder.endRecording();
    final finalImage = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }

  static Future<Uint8List> _generateEmojiBadge(String emoji) async {
    const double size = 108.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2 + 2);
    const radius = 42.0;

    // Outer glow
    final glowPaint = Paint()
      ..color = const Color(0x99007AFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, radius + 2, glowPaint);

    // Dark circle background
    final bgPaint = Paint()..color = const Color(0xFF161922);
    canvas.drawCircle(center, radius, bgPaint);

    // White border ring
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawCircle(center, radius, borderPaint);

    // Heading arrow pip
    final arrowPaint = Paint()
      ..color = const Color(0xFF007AFF)
      ..style = PaintingStyle.fill;
    final arrowStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final arrowPath = Path()
      ..moveTo(center.dx, 1.0)
      ..lineTo(center.dx - 7.0, 11.0)
      ..lineTo(center.dx, 8.5)
      ..lineTo(center.dx + 7.0, 11.0)
      ..close();
    canvas.drawPath(arrowPath, arrowPaint);
    canvas.drawPath(arrowPath, arrowStroke);

    // Emoji text
    final textPainter = TextPainter(
      text: TextSpan(
        text: emoji,
        style: const TextStyle(fontSize: 40),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(center.dx - textPainter.width / 2, center.dy - textPainter.height / 2),
    );

    final picture = recorder.endRecording();
    final finalImage = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }

  static Future<Uint8List> _generateVehicleSkinBadge(String skinId) async {
    const double size = 108.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2 + 2);
    const radius = 42.0;

    Color themeColor = const Color(0xFF007AFF);
    String icon = '⚡';
    if (skinId == 'sports_coupe') {
      themeColor = const Color(0xFFFF3B30);
      icon = '🏎️';
    } else if (skinId == 'cyber_truck') {
      themeColor = const Color(0xFF8E8E93);
      icon = '📐';
    } else if (skinId == 'stealth_ghost') {
      themeColor = const Color(0xFF30D158);
      icon = '🕶️';
    }

    // Glow
    final glowPaint = Paint()
      ..color = themeColor.withValues(alpha: 0.6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, radius + 2, glowPaint);

    // Dark background
    final bgPaint = Paint()..color = const Color(0xFF161922);
    canvas.drawCircle(center, radius, bgPaint);

    // Border
    final borderPaint = Paint()
      ..color = themeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawCircle(center, radius, borderPaint);

    // White accent ring
    final innerRing = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, radius - 2, innerRing);

    // Arrow
    final arrowPaint = Paint()
      ..color = themeColor
      ..style = PaintingStyle.fill;
    final arrowStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final arrowPath = Path()
      ..moveTo(center.dx, 1.0)
      ..lineTo(center.dx - 7.0, 11.0)
      ..lineTo(center.dx, 8.5)
      ..lineTo(center.dx + 7.0, 11.0)
      ..close();
    canvas.drawPath(arrowPath, arrowPaint);
    canvas.drawPath(arrowPath, arrowStroke);

    // Icon
    final textPainter = TextPainter(
      text: TextSpan(
        text: icon,
        style: const TextStyle(fontSize: 40),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(center.dx - textPainter.width / 2, center.dy - textPainter.height / 2),
    );

    final picture = recorder.endRecording();
    final finalImage = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
    return byteData!.buffer.asUint8List();
  }
}

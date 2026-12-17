import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Generates custom 2D location puck images (PNG bytes) for the Mapbox / MapLibre map.
/// Provides:
/// 1. Precision location dot (topImage): graphite center dot, crisp white outer ring,
///    and subtle ambient glow.
/// 2. Precision bearing cone (bearingImage): translucent forward flashlight cone with
///    soft radial & feathered falloff.
/// 3. Composite puck image for previews or raster map overlays.
/// 4. Avatar / Emoji / Vehicle skin badges for custom user map identity.
class MapPuckImageGenerator {
  static final Map<String, Uint8List> _cache = {};
  static Uint8List? _cachedNavPointerBytes;
  static Uint8List? _cachedDotBytes;
  static Uint8List? _cachedConeBytes;
  static Uint8List? _cachedCompositeBytes;
  // Variants for light (daytime) map lighting, where the white ring and
  // silver beam would vanish into the map.
  static Uint8List? _cachedDotLightBytes;
  static Uint8List? _cachedConeLightBytes;
  static Uint8List? _cachedCompositeLightBytes;
  static const Color _graphite = Color(0xFF3A3D43);

  /// Generates the precision location puck dot (topImage):
  /// - Graphite center dot
  /// - Crisp solid white ring
  /// - Subtle circular ambient glow and drop shadow
  /// - Specular highlight for 3D depth
  ///
  /// [forLightMap] adds a thin graphite outline around the white ring so it
  /// stays defined against a light map.
  static Future<Uint8List> generateMinimalPuckDotBytes({
    bool forLightMap = false,
  }) async {
    final cached = forLightMap ? _cachedDotLightBytes : _cachedDotBytes;
    if (cached != null) return cached;

    const double size = 96.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2);

    const double dotRadius = 15.0;
    const double ringStrokeWidth = 3.8;
    const double ringRadius = dotRadius + ringStrokeWidth / 2.0;

    // 1. Subtle drop shadow for ground contrast
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.40)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);
    canvas.drawCircle(
      Offset(center.dx, center.dy + 2.0),
      ringRadius + 2.0,
      shadowPaint,
    );

    // 2. Soft ambient luminous glow halo
    final glowPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.32)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8.0);
    canvas.drawCircle(center, ringRadius + 3.0, glowPaint);

    final silverGlowPaint = Paint()
      ..color = const Color(0x40C9CED6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12.0);
    canvas.drawCircle(center, ringRadius + 6.0, silverGlowPaint);

    // 3. Crisp white outer ring
    final ringPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringStrokeWidth;
    canvas.drawCircle(center, ringRadius, ringPaint);
    if (forLightMap) {
      canvas.drawCircle(
        center,
        ringRadius + ringStrokeWidth / 2 + 0.75,
        Paint()
          ..color = _graphite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    // 4. Graphite center dot with subtle radial gradient
    final dotGradient = ui.Gradient.radial(
      Offset(center.dx - 2.5, center.dy - 2.5),
      dotRadius,
      const [
        Color(0xFF6B7078), // Graphite highlight
        Color(0xFF3A3D43), // Graphite
        Color(0xFF1E2024), // Deep graphite edge
      ],
      const [0.0, 0.65, 1.0],
    );
    final dotPaint = Paint()
      ..shader = dotGradient
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, dotRadius + 0.5, dotPaint);

    // 5. Specular highlight
    final specularPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.38)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    canvas.drawCircle(
      Offset(center.dx - 4.5, center.dy - 4.5),
      3.5,
      specularPaint,
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    if (forLightMap) {
      _cachedDotLightBytes = bytes;
    } else {
      _cachedDotBytes = bytes;
    }
    return bytes;
  }

  /// Generates the translucent directional / bearing cone (bearingImage):
  /// - Forward flashlight beam pointing North (0° / -Y)
  /// - Soft feathered lateral edges
  /// - Radial opacity gradient fading smoothly from translucent silver to 0
  /// - Dual-pass beam (wide atmospheric cone + focused core beam)
  ///
  /// [forLightMap] paints the beam graphite instead of silver.
  static Future<Uint8List> generateMinimalPuckConeBytes({
    double headingDeg = 0,
    bool forLightMap = false,
  }) async {
    final cached = forLightMap ? _cachedConeLightBytes : _cachedConeBytes;
    if (headingDeg == 0 && cached != null) return cached;
    final tint = forLightMap ? _graphite : const Color(0xFFD9DEE5);

    const double size = 256.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2);

    if (headingDeg != 0) {
      // Rotate the whole beam around the puck center so callers that drive
      // bearing manually (bypassing the SDK's own puckBearing tracking) can
      // bake the rotation straight into the bitmap.
      canvas.translate(center.dx, center.dy);
      canvas.rotate(headingDeg * math.pi / 180.0);
      canvas.translate(-center.dx, -center.dy);
    }

    const double outerRadius = 104.0;
    const double spreadHalfAngle = 21.0 * math.pi / 180.0; // 42° total spread

    // A single, clean tapered beam (apex at the puck, rounded at the far
    // end) reads far clearer on a map than overlapping layers — closer to
    // the simple "flashlight" heading indicator used by Google/Apple Maps.
    final beamPath = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: outerRadius),
        -math.pi / 2.0 - spreadHalfAngle,
        2 * spreadHalfAngle,
        false,
      )
      ..close();

    final beamGradient = ui.Gradient.radial(
      center,
      outerRadius,
      [
        tint.withValues(alpha: 0.54), // at the puck
        tint.withValues(alpha: 0.33), // mid-beam
        tint.withValues(alpha: 0.10), // near the tip
        tint.withValues(alpha: 0), // fully transparent at the tip
      ],
      const [0.0, 0.45, 0.80, 1.0],
    );

    final beamPaint = Paint()
      ..shader = beamGradient
      ..style = PaintingStyle.fill
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    canvas.drawPath(beamPath, beamPaint);

    // Small apex highlight so the beam visually joins the puck instead of
    // starting with a hard edge right at its center.
    final apexPaint = Paint()
      ..color = forLightMap
          ? _graphite.withValues(alpha: 0.25)
          : const Color(0x40C9CED6)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.0);
    canvas.drawCircle(center, 16.0, apexPaint);

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    if (headingDeg == 0) {
      if (forLightMap) {
        _cachedConeLightBytes = bytes;
      } else {
        _cachedConeBytes = bytes;
      }
    }
    return bytes;
  }

  /// Generates a composite preview image (cone + dot) pointing North.
  static Future<Uint8List> generateMinimalCompositePuckBytes({
    bool forLightMap = false,
  }) async {
    final cached = forLightMap
        ? _cachedCompositeLightBytes
        : _cachedCompositeBytes;
    if (cached != null) return cached;

    const double size = 256.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2);

    // Draw the bearing cone
    final coneBytes = await generateMinimalPuckConeBytes(
      forLightMap: forLightMap,
    );
    final coneCodec = await ui.instantiateImageCodec(coneBytes);
    final coneFrame = await coneCodec.getNextFrame();
    canvas.drawImage(coneFrame.image, Offset.zero, Paint());

    // Draw the top dot centered
    final dotBytes = await generateMinimalPuckDotBytes(
      forLightMap: forLightMap,
    );
    final dotCodec = await ui.instantiateImageCodec(dotBytes);
    final dotFrame = await dotCodec.getNextFrame();
    final dotX = center.dx - dotFrame.image.width / 2.0;
    final dotY = center.dy - dotFrame.image.height / 2.0;
    canvas.drawImage(dotFrame.image, Offset(dotX, dotY), Paint());

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = byteData!.buffer.asUint8List();
    if (forLightMap) {
      _cachedCompositeLightBytes = bytes;
    } else {
      _cachedCompositeBytes = bytes;
    }
    return bytes;
  }

  /// Clears in-memory cached puck images (useful for testing or profile switches).
  static void clearCache() {
    _cache.clear();
    _cachedNavPointerBytes = null;
    _cachedDotBytes = null;
    _cachedConeBytes = null;
    _cachedCompositeBytes = null;
    _cachedDotLightBytes = null;
    _cachedConeLightBytes = null;
    _cachedCompositeLightBytes = null;
  }

  /// Generates a clean, minimal, navigation-style pointer (chevron) for Active Drive.
  /// Designed specifically for dark-mode automotive maps: high-contrast white casing,
  /// neutral white fill and aerodynamic delta geometry.
  static Future<Uint8List> generateNavigationPointerBytes() async {
    if (_cachedNavPointerBytes != null) {
      return _cachedNavPointerBytes!;
    }

    const double size = 96.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2);

    // Delta chevron path pointing North (0 deg / upwards)
    final path = Path();
    path.moveTo(center.dx, center.dy - 32); // Top tip
    path.lineTo(center.dx + 26, center.dy + 28); // Right wing tip
    path.lineTo(center.dx, center.dy + 17); // Inset notch
    path.lineTo(center.dx - 26, center.dy + 28); // Left wing tip
    path.close();

    // 1. Subtle drop shadow for separation against dark road geometry
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(path, shadowPaint);
    canvas.restore();

    // 2. High-contrast white border casing
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, borderPaint);

    // 3. Neutral high-contrast fill that matches the monochrome drive UI.
    final fillGradient = ui.Gradient.linear(
      Offset(center.dx, center.dy - 32),
      Offset(center.dx, center.dy + 28),
      const [Color(0xFFF7F7F7), Color(0xFFB8B8B8)],
    );
    final fillPaint = Paint()
      ..shader = fillGradient
      ..style = PaintingStyle.fill;
    canvas.drawPath(path, fillPaint);

    // 4. Subtle center spine highlight for 3D depth
    final spinePaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(center.dx, center.dy - 24),
      Offset(center.dx, center.dy + 16),
      spinePaint,
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    _cachedNavPointerBytes = byteData!.buffer.asUint8List();
    return _cachedNavPointerBytes!;
  }

  /// Generates a high-resolution retina PNG badge for the given map pin identity.
  static Future<Uint8List> generatePuckBytes(
    Map<String, String> identity,
  ) async {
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
    Uint8List sourceBytes;
    if (avatarId.startsWith('https://') || avatarId.startsWith('http://')) {
      final response = await http.get(Uri.parse(avatarId));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError('Could not load profile image');
      }
      sourceBytes = response.bodyBytes;
    } else {
      final assetPath = 'assets/avatars/$avatarId.jpeg';
      ByteData data;
      try {
        data = await rootBundle.load(assetPath);
      } catch (_) {
        data = await rootBundle.load('assets/avatars/img1.jpeg');
      }
      sourceBytes = data.buffer.asUint8List();
    }

    final codec = await ui.instantiateImageCodec(
      sourceBytes,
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

    // 1. Outer silver glow
    final glowPaint = Paint()
      ..color = const Color(0x99B8BEC8)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(center, radius + 2, glowPaint);

    // 2. White outer border ring
    final whiteRing = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;
    canvas.drawCircle(center, radius, whiteRing);

    // 3. Silver accent ring
    final silverRing = Paint()
      ..color = const Color(0xFFB8BEC8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawCircle(center, radius - 2, silverRing);

    // 4. Circular clip for avatar image
    final clipPath = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius - 3));
    canvas.save();
    canvas.clipPath(clipPath);

    // Fill dark background first
    final bgPaint = Paint()..color = const Color(0xFF161922);
    canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), bgPaint);

    // Draw the avatar image scaled into the circle
    final srcRect = Rect.fromLTWH(
      0,
      0,
      img.width.toDouble(),
      img.height.toDouble(),
    );
    final dstRect = Rect.fromCircle(center: center, radius: radius - 3);
    canvas.drawImageRect(
      img,
      srcRect,
      dstRect,
      Paint()..filterQuality = FilterQuality.high,
    );
    canvas.restore();

    // 5. Directional Heading Arrow Pip at top (North)
    final arrowPaint = Paint()
      ..color = const Color(0xFF3A3D43)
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
    final byteData = await finalImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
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
      ..color = const Color(0x99B8BEC8)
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
      ..color = const Color(0xFF3A3D43)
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
      text: TextSpan(text: emoji, style: const TextStyle(fontSize: 40)),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2,
      ),
    );

    final picture = recorder.endRecording();
    final finalImage = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await finalImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    return byteData!.buffer.asUint8List();
  }

  static Future<Uint8List> _generateVehicleSkinBadge(String skinId) async {
    const double size = 108.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, size, size));
    const center = Offset(size / 2, size / 2 + 2);
    const radius = 42.0;

    Color themeColor = const Color(0xFFB8BEC8);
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
      text: TextSpan(text: icon, style: const TextStyle(fontSize: 40)),
      textDirection: TextDirection.ltr,
    )..layout();
    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2,
      ),
    );

    final picture = recorder.endRecording();
    final finalImage = await picture.toImage(size.toInt(), size.toInt());
    final byteData = await finalImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    return byteData!.buffer.asUint8List();
  }

  /// Loads a car marker asset PNG and scales it down to at most [maxDimension]
  /// pixels on its longest edge so custom 2D markers match the built-in puck.
  static Future<Uint8List> loadCarMarkerBytes(
    String assetPath, {
    int maxDimension = 96,
  }) async {
    final cacheKey = 'car:$assetPath:$maxDimension';
    final cached = _cache[cacheKey];
    if (cached != null) return cached;
    final rawBytes = (await rootBundle.load(assetPath)).buffer.asUint8List();
    final normalized = await normalizeCarMarkerBytes(
      rawBytes,
      maxDimension: maxDimension,
    );
    _cache[cacheKey] = normalized;
    return normalized;
  }

  /// Normalizes 2D custom car PNG markers down to [maxDimension] px on their
  /// longest edge so they match the built-in puck footprint.
  static Future<Uint8List> normalizeCarMarkerBytes(
    Uint8List rawBytes, {
    int maxDimension = 96,
  }) async {
    final probe = await ui.instantiateImageCodec(rawBytes);
    final frame = await probe.getNextFrame();
    final w = frame.image.width;
    final h = frame.image.height;
    frame.image.dispose();
    probe.dispose();
    if (w <= maxDimension && h <= maxDimension) return rawBytes;

    final targetW = w >= h ? maxDimension : null;
    final targetH = h > w ? maxDimension : null;
    final scaledCodec = await ui.instantiateImageCodec(
      rawBytes,
      targetWidth: targetW,
      targetHeight: targetH,
    );
    final scaledFrame = await scaledCodec.getNextFrame();
    final byteData = await scaledFrame.image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    scaledFrame.image.dispose();
    scaledCodec.dispose();
    return byteData?.buffer.asUint8List() ?? rawBytes;
  }
}

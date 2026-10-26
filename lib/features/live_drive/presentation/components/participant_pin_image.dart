import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

/// Rasterizes the Drive Together participant pin (name pill above an avatar
/// dot) so it can be placed as a native map annotation, which the map engine
/// positions itself every frame instead of a Flutter overlay chasing the
/// camera.
///
/// The image is vertically symmetric around the dot's center, so the default
/// center anchor puts the dot — not the pill — exactly on the coordinate.
abstract final class ParticipantPinImage {
  static const int _maxCachedPins = 48;
  static final LinkedHashMap<String, Future<Uint8List>> _pins = LinkedHashMap();
  static final Map<String, Future<ui.Image>> _avatars = {};

  static Future<Uint8List> render({
    required String name,
    required String avatarId,
    required String statusText,
    required Color accent,
    required bool dimmed,
    required double pixelRatio,
  }) {
    final key =
        '$name|$avatarId|$statusText|${accent.toARGB32()}|$dimmed|$pixelRatio';
    final cached = _pins.remove(key);
    if (cached != null) {
      _pins[key] = cached;
      return cached;
    }
    final future = _draw(
      name: name,
      avatarId: avatarId,
      statusText: statusText,
      accent: accent,
      dimmed: dimmed,
      pixelRatio: pixelRatio,
    );
    _pins[key] = future;
    future.catchError((Object _) {
      _pins.remove(key);
      return Uint8List(0);
    });
    while (_pins.length > _maxCachedPins) {
      _pins.remove(_pins.keys.first);
    }
    return future;
  }

  static Future<ui.Image> _avatar(String avatarId) {
    return _avatars.putIfAbsent(avatarId, () async {
      Uint8List bytes;
      try {
        if (avatarId.startsWith('https://') || avatarId.startsWith('http://')) {
          final response = await http.get(Uri.parse(avatarId));
          if (response.statusCode < 200 || response.statusCode >= 300) {
            throw StateError('avatar ${response.statusCode}');
          }
          bytes = response.bodyBytes;
        } else {
          final id = avatarIds.contains(avatarId) ? avatarId : avatarIds.first;
          bytes = (await rootBundle.load(
            avatarAssetPath(id),
          )).buffer.asUint8List();
        }
      } catch (_) {
        bytes = (await rootBundle.load(
          avatarAssetPath(avatarIds.first),
        )).buffer.asUint8List();
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 64,
        targetHeight: 64,
      );
      return (await codec.getNextFrame()).image;
    });
  }

  static void _drawAvatar(
    Canvas canvas,
    ui.Image avatar,
    Offset center,
    double radius,
    bool dimmed,
  ) {
    final dst = Rect.fromCircle(center: center, radius: radius);
    canvas.save();
    canvas.clipPath(Path()..addOval(dst));
    canvas.drawImageRect(
      avatar,
      Rect.fromLTWH(0, 0, avatar.width.toDouble(), avatar.height.toDouble()),
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, dimmed ? 0.5 : 1),
    );
    canvas.restore();
  }

  static Future<Uint8List> _draw({
    required String name,
    required String avatarId,
    required String statusText,
    required Color accent,
    required bool dimmed,
    required double pixelRatio,
  }) async {
    final avatar = await _avatar(avatarId);

    // Logical pixels; the image is rendered at the device pixel ratio.
    const glow = 8.0;
    const pillHeight = 24.0;
    const pillPadH = 8.0;
    const pillAvatar = 16.0;
    const gapToDot = 3.0;
    const dotRadius = 8.5;

    final namePainter = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: dimmed ? Colors.white60 : Colors.white,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 110);
    final statusPainter = TextPainter(
      text: TextSpan(
        text: '· $statusText',
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();

    final pillWidth =
        pillPadH +
        pillAvatar +
        5 +
        namePainter.width +
        4 +
        statusPainter.width +
        pillPadH;
    final width = pillWidth + glow * 2;
    final dotCenterY = glow + pillHeight + gapToDot + dotRadius;
    final height = dotCenterY * 2;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);

    final pill = RRect.fromRectAndRadius(
      Rect.fromLTWH(glow, glow, pillWidth, pillHeight),
      const Radius.circular(8),
    );
    canvas.drawRRect(
      pill,
      Paint()
        ..color = accent.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(
      pill,
      Paint()..color = const Color(0xFF12151D).withValues(alpha: 0.95),
    );
    canvas.drawRRect(
      pill,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    var x = glow + pillPadH;
    const pillCenterY = glow + pillHeight / 2;
    _drawAvatar(
      canvas,
      avatar,
      Offset(x + pillAvatar / 2, pillCenterY),
      pillAvatar / 2,
      dimmed,
    );
    x += pillAvatar + 5;
    namePainter.paint(canvas, Offset(x, pillCenterY - namePainter.height / 2));
    x += namePainter.width + 4;
    statusPainter.paint(
      canvas,
      Offset(x, pillCenterY - statusPainter.height / 2),
    );

    final dotCenter = Offset(width / 2, dotCenterY);
    canvas.drawCircle(
      dotCenter,
      dotRadius,
      Paint()
        ..color = accent.withValues(alpha: 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawCircle(dotCenter, dotRadius, Paint()..color = accent);
    _drawAvatar(canvas, avatar, dotCenter, dotRadius - 1.5, dimmed);

    final image = await recorder.endRecording().toImage(
      (width * pixelRatio).ceil(),
      (height * pixelRatio).ceil(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }
}

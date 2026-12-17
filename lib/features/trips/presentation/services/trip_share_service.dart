import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Service responsible for rendering, capturing, and sharing TripRank trip cards.
class TripShareService {
  /// Captures image bytes directly from a [RepaintBoundary].
  static Future<Uint8List?> captureImageBytes({
    required GlobalKey repaintKey,
    double pixelRatio = 1.0,
  }) async {
    try {
      final context = repaintKey.currentContext;
      if (context == null) return null;
      final boundary = context.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;

      if (boundary.debugNeedsPaint) {
        await WidgetsBinding.instance.endOfFrame;
      }

      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      return byteData.buffer.asUint8List();
    } catch (e) {
      debugPrint('[TripShareService] capture error: $e');
      return null;
    }
  }

  /// Resolves a valid non-zero [Rect] anchor for iOS/iPadOS UIActivityViewController.
  static Rect? resolveShareOrigin(BuildContext? context) {
    if (context == null) return const Rect.fromLTWH(0, 0, 1, 1);
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.hasSize &&
        renderObject.size.width > 0 &&
        renderObject.size.height > 0) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }
    final size = MediaQuery.maybeSizeOf(context);
    if (size != null && size.width > 0 && size.height > 0) {
      return Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.85),
        width: 24,
        height: 24,
      );
    }
    return const Rect.fromLTWH(0, 0, 1, 1);
  }

  /// Captures the boundary, saves to a temporary PNG file, cleans up stale exports,
  /// and opens the OS native share sheet.
  static Future<bool> captureAndShare({
    required GlobalKey repaintKey,
    required String shareText,
    double pixelRatio = 1.0,
    Rect? sharePositionOrigin,
  }) async {
    final bytes = await captureImageBytes(
      repaintKey: repaintKey,
      pixelRatio: pixelRatio,
    );
    if (bytes == null || bytes.isEmpty) return false;

    try {
      final tempDir = await getTemporaryDirectory();
      await _cleanStaleShareFiles(tempDir);

      final file = File(
        '${tempDir.path}/triprank_share_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(bytes, flush: true);

      final result = await Share.shareXFiles(
        [XFile(file.path, mimeType: 'image/png')],
        text: shareText,
        sharePositionOrigin:
            sharePositionOrigin ?? const Rect.fromLTWH(0, 0, 1, 1),
      );

      return result.status == ShareResultStatus.success ||
          result.status == ShareResultStatus.dismissed;
    } catch (e) {
      debugPrint('[TripShareService] share error: $e');
      return false;
    }
  }

  /// Removes temporary trip share images older than 10 minutes to avoid bloating storage.
  static Future<void> _cleanStaleShareFiles(Directory tempDir) async {
    try {
      final now = DateTime.now();
      final entities = tempDir.listSync();
      for (final entity in entities) {
        if (entity is File &&
            entity.path.contains('triprank_share_') &&
            entity.path.endsWith('.png')) {
          final lastModified = await entity.lastModified();
          if (now.difference(lastModified) > const Duration(minutes: 10)) {
            await entity.delete();
          }
        }
      }
    } catch (_) {}
  }
}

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
    double pixelRatio = 2.0,
  }) async {
    try {
      final boundary =
          repaintKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) return null;

      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return null;

      return byteData.buffer.asUint8List();
    } catch (e) {
      debugPrint('[TripShareService] capture error: $e');
      return null;
    }
  }

  /// Captures the boundary, saves to a temporary PNG file, cleans up stale exports,
  /// and opens the OS native share sheet.
  static Future<bool> captureAndShare({
    required GlobalKey repaintKey,
    required String shareText,
    double pixelRatio = 2.0,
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
      await file.writeAsBytes(bytes);

      final result = await Share.shareXFiles([
        XFile(file.path),
      ], text: shareText);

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

import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';

/// Captures a widget rendered via a [RepaintBoundary] key and shares the
/// resulting PNG to social platforms.
class ShareCardGenerator {
  /// Capture image from a [RepaintBoundary] and share.
  static Future<void> captureAndShare({
    required GlobalKey repaintKey,
    required String shareText,
    double pixelRatio = 3.0,
  }) async {
    final boundary =
        repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;

    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return;

    final buffer = byteData.buffer.asUint8List();
    final tempDir = await getTemporaryDirectory();
    final file = File(
      '${tempDir.path}/trippulse_share_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(buffer);

    await Share.shareXFiles([XFile(file.path)], text: shareText);
  }

  /// Share to a specific platform by launching its URL scheme.
  static Future<void> shareToInstagram({required GlobalKey repaintKey}) async {
    await captureAndShare(
      repaintKey: repaintKey,
      shareText: 'Check out my driving stats on TripPulse AI! 🚗',
    );
  }

  static Future<void> shareToTikTok({required GlobalKey repaintKey}) async {
    await captureAndShare(
      repaintKey: repaintKey,
      shareText: 'My TripPulse AI driving score 🔥 #TripPulse #DriveSafe',
    );
  }

  static Future<void> shareToWhatsApp({required GlobalKey repaintKey}) async {
    await captureAndShare(
      repaintKey: repaintKey,
      shareText: 'Look at my driving stats from TripPulse AI! 🏆',
    );
  }

  static Future<void> shareToTwitter({required GlobalKey repaintKey}) async {
    await captureAndShare(
      repaintKey: repaintKey,
      shareText: 'Just finished a trip with @TripPulseAI! 🚀 #SmartDriving',
    );
  }
}

import 'package:flutter/material.dart';

/// Shared colors for the live-drive overlays (map buttons, bottom sheet,
/// finish popup) — the same neutral blacks and greys as the rest of the app
/// (black screens, #111111 cards, #222222 borders, #A3A3A3 secondary text).
abstract final class LiveDrivePalette {
  static const Color glass = Color(0xEE111111);
  static const Color glassBorder = Color(0xFF222222);
  static const Color sheet = Colors.black;
  static const Color card = Color(0xFF111111);
  static const Color cardBorder = Color(0xFF222222);
  static const Color divider = Color(0xFF222222);
  static const Color handle = Color(0xFF333333);
  static const Color label = Color(0xFFA3A3A3);
  static const Color icon = Color(0xB3FFFFFF);
  static const Color danger = Color(0xFFE5383B);

  static const List<BoxShadow> floatingShadow = [
    BoxShadow(color: Color(0x80000000), blurRadius: 14, offset: Offset(0, 4)),
  ];
}

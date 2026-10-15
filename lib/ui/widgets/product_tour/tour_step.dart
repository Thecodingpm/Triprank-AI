import 'package:flutter/material.dart';

enum TooltipPosition { auto, top, bottom }

class TourStep {
  /// Unique identifier for this step.
  final String id;

  /// GlobalKey of the UI element to spotlight.
  final GlobalKey targetKey;

  /// Title of the feature.
  final String title;

  /// 1-2 sentence description explaining the feature.
  final String description;

  /// Text for the action button (e.g., 'Next', 'Done', 'Got it').
  final String ctaText;

  /// Optional badge text (e.g. 'NEW', 'FEATURE', 'TIP').
  final String? badgeText;

  /// Preferred position of the tooltip relative to the spotlight.
  final TooltipPosition position;

  /// Padding around the spotlight cutout.
  final EdgeInsets spotlightPadding;

  /// Border radius of the spotlight cutout.
  final double borderRadius;

  /// Whether the spotlight should be a perfect circle.
  final bool isCircle;

  /// Custom badge color (defaults to amber/orange).
  final Color? badgeColor;

  const TourStep({
    required this.id,
    required this.targetKey,
    required this.title,
    required this.description,
    this.ctaText = 'Next',
    this.badgeText,
    this.position = TooltipPosition.auto,
    this.spotlightPadding = const EdgeInsets.all(8),
    this.borderRadius = 16,
    this.isCircle = false,
    this.badgeColor,
  });
}

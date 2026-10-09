import 'package:flutter/material.dart';

/// Design tokens and visual styling parameters for TripRank maps.
class TripMapTheme {
  /// Primary route color (high-contrast automotive cyan).
  final Color routeColor;

  /// Route line width in logical pixels.
  final double routeWidth;

  /// Route line opacity [0.0, 1.0].
  final double routeOpacity;

  /// Route glow / halo color.
  final Color routeGlowColor;

  /// Route glow width.
  final double routeGlowWidth;

  /// Start marker color.
  final Color startMarkerColor;

  /// End marker color.
  final Color endMarkerColor;

  /// Vehicle position indicator color.
  final Color vehicleColor;

  /// Vehicle marker scale multiplier.
  final double vehicleScale;

  /// Dark style URI for vector map providers.
  final String darkStyleUri;

  /// Light style URI if fallback is ever needed.
  final String lightStyleUri;

  const TripMapTheme({
    this.routeColor = const Color(0xFF4DB8FF), // Neon cyan
    this.routeWidth = 4.5,
    this.routeOpacity = 1.0,
    this.routeGlowColor = const Color(0x334DB8FF),
    this.routeGlowWidth = 10.0,
    this.startMarkerColor = const Color(0xFF00E676), // Electric green
    this.endMarkerColor = const Color(0xFFFF5252), // Bright red
    this.vehicleColor = const Color(0xFF4DB8FF),
    this.vehicleScale = 1.0,
    this.darkStyleUri = 'mapbox://styles/mapbox/dark-v11',
    this.lightStyleUri = 'mapbox://styles/mapbox/light-v11',
  });

  /// Default automotive dark theme.
  static const TripMapTheme automotiveDark = TripMapTheme();
}

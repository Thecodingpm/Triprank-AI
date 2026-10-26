import 'package:flutter/material.dart';
import 'map_models.dart';

/// Design tokens and visual styling parameters for TripRank maps.
class TripMapTheme {
  /// Primary route color.
  final Color routeColor;

  /// Route line width in logical pixels.
  final double routeWidth;

  /// Route line opacity [0.0, 1.0].
  final double routeOpacity;

  /// Route glow / halo color.
  final Color routeGlowColor;

  /// Route glow width.
  final double routeGlowWidth;

  /// Outer casing / shadow layer color for separation against dark base roads.
  final Color outerRouteColor;

  /// Outer casing width in logical pixels.
  final double outerRouteWidth;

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

  /// Whether to hide road/street/place labels and POIs (for preview cards).
  final bool hideLabels;

  /// Whether user map interactions (pan, zoom, rotate, pitch) are enabled.
  final bool isInteractive;

  /// Whether to display SDK scale bar.
  final bool showScaleBar;

  /// Whether to display SDK compass.
  final bool showCompass;

  /// Whether to display live vehicle puck / user location.
  final bool showLocationPuck;

  /// Whether to display subtle start & end markers along the route.
  final bool showStartEndMarkers;

  /// Whether to use the sleek navigation pointer/chevron for own vehicle puck
  /// instead of user avatar / emoji pin identity.
  final bool useNavigationPointer;

  /// Whether to display Mapbox logo ornament.
  final bool showLogo;

  /// Whether to display Mapbox attribution (i) button ornament.
  final bool showAttribution;

  /// Config for the Mapbox Standard style's `basemap` import (e.g.
  /// `lightPreset`, `show3dObjects`), applied once the style loads. Ignored
  /// by classic styles such as dark-v11.
  final Map<String, Object> basemapConfig;

  /// When set, the route line is colored by recorded speed instead of a
  /// single flat [routeColor] — each point's speed is matched to the
  /// highest-threshold band it meets or exceeds (sorted ascending by
  /// [SpeedColorBand.minKmh]). Requires the Mapbox provider and a matching
  /// per-point `speedsKmh` list passed to `setRoute`; ignored otherwise.
  final List<SpeedColorBand>? speedColorBands;

  const TripMapTheme({
    this.routeColor = const Color(0xFF4DB8FF), // Neon cyan (telemetry default)
    this.routeWidth = 4.5,
    this.routeOpacity = 1.0,
    this.routeGlowColor = const Color(0x334DB8FF),
    this.routeGlowWidth = 10.0,
    this.outerRouteColor = const Color(0x00000000),
    this.outerRouteWidth = 0.0,
    this.startMarkerColor = const Color(0xFF00E676), // Electric green
    this.endMarkerColor = const Color(0xFFFF5252), // Bright red
    this.vehicleColor = const Color(0xFF4DB8FF),
    this.vehicleScale = 1.0,
    this.darkStyleUri = 'mapbox://styles/mapbox/dark-v11',
    this.lightStyleUri = 'mapbox://styles/mapbox/light-v11',
    this.hideLabels = false,
    this.isInteractive = true,
    this.showScaleBar = false,
    this.showCompass = false,
    this.showLocationPuck = true,
    this.showStartEndMarkers = true,
    this.useNavigationPointer = false,
    this.showLogo = false,
    this.showAttribution = false,
    this.speedColorBands,
    this.basemapConfig = const {},
  });

  /// Default automotive dark theme.
  static const TripMapTheme automotiveDark = TripMapTheme();

  TripMapTheme copyWith({
    Color? routeColor,
    double? routeWidth,
    double? routeOpacity,
    Color? routeGlowColor,
    double? routeGlowWidth,
    Color? outerRouteColor,
    double? outerRouteWidth,
    Color? startMarkerColor,
    Color? endMarkerColor,
    Color? vehicleColor,
    double? vehicleScale,
    String? darkStyleUri,
    String? lightStyleUri,
    bool? hideLabels,
    bool? isInteractive,
    bool? showScaleBar,
    bool? showCompass,
    bool? showLocationPuck,
    bool? showStartEndMarkers,
    bool? useNavigationPointer,
    bool? showLogo,
    bool? showAttribution,
    List<SpeedColorBand>? speedColorBands,
    Map<String, Object>? basemapConfig,
  }) {
    return TripMapTheme(
      routeColor: routeColor ?? this.routeColor,
      routeWidth: routeWidth ?? this.routeWidth,
      routeOpacity: routeOpacity ?? this.routeOpacity,
      routeGlowColor: routeGlowColor ?? this.routeGlowColor,
      routeGlowWidth: routeGlowWidth ?? this.routeGlowWidth,
      outerRouteColor: outerRouteColor ?? this.outerRouteColor,
      outerRouteWidth: outerRouteWidth ?? this.outerRouteWidth,
      startMarkerColor: startMarkerColor ?? this.startMarkerColor,
      endMarkerColor: endMarkerColor ?? this.endMarkerColor,
      vehicleColor: vehicleColor ?? this.vehicleColor,
      vehicleScale: vehicleScale ?? this.vehicleScale,
      darkStyleUri: darkStyleUri ?? this.darkStyleUri,
      lightStyleUri: lightStyleUri ?? this.lightStyleUri,
      hideLabels: hideLabels ?? this.hideLabels,
      isInteractive: isInteractive ?? this.isInteractive,
      showScaleBar: showScaleBar ?? this.showScaleBar,
      showCompass: showCompass ?? this.showCompass,
      showLocationPuck: showLocationPuck ?? this.showLocationPuck,
      showStartEndMarkers: showStartEndMarkers ?? this.showStartEndMarkers,
      useNavigationPointer: useNavigationPointer ?? this.useNavigationPointer,
      showLogo: showLogo ?? this.showLogo,
      showAttribution: showAttribution ?? this.showAttribution,
      speedColorBands: speedColorBands ?? this.speedColorBands,
      basemapConfig: basemapConfig ?? this.basemapConfig,
    );
  }
}

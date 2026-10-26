import 'package:flutter/material.dart';
import 'map_models.dart';
import 'trip_map_theme.dart';

/// Dedicated styling and asset configuration for the Dashboard Latest Drive
/// route preview.
///
/// Ensures the map is a quiet, automotive-dark canvas where the recorded
/// amber route is the dominant visual element, free from street names,
/// POI labels, city names, and UI clutter.
abstract final class TripPreviewMapStyle {
  /// TripRank signature amber / gold accent.
  static const Color amberAccent = Color(0xFFFFB800);

  /// Subtle dark casing color for route separation from dark roads.
  static const Color routeCasingColor = Color(0xDD000000);

  /// Mapbox dark style URI.
  static const String mapboxDarkStyleUri = 'mapbox://styles/mapbox/dark-v11';

  /// Raster tile template for clean dark map with ZERO text/labels.
  /// CartoDB Dark Matter (No Labels) provides dark road geometry and subtle land
  /// footprints without any street names, city names, or POI text.
  static const String rasterDarkNoLabels =
      'https://a.basemaps.cartocdn.com/rastertiles/dark_nolabels/{z}/{x}/{y}@2x.png';

  /// Fastly fallback for raster dark no-labels tiles.
  static const String rasterDarkNoLabelsFallback =
      'https://cartodb-basemaps-a.global.ssl.fastly.net/dark_nolabels/{z}/{x}/{y}.png';

  /// Route colored by recorded speed instead of a single flat tone — cool
  /// (slow/city) through warm (fast/highway), each band matched by a point's
  /// speed meeting or exceeding its threshold. Thresholds target everyday
  /// road driving, not track-day numbers.
  static const List<SpeedColorBand> speedBands = [
    SpeedColorBand(minKmh: 0, color: Color(0xFF2DD4BF)), // Teal — slow/city
    SpeedColorBand(minKmh: 30, color: Color(0xFF4ADE80)), // Green — moderate
    SpeedColorBand(minKmh: 60, color: Color(0xFFF5A623)), // Amber — brisk
    SpeedColorBand(minKmh: 100, color: Color(0xFFEF4444)), // Red — fast
  ];

  /// Dedicated theme for the Dashboard Latest Drive preview card.
  static const TripMapTheme previewTheme = TripMapTheme(
    routeColor: amberAccent,
    routeWidth: 5.0,
    routeOpacity: 1.0,
    routeGlowColor: Color(0x33FFB800),
    routeGlowWidth: 8.0,
    outerRouteColor: routeCasingColor,
    outerRouteWidth: 7.5,
    startMarkerColor: Colors.white,
    endMarkerColor: amberAccent,
    hideLabels: true,
    isInteractive: false,
    showScaleBar: false,
    showCompass: false,
    showLocationPuck: false,
    speedColorBands: speedBands,
  );
}

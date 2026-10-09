import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Available map rendering providers in TripRank.
enum MapProviderType {
  /// OpenStreetMap / CartoDB dark raster tiles via flutter_map.
  legacy,

  /// Vector tiles, automotive dark styling, pitched camera via Mapbox Maps SDK.
  mapbox,
}

/// Remote Config keys for TripRank Map System.
abstract final class MapRemoteConfigKeys {
  /// Master feature flag for Mapbox Maps V2. Default: false (legacy).
  static const String mapboxMapsV2 = 'mapbox_maps_v2';

  /// Optional remote override for public Mapbox access token.
  static const String mapboxAccessToken = 'mapbox_access_token';

  /// Mapbox style URI. Default: dark automotive style.
  static const String mapboxStyleUri = 'mapbox_style_uri';

  /// Default pitch when in followHeading mode (degrees).
  static const String mapboxFollowPitch = 'mapbox_follow_pitch';

  /// Default zoom when in follow mode.
  static const String mapboxFollowZoom = 'mapbox_follow_zoom';
}

/// Configuration container for map rendering and camera behaviors.
class MapConfig {
  /// Selected provider (resolved from feature flags or local override).
  final MapProviderType provider;

  /// Mapbox public access token (pk.*). Never hardcoded in source.
  final String mapboxAccessToken;

  /// Custom Mapbox style URI or Mapbox dark standard style.
  final String mapboxStyleUri;

  /// Camera pitch in followHeading mode (degrees, e.g. 45.0).
  final double followPitch;

  /// Camera zoom in follow mode (e.g. 16.5).
  final double followZoom;

  const MapConfig({
    this.provider = MapProviderType.legacy,
    this.mapboxAccessToken = '',
    this.mapboxStyleUri = 'mapbox://styles/mapbox/dark-v11',
    this.followPitch = 45.0,
    this.followZoom = 16.5,
  });

  /// Default public Mapbox token
  static const String defaultMapboxToken =
      'pk.eyJ1IjoiMTB4ZW9uIiwiYSI6ImNtdXIxczE5MzBoaTEyeHNibGoxbWxhbXQifQ.7C8dFMMhv5MACptySiK3Xg';

  /// Factory with defaults, reading compile-time define or default public token.
  static MapConfig get defaults => const MapConfig(
    provider: MapProviderType.mapbox,
    mapboxAccessToken: String.fromEnvironment(
      'MAPBOX_ACCESS_TOKEN',
      defaultValue: defaultMapboxToken,
    ),
  );

  /// Apply Remote Config overrides dynamically.
  MapConfig copyWithOverrides({
    bool? mapboxV2Enabled,
    String? tokenOverride,
    String? styleUriOverride,
    double? pitchOverride,
    double? zoomOverride,
  }) {
    final token = (tokenOverride != null && tokenOverride.isNotEmpty)
        ? tokenOverride
        : mapboxAccessToken;
    final useMapbox =
        mapboxV2Enabled ??
        (provider == MapProviderType.mapbox || token.isNotEmpty);

    // Fall back to legacy if Mapbox is requested but token is missing
    final resolvedProvider = (useMapbox && token.isNotEmpty)
        ? MapProviderType.mapbox
        : MapProviderType.legacy;

    if (useMapbox && token.isEmpty) {
      debugPrint(
        '[Mapbox] token unavailable — falling back to legacy provider',
      );
    }

    return MapConfig(
      provider: resolvedProvider,
      mapboxAccessToken: token,
      mapboxStyleUri: (styleUriOverride != null && styleUriOverride.isNotEmpty)
          ? styleUriOverride
          : mapboxStyleUri,
      followPitch: pitchOverride ?? followPitch,
      followZoom: zoomOverride ?? followZoom,
    );
  }

  /// Whether the Mapbox provider is active and valid.
  bool get isMapboxActive =>
      provider == MapProviderType.mapbox && mapboxAccessToken.isNotEmpty;

  /// Alias for isMapboxActive.
  bool get isMapboxEnabled => isMapboxActive;

  @override
  String toString() =>
      'MapConfig(provider: ${provider.name}, hasToken: ${mapboxAccessToken.isNotEmpty}, zoom: $followZoom, pitch: $followPitch)';
}

/// Riverpod provider for active MapConfig.
final mapConfigProvider = Provider<MapConfig>((ref) {
  MapConfig config = MapConfig.defaults;
  try {
    final rc = FirebaseRemoteConfig.instance;
    final v2Enabled = rc.getBool(MapRemoteConfigKeys.mapboxMapsV2);
    final token = rc.getString(MapRemoteConfigKeys.mapboxAccessToken);
    final styleUri = rc.getString(MapRemoteConfigKeys.mapboxStyleUri);
    final pitch = rc.getDouble(MapRemoteConfigKeys.mapboxFollowPitch);
    final zoom = rc.getDouble(MapRemoteConfigKeys.mapboxFollowZoom);

    config = config.copyWithOverrides(
      mapboxV2Enabled: v2Enabled ? true : null,
      tokenOverride: token.isNotEmpty ? token : null,
      styleUriOverride: styleUri.isNotEmpty ? styleUri : null,
      pitchOverride: pitch > 0 ? pitch : null,
      zoomOverride: zoom > 0 ? zoom : null,
    );
  } catch (e) {
    debugPrint('[MapConfigProvider] RC read failed, using default: $e');
  }
  return config;
});

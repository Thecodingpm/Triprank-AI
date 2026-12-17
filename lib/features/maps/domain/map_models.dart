import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Provider-agnostic geographical coordinate.
class MapCoordinate {
  final double latitude;
  final double longitude;

  const MapCoordinate(this.latitude, this.longitude);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapCoordinate &&
          runtimeType == other.runtimeType &&
          latitude == other.latitude &&
          longitude == other.longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'MapCoordinate($latitude, $longitude)';

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
  };

  factory MapCoordinate.fromJson(Map<String, dynamic> json) => MapCoordinate(
    (json['latitude'] as num).toDouble(),
    (json['longitude'] as num).toDouble(),
  );
}

/// Provider-agnostic camera state.
class MapCameraState {
  final MapCoordinate center;
  final double zoom;
  final double bearing;
  final double pitch;

  const MapCameraState({
    required this.center,
    this.zoom = 16.0,
    this.bearing = 0.0,
    this.pitch = 0.0,
  });

  MapCameraState copyWith({
    MapCoordinate? center,
    double? zoom,
    double? bearing,
    double? pitch,
  }) {
    return MapCameraState(
      center: center ?? this.center,
      zoom: zoom ?? this.zoom,
      bearing: bearing ?? this.bearing,
      pitch: pitch ?? this.pitch,
    );
  }

  @override
  String toString() =>
      'MapCameraState(center: $center, zoom: $zoom, bearing: $bearing, pitch: $pitch)';
}

/// Camera follow modes for driving telemetry.
enum MapCameraMode {
  /// User or UI controls camera position freely; auto-follow is disabled.
  free,

  /// Camera centers on the vehicle without changing bearing or pitch.
  follow,

  /// Camera follows vehicle position, rotates with vehicle heading, and tilts with pitch.
  followHeading,
}

/// Styling configuration for route lines on the map.
class MapRouteStyle {
  final Color color;
  final double width;
  final double opacity;
  final Color? glowColor;
  final double glowWidth;

  const MapRouteStyle({
    this.color = const Color(0xFF4DB8FF), // Neon cyan
    this.width = 4.5,
    this.opacity = 1.0,
    this.glowColor = const Color(0x334DB8FF),
    this.glowWidth = 10.0,
  });

  /// Default automotive dark style
  static const MapRouteStyle automotiveCyan = MapRouteStyle();
}

/// Vehicle position, bearing, and speed for map marker rendering and smoothing.
class MapVehicleState {
  final MapCoordinate position;
  final double bearing;
  final double speedKmh;

  const MapVehicleState({
    required this.position,
    this.bearing = 0.0,
    this.speedKmh = 0.0,
  });

  MapVehicleState copyWith({
    MapCoordinate? position,
    double? bearing,
    double? speedKmh,
  }) {
    return MapVehicleState(
      position: position ?? this.position,
      bearing: bearing ?? this.bearing,
      speedKmh: speedKmh ?? this.speedKmh,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapVehicleState &&
          runtimeType == other.runtimeType &&
          position == other.position &&
          bearing == other.bearing &&
          speedKmh == other.speedKmh;

  @override
  int get hashCode => Object.hash(position, bearing, speedKmh);

  @override
  String toString() =>
      'MapVehicleState(pos: $position, bearing: $bearing°, speed: ${speedKmh.toStringAsFixed(1)} km/h)';
}

/// Bounding box for fitting routes or views.
class MapBounds {
  final MapCoordinate southWest;
  final MapCoordinate northEast;

  const MapBounds({required this.southWest, required this.northEast});

  /// Computes bounds from a list of points. Handles 0, 1, or many points safely.
  static MapBounds? fromPoints(List<MapCoordinate> points) {
    if (points.isEmpty) return null;

    if (points.length == 1) {
      final p = points.first;
      // Slight delta so bounding box has non-zero area
      const delta = 0.005; // ~500m
      return MapBounds(
        southWest: MapCoordinate(p.latitude - delta, p.longitude - delta),
        northEast: MapCoordinate(p.latitude + delta, p.longitude + delta),
      );
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;

    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    // Ensure non-zero bounding box for coincident points
    if ((maxLat - minLat).abs() < 1e-6) {
      minLat -= 0.002;
      maxLat += 0.002;
    }
    if ((maxLng - minLng).abs() < 1e-6) {
      minLng -= 0.002;
      maxLng += 0.002;
    }

    return MapBounds(
      southWest: MapCoordinate(minLat, minLng),
      northEast: MapCoordinate(maxLat, maxLng),
    );
  }

  double get minLatitude => southWest.latitude;
  double get maxLatitude => northEast.latitude;
  double get minLongitude => southWest.longitude;
  double get maxLongitude => northEast.longitude;

  MapCoordinate get center => MapCoordinate(
    (southWest.latitude + northEast.latitude) / 2,
    (southWest.longitude + northEast.longitude) / 2,
  );

  /// Computes bounds from coordinates, returning zero bounds if empty.
  static MapBounds fromCoordinates(List<MapCoordinate> points) {
    if (points.isEmpty) {
      return const MapBounds(
        southWest: MapCoordinate(0, 0),
        northEast: MapCoordinate(0, 0),
      );
    }
    return fromPoints(points)!;
  }

  @override
  String toString() => 'MapBounds(SW: $southWest, NE: $northEast)';
}

/// One color band in a speed-colored route line (see
/// [MapRouteStyle]/`TripMapTheme.speedColorBands`). A point's speed is
/// matched to the highest [minKmh] threshold it meets or exceeds.
class SpeedColorBand {
  final double minKmh;
  final Color color;

  const SpeedColorBand({required this.minKmh, required this.color});
}

/// Category of driving event for map markers.
enum MapEventType { hardBrake, hardAcceleration, sharpTurn, other }

/// Provider-agnostic marker representing a driving telemetry event on the map.
class MapEventMarker {
  final String id;
  final MapCoordinate coordinate;
  final MapEventType type;
  final String title;
  final String? subtitle;
  final double? intensity;
  final DateTime? timestamp;

  const MapEventMarker({
    required this.id,
    required this.coordinate,
    required this.type,
    required this.title,
    this.subtitle,
    this.intensity,
    this.timestamp,
  });
}

/// Provider-agnostic custom widget marker anchored to a geographical coordinate.
class MapCustomMarker {
  final String id;
  final MapCoordinate coordinate;
  final Widget child;
  final double width;
  final double height;
  final Alignment alignment;

  const MapCustomMarker({
    required this.id,
    required this.coordinate,
    required this.child,
    this.width = 48.0,
    this.height = 48.0,
    this.alignment = Alignment.center,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MapCustomMarker &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          coordinate == other.coordinate;

  @override
  int get hashCode => Object.hash(id, coordinate);
}

/// A marker rendered by the map engine's own native annotation layer
/// (Mapbox PointAnnotation) instead of as a repositioned Flutter overlay.
///
/// Once placed, the native renderer owns on-screen positioning entirely —
/// it tracks camera pan/zoom/rotate every frame with no Dart-side
/// reprojection involved, the same way the real GPS location puck always
/// has. Use this for a marker at an arbitrary (non-device-GPS) coordinate,
/// such as a developer-set mock location, where the native puck itself
/// can't be used because it's hardwired to the OS's real GPS.
class NativeMapMarker {
  final String id;
  final MapCoordinate coordinate;
  final Uint8List image;
  final double iconSize;
  final double rotationDeg;

  /// Optional live heading source (e.g. the device compass). When set, the
  /// native annotation's rotation is driven directly from this listenable,
  /// throttled, decoupled from the parent widget's own rebuild cycle — the
  /// same reason the Flutter-overlay marker this replaces used a scoped
  /// ValueListenableBuilder instead of rebuilding on every compass tick.
  /// [rotationDeg] is only the initial/fallback value when this is set.
  final ValueListenable<double>? rotationListenable;

  /// Excluded from equality: a fresh closure every build must not count as a
  /// marker change.
  final VoidCallback? onTap;

  /// Whether position changes animate (friends' sparse fixes). Off for a
  /// marker whose position is already smoothed every frame, such as the
  /// user's own vehicle.
  final bool glide;

  const NativeMapMarker({
    required this.id,
    required this.coordinate,
    required this.image,
    this.iconSize = 1.0,
    this.rotationDeg = 0,
    this.rotationListenable,
    this.onTap,
    this.glide = true,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NativeMapMarker &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          coordinate == other.coordinate &&
          rotationDeg == other.rotationDeg &&
          iconSize == other.iconSize &&
          identical(image, other.image);

  @override
  int get hashCode => Object.hash(
    id,
    coordinate,
    rotationDeg,
    iconSize,
    identityHashCode(image),
  );
}

/// Additional 3D `.glb` vehicle marker rendered alongside the main vehicle
/// (e.g. friends or Drive Together teammates on the map).
class Extra3dVehicleMarker {
  final String id;
  final MapCoordinate coordinate;
  final double bearing;
  final String modelAssetPath;

  const Extra3dVehicleMarker({
    required this.id,
    required this.coordinate,
    required this.bearing,
    required this.modelAssetPath,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Extra3dVehicleMarker &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          coordinate == other.coordinate &&
          bearing == other.bearing &&
          modelAssetPath == other.modelAssetPath;

  @override
  int get hashCode => Object.hash(id, coordinate, bearing, modelAssetPath);
}

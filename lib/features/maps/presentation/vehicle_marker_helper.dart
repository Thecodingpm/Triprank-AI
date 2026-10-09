import '../domain/map_models.dart';

/// Utilities for smoothing vehicle position and heading transitions on the map.
class VehicleMarkerHelper {
  /// Interpolates between two heading angles (degrees) using the shortest angular path.
  ///
  /// Correctly handles the 359° → 1° transition across North without spinning
  /// the vehicle marker 358° in reverse.
  static double interpolateHeading(double fromDeg, double toDeg, double t) {
    final a = (fromDeg % 360 + 360) % 360;
    final b = (toDeg % 360 + 360) % 360;

    var diff = b - a;
    if (diff > 180) {
      diff -= 360;
    } else if (diff < -180) {
      diff += 360;
    }

    final result = a + diff * t.clamp(0.0, 1.0);
    return (result % 360 + 360) % 360;
  }

  /// Linear interpolation between two coordinates.
  static MapCoordinate interpolateCoordinate(
    MapCoordinate from,
    MapCoordinate to,
    double t,
  ) {
    final clampedT = t.clamp(0.0, 1.0);
    return MapCoordinate(
      from.latitude + (to.latitude - from.latitude) * clampedT,
      from.longitude + (to.longitude - from.longitude) * clampedT,
    );
  }

  /// Calculates the shortest angular difference between two bearings in [-180, 180].
  static double angularDistance(double a, double b) {
    final diff = ((b - a + 180) % 360) - 180;
    return diff < -180 ? diff + 360 : diff;
  }

  /// Alias for angularDistance.
  static double shortestAngularDifference(double a, double b) =>
      angularDistance(a, b);
}

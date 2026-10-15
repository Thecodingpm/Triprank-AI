import 'dart:math' as math;

import '../domain/map_models.dart';
import 'vehicle_marker_helper.dart';

/// Provider-neutral vehicle interpolation adapted from flutter_animarker's
/// BSD-3-Clause `SphericalUtil` and angle interpolation approach.
///
/// Source: https://github.com/gauris26/flutter_animarker
/// Copyright 2021 Gauris Javier. See THIRD_PARTY_NOTICES.md.
class VehicleMotionInterpolator {
  const VehicleMotionInterpolator._();

  static MapVehicleState interpolate(
    MapVehicleState begin,
    MapVehicleState end,
    double progress,
  ) {
    final t = progress.clamp(0.0, 1.0);
    return MapVehicleState(
      position: interpolateCoordinate(begin.position, end.position, t),
      bearing: VehicleMarkerHelper.interpolateHeading(
        begin.bearing,
        end.bearing,
        t,
      ),
      speedKmh: begin.speedKmh + ((end.speedKmh - begin.speedKmh) * t),
    );
  }

  /// Great-circle interpolation avoids distortion and longitude wrap jumps.
  static MapCoordinate interpolateCoordinate(
    MapCoordinate begin,
    MapCoordinate end,
    double progress,
  ) {
    final t = progress.clamp(0.0, 1.0);
    if (t <= 0) return begin;
    if (t >= 1) return end;

    final fromLat = _radians(begin.latitude);
    final fromLng = _radians(begin.longitude);
    final toLat = _radians(end.latitude);
    final toLng = _radians(end.longitude);
    final cosFromLat = math.cos(fromLat);
    final cosToLat = math.cos(toLat);

    final x1 = cosFromLat * math.cos(fromLng);
    final y1 = cosFromLat * math.sin(fromLng);
    final z1 = math.sin(fromLat);
    final x2 = cosToLat * math.cos(toLng);
    final y2 = cosToLat * math.sin(toLng);
    final z2 = math.sin(toLat);
    final dot = (x1 * x2 + y1 * y2 + z1 * z2).clamp(-1.0, 1.0);
    final angle = math.acos(dot);
    final sinAngle = math.sin(angle);

    if (sinAngle.abs() < 1e-6) {
      return MapCoordinate(
        begin.latitude + ((end.latitude - begin.latitude) * t),
        begin.longitude + ((end.longitude - begin.longitude) * t),
      );
    }

    final a = math.sin((1 - t) * angle) / sinAngle;
    final b = math.sin(t * angle) / sinAngle;
    final x = a * x1 + b * x2;
    final y = a * y1 + b * y2;
    final z = a * z1 + b * z2;
    return MapCoordinate(
      _degrees(math.atan2(z, math.sqrt(x * x + y * y))),
      _degrees(math.atan2(y, x)),
    );
  }

  static double _radians(double degrees) => degrees * math.pi / 180.0;
  static double _degrees(double radians) => radians * 180.0 / math.pi;
}

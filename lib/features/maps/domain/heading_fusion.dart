import 'dart:math' as math;

/// Normalises [degrees] into the range [0, 360).
double normalizeDegrees(double degrees) => ((degrees % 360) + 360) % 360;

/// Signed shortest rotation from [from] to [to] in the range [-180, 180].
double shortestAngleDelta(double from, double to) {
  var diff = normalizeDegrees(to) - normalizeDegrees(from);
  if (diff > 180) diff -= 360;
  if (diff < -180) diff += 360;
  return diff;
}

const List<String> _cardinal16 = [
  'N',
  'NNE',
  'NE',
  'ENE',
  'E',
  'ESE',
  'SE',
  'SSE',
  'S',
  'SSW',
  'SW',
  'WSW',
  'W',
  'WNW',
  'NW',
  'NNW',
];

/// Converts a true-north heading into a compass label.
///
/// With [eightPoint] true the result is one of N, NE, E, SE, S, SW, W, NW,
/// otherwise the full 16-point wind rose (NNE, ENE, ...).
String cardinalLabel(double degrees, {bool eightPoint = true}) {
  final d = normalizeDegrees(degrees);
  if (eightPoint) {
    const names = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return names[((d + 22.5) ~/ 45) % 8];
  }
  return _cardinal16[((d + 11.25) ~/ 22.5) % 16];
}

/// Circular (angle-safe) exponential smoother.
///
/// Averaging raw degrees breaks at the 359° → 1° wrap. This smoother keeps a
/// unit vector instead, so the result always takes the short way round.
class CircularSmoother {
  double? _x;
  double? _y;

  double? get value => _x == null
      ? null
      : normalizeDegrees(math.atan2(_y!, _x!) * 180 / math.pi);

  void reset() {
    _x = null;
    _y = null;
  }

  /// Feeds a new sample. [alpha] is the weight of the new sample (0..1].
  double update(double degrees, double alpha) {
    final rad = degrees * math.pi / 180;
    final sx = math.cos(rad);
    final sy = math.sin(rad);
    if (_x == null) {
      _x = sx;
      _y = sy;
    } else {
      final a = alpha.clamp(0.0, 1.0);
      _x = _x! + (sx - _x!) * a;
      _y = _y! + (sy - _y!) * a;
    }
    return value!;
  }
}

/// Fuses the device compass with the GPS course of travel.
///
/// * Standing still or crawling, GPS course is meaningless, so the compass
///   (true north, from the phone's magnetometer) drives the heading. This is
///   what makes the pointer follow the phone when you turn it.
/// * At driving speed, GPS course is far more reliable than a phone compass
///   inside a metal car, so it takes over.
/// * In between, the two are blended along the shortest arc.
class HeadingFusion {
  HeadingFusion({this.compassOnlyBelowKmh = 5.0, this.gpsOnlyAboveKmh = 12.0})
    : assert(gpsOnlyAboveKmh > compassOnlyBelowKmh);

  final double compassOnlyBelowKmh;
  final double gpsOnlyAboveKmh;

  double? compassDeg;
  double? gpsCourseDeg;
  double speedKmh = 0;

  /// Weight given to GPS course for the current speed (0 = compass only).
  double get gpsWeight {
    if (gpsCourseDeg == null) return 0;
    final t =
        (speedKmh - compassOnlyBelowKmh) /
        (gpsOnlyAboveKmh - compassOnlyBelowKmh);
    return t.clamp(0.0, 1.0);
  }

  /// Fused true-north heading in degrees, or null when no source is available.
  double? get heading {
    final compass = compassDeg;
    final gps = gpsCourseDeg;
    if (compass == null && gps == null) return null;
    if (compass == null) return normalizeDegrees(gps!);
    if (gps == null) return normalizeDegrees(compass);
    final w = gpsWeight;
    if (w <= 0) return normalizeDegrees(compass);
    if (w >= 1) return normalizeDegrees(gps);
    return normalizeDegrees(compass + shortestAngleDelta(compass, gps) * w);
  }
}

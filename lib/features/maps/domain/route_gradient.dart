import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'map_models.dart';

/// How to paint a route line from per-point colors: a single [flat] color
/// when every point agrees, otherwise a Mapbox `line-gradient` expression.
class RouteColorStyle {
  final Color? flat;
  final List<Object>? gradient;

  const RouteColorStyle.flat(Color this.flat) : gradient = null;
  const RouteColorStyle.gradient(List<Object> this.gradient) : flat = null;
}

/// No real, continuously recorded drive has consecutive fixes this far
/// apart; the route line breaks there, and `line-progress` gradients are
/// undefined across a break, so such routes fall back to a flat color.
const double routeGapBreakMeters = 1000;

/// Per-point colors for speed visualization, from ascending-or-not bands.
List<Color> colorsForSpeeds(
  List<double> speedsKmh,
  List<SpeedColorBand> bands,
) {
  final sorted = [...bands]..sort((a, b) => a.minKmh.compareTo(b.minKmh));
  return [
    for (final speed in speedsKmh)
      sorted
          .lastWhere((band) => speed >= band.minKmh, orElse: () => sorted.first)
          .color,
  ];
}

/// Builds the paint style for [route] colored point-by-point by [colors].
///
/// Consecutive points with the same color merge into one run, so a long
/// route with a few events yields only a handful of gradient stops. Color
/// changes blend over roughly [blendMeters] of road instead of switching in
/// a single pixel. Returns null when the colors can't be applied (length
/// mismatch, under two points, zero length, or a GPS gap in the route).
RouteColorStyle? routeColorStyle(
  List<MapCoordinate> route,
  List<Color> colors, {
  double blendMeters = 14,
}) {
  if (route.length < 2 || colors.length != route.length) return null;

  final cumulative = List<double>.filled(route.length, 0);
  for (var i = 1; i < route.length; i++) {
    final step = _meters(route[i - 1], route[i]);
    if (step > routeGapBreakMeters) return null;
    cumulative[i] = cumulative[i - 1] + step;
  }
  final total = cumulative.last;
  if (total <= 0) return null;

  // Run boundaries: indices where the color changes.
  final runStarts = <int>[0];
  for (var i = 1; i < colors.length; i++) {
    if (colors[i] != colors[i - 1]) runStarts.add(i);
  }
  if (runStarts.length == 1) return RouteColorStyle.flat(colors.first);

  double progressAt(int index) => cumulative[index] / total;
  final halfBlend = blendMeters / 2 / total;

  final expression = <Object>[
    'interpolate',
    <Object>['linear'],
    <Object>['line-progress'],
    0.0,
    mapboxColorHex(colors.first),
  ];
  var lastStop = 0.0;
  void addStop(double at, Color color) {
    // Stops must strictly increase; drop any that would not.
    if (at <= lastStop || at >= 1) return;
    expression
      ..add(at)
      ..add(mapboxColorHex(color));
    lastStop = at;
  }

  for (var r = 1; r < runStarts.length; r++) {
    final boundary = progressAt(runStarts[r]);
    final prevRunLength = boundary - progressAt(runStarts[r - 1]);
    final nextRunEnd = r + 1 < runStarts.length
        ? progressAt(runStarts[r + 1])
        : 1.0;
    final nextRunLength = nextRunEnd - boundary;
    // Never let a blend eat more than a third of either neighbouring run,
    // so short event stretches keep their own color in the middle.
    final half = math.min(
      halfBlend,
      math.min(prevRunLength, nextRunLength) / 3,
    );
    addStop(boundary - half, colors[runStarts[r - 1]]);
    addStop(boundary + half, colors[runStarts[r]]);
  }
  expression
    ..add(1.0)
    ..add(mapboxColorHex(colors.last));
  return RouteColorStyle.gradient(expression);
}

/// `#rrggbb`, the color form Mapbox style properties accept.
String mapboxColorHex(Color color) {
  final argb = color.toARGB32().toRadixString(16).padLeft(8, '0');
  return '#${argb.substring(2)}';
}

double _meters(MapCoordinate a, MapCoordinate b) {
  const earthRadius = 6371000.0;
  final lat1 = a.latitude * math.pi / 180;
  final lat2 = b.latitude * math.pi / 180;
  final dLat = lat2 - lat1;
  final dLng = (b.longitude - a.longitude) * math.pi / 180;
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(dLng / 2), 2);
  return 2 * earthRadius * math.asin(math.min(1.0, math.sqrt(h)));
}

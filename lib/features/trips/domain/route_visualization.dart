import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/route_gradient.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

import 'route_quality.dart';

/// What a trip's route line encodes. The map renderer only ever receives
/// per-point colors, so adding a mode doesn't touch rendering.
enum RouteVisualizationMode { quality, speed }

abstract final class RouteVisualization {
  /// What routes show unless a caller asks otherwise.
  static const RouteVisualizationMode defaultMode =
      RouteVisualizationMode.speed;

  // Tuned slightly softer than pure Tailwind tones so they read as premium,
  // not neon, on the dark map.
  static const Color good = Color(0xFF34D399);
  static const Color caution = Color(0xFFF5B935);
  static const Color poor = Color(0xFFF0605E);

  /// Speed mode: green when slow, amber at medium speed, red when fast.
  static const double mediumSpeedKmh = 50;
  static const double fastSpeedKmh = 90;
  static const List<SpeedColorBand> speedBands = [
    SpeedColorBand(minKmh: 0, color: good),
    SpeedColorBand(minKmh: mediumSpeedKmh, color: caution),
    SpeedColorBand(minKmh: fastSpeedKmh, color: poor),
  ];

  /// Speeds are averaged over this many fixes either side, damping GPS
  /// jitter around a band edge.
  static const int speedSmoothingRadius = 2;

  /// A speed-color stretch shorter than this folds into its neighbour, so a
  /// brief dip or spike doesn't paint a one-pixel stripe.
  static const double minSpeedRunRouteShare = 0.015;
  static const double minSpeedRunMeters = 150;
  static const double maxSpeedRunMeters = 600;

  static final Expando<List<Color>> _qualityColors = Expando('routeColors');
  static final Expando<List<Color>> _speedColors = Expando('speedColors');

  static Color colorForQuality(RouteQuality quality) => switch (quality) {
    RouteQuality.good => good,
    RouteQuality.caution => caution,
    RouteQuality.poor => poor,
  };

  /// One color per [Trip.route] point, or null when [mode] has no recorded
  /// basis for this trip (e.g. quality for a trip without analytics), in
  /// which case callers keep their existing route styling. Cached per trip,
  /// so widget rebuilds don't recompute or re-allocate.
  static List<Color>? pointColors(
    Trip trip, {
    RouteVisualizationMode mode = defaultMode,
  }) {
    switch (mode) {
      case RouteVisualizationMode.quality:
        final result = RouteQualityClassifier.classify(trip);
        if (result == null) return null;
        return _qualityColors[result] ??= List.unmodifiable([
          for (final q in result.perPoint) colorForQuality(q),
        ]);
      case RouteVisualizationMode.speed:
        if (trip.route.length < 2) return null;
        return _speedColors[trip.route] ??= List.unmodifiable(
          _colorsBySpeed(trip.route),
        );
    }
  }

  static List<Color> _colorsBySpeed(List<GpsPoint> route) {
    final n = route.length;
    final smoothed = [
      for (var i = 0; i < n; i++)
        () {
          final from = math.max(0, i - speedSmoothingRadius);
          final to = math.min(n - 1, i + speedSmoothingRadius);
          var sum = 0.0;
          for (var j = from; j <= to; j++) {
            sum += route[j].speedKmh;
          }
          return sum / (to - from + 1);
        }(),
    ];
    final colors = colorsForSpeeds(smoothed, speedBands);

    final cumulative = List<double>.filled(n, 0);
    for (var i = 1; i < n; i++) {
      cumulative[i] = cumulative[i - 1] + _meters(route[i - 1], route[i]);
    }
    final minRun = math.max(
      minSpeedRunMeters,
      math.min(cumulative.last * minSpeedRunRouteShare, maxSpeedRunMeters),
    );

    // Runs of equal color. Repeatedly fold the shortest too-short run into
    // its longer neighbour until every run is long enough to read.
    final runs = <_Run>[];
    for (var i = 0; i < n; i++) {
      if (runs.isEmpty || runs.last.color != colors[i]) {
        runs.add(_Run(i, i, colors[i]));
      } else {
        runs.last.end = i;
      }
    }
    double length(_Run r) =>
        cumulative[math.min(r.end + 1, n - 1)] - cumulative[r.start];
    while (runs.length > 1) {
      var shortest = 0;
      for (var r = 1; r < runs.length; r++) {
        if (length(runs[r]) < length(runs[shortest])) shortest = r;
      }
      if (length(runs[shortest]) >= minRun) break;
      final left = shortest > 0 ? runs[shortest - 1] : null;
      final right = shortest + 1 < runs.length ? runs[shortest + 1] : null;
      final into =
          right == null || (left != null && length(left) >= length(right))
          ? left!
          : right;
      final merged = runs[shortest];
      into.start = math.min(into.start, merged.start);
      into.end = math.max(into.end, merged.end);
      runs.removeAt(shortest);
      // Neighbours that now share a color become one run.
      for (var r = runs.length - 1; r > 0; r--) {
        if (runs[r].color == runs[r - 1].color) {
          runs[r - 1].end = runs[r].end;
          runs.removeAt(r);
        }
      }
    }
    for (final run in runs) {
      for (var i = run.start; i <= run.end; i++) {
        colors[i] = run.color;
      }
    }
    return colors;
  }

  static double _meters(GpsPoint a, GpsPoint b) {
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
}

class _Run {
  int start;
  int end;
  final Color color;
  _Run(this.start, this.end, this.color);
}

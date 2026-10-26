import 'dart:math' as math;

import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

/// How well the user was driving along a stretch of route.
enum RouteQuality { good, caution, poor }

/// A maximal run of consecutive route points sharing one [quality], with the
/// recorded events that caused it (empty for [RouteQuality.good]).
class RouteQualitySpan {
  final int startIndex;
  final int endIndex; // inclusive
  final RouteQuality quality;
  final List<DrivingEvent> events;

  const RouteQualitySpan({
    required this.startIndex,
    required this.endIndex,
    required this.quality,
    required this.events,
  });
}

class RouteQualityResult {
  /// One entry per [Trip.route] point.
  final List<RouteQuality> perPoint;
  final List<RouteQualitySpan> spans;

  const RouteQualityResult({required this.perPoint, required this.spans});
}

/// Classifies a recorded route into good / caution / poor stretches from the
/// trip's own recorded driving events, using the same per-event penalties
/// the Driver Score applies, so the map explains the score rather than
/// contradicting it. No events means an all-good route; nothing is inferred
/// from speed alone.
abstract final class RouteQualityClassifier {
  /// Points each event type costs in
  /// `DrivingAnalyticsEngine.computeAnalytics`. Speeding and positive events
  /// cost nothing there, so they don't color the route either.
  static double scorePenalty(DrivingEventType type) => switch (type) {
    DrivingEventType.suddenStop => 6,
    DrivingEventType.phoneUsage => 5,
    DrivingEventType.harshBraking => 3,
    DrivingEventType.highGForce => 3,
    DrivingEventType.harshAcceleration => 2.5,
    DrivingEventType.sharpTurn => 2.5,
    DrivingEventType.speeding ||
    DrivingEventType.smoothDriving ||
    DrivingEventType.efficientRoute => 0,
  };

  /// Events costing at least this much are always poor.
  static const double poorPenalty = 5;

  /// Event intensity (0–1) at which a harsh event counts as poor rather than
  /// caution. Above every detection threshold for both the sensor (peak G)
  /// and GPS-fallback (m/s² ÷ 5) intensity scales.
  static const double strongIntensity = 0.75;

  /// Two penalized events this close together read as aggressive driving.
  static const Duration clusterWindow = Duration(seconds: 10);

  /// Stretch colored at the event's own level, around the event.
  static const Duration coreTime = Duration(seconds: 2);
  static const double coreMeters = 30;

  /// Beyond the core, a poor event fades through a caution edge.
  static const Duration taperTime = Duration(seconds: 5);
  static const double taperMeters = 80;

  /// On long routes the fixed distances above shrink to a few pixels once
  /// the whole drive is fitted on screen, so the marked stretch grows with
  /// route length (as a share of it), capped so it stays local.
  static const double coreRouteShare = 0.02;
  static const double taperRouteShare = 0.04;
  static const double maxCoreMeters = 600;
  static const double maxTaperMeters = 1200;

  /// A good stretch shorter than this between two marked stretches is
  /// folded into caution, so nearby problems read as one area instead of
  /// flickering stripes.
  static const double gapFillRouteShare = 0.015;
  static const double minGapFillMeters = 60;
  static const double maxGapFillMeters = 400;

  static final Expando<_CacheEntry> _cache = Expando('routeQuality');

  /// Null when the trip predates driving analytics (or has no drawable
  /// route): there's no recorded basis for quality, so callers keep the
  /// legacy route styling instead of showing a falsely all-good route.
  static RouteQualityResult? classify(Trip trip) {
    if (trip.analytics == null || trip.route.length < 2) return null;
    final cached = _cache[trip.route];
    if (cached != null && identical(cached.events, trip.events)) {
      return cached.result;
    }
    final result = _classify(trip.route, trip.events);
    _cache[trip.route] = _CacheEntry(trip.events, result);
    return result;
  }

  static RouteQualityResult _classify(
    List<GpsPoint> route,
    List<DrivingEvent> events,
  ) {
    final n = route.length;
    final perPoint = List<RouteQuality>.filled(n, RouteQuality.good);
    final times = [for (final p in route) p.timestamp.millisecondsSinceEpoch];
    final cumulative = List<double>.filled(n, 0);
    for (var i = 1; i < n; i++) {
      cumulative[i] = cumulative[i - 1] + _meters(route[i - 1], route[i]);
    }

    final taperMs = taperTime.inMilliseconds;
    final routeMeters = cumulative.last;
    final coreReach = math.max(
      coreMeters,
      math.min(routeMeters * coreRouteShare, maxCoreMeters),
    );
    final taperReach = math.max(
      taperMeters,
      math.min(routeMeters * taperRouteShare, maxTaperMeters),
    );
    final penalized =
        events
            .where(
              (e) =>
                  scorePenalty(e.type) > 0 &&
                  e.timestamp.millisecondsSinceEpoch >= times.first - taperMs &&
                  e.timestamp.millisecondsSinceEpoch <= times.last + taperMs,
            )
            .toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final anchorOf = <DrivingEvent, int>{};
    for (var k = 0; k < penalized.length; k++) {
      final event = penalized[k];
      final eventMs = event.timestamp.millisecondsSinceEpoch;
      final clustered =
          (k > 0 &&
              eventMs - penalized[k - 1].timestamp.millisecondsSinceEpoch <=
                  clusterWindow.inMilliseconds) ||
          (k < penalized.length - 1 &&
              penalized[k + 1].timestamp.millisecondsSinceEpoch - eventMs <=
                  clusterWindow.inMilliseconds);
      final level =
          scorePenalty(event.type) >= poorPenalty ||
              event.intensity >= strongIntensity ||
              clustered
          ? RouteQuality.poor
          : RouteQuality.caution;

      final anchor = _nearestIndex(times, eventMs);
      anchorOf[event] = anchor;

      void spread(int step) {
        for (var j = anchor; j >= 0 && j < n; j += step) {
          final dt = (times[j] - eventMs).abs();
          final dist = (cumulative[j] - cumulative[anchor]).abs();
          final RouteQuality mark;
          if (dt <= coreTime.inMilliseconds || dist <= coreReach) {
            mark = level;
          } else if (level == RouteQuality.poor &&
              (dt <= taperMs || dist <= taperReach)) {
            mark = RouteQuality.caution;
          } else {
            break;
          }
          if (mark.index > perPoint[j].index) perPoint[j] = mark;
        }
      }

      spread(-1);
      spread(1);
    }

    _fillShortGaps(
      perPoint,
      cumulative,
      math.max(
        minGapFillMeters,
        math.min(routeMeters * gapFillRouteShare, maxGapFillMeters),
      ),
    );

    final spans = <RouteQualitySpan>[];
    var start = 0;
    for (var i = 1; i <= n; i++) {
      if (i == n || perPoint[i] != perPoint[start]) {
        spans.add(
          RouteQualitySpan(
            startIndex: start,
            endIndex: i - 1,
            quality: perPoint[start],
            events: [
              for (final e in penalized)
                if (anchorOf[e]! >= start && anchorOf[e]! <= i - 1) e,
            ],
          ),
        );
        start = i;
      }
    }
    return RouteQualityResult(
      perPoint: List.unmodifiable(perPoint),
      spans: List.unmodifiable(spans),
    );
  }

  static void _fillShortGaps(
    List<RouteQuality> perPoint,
    List<double> cumulative,
    double maxGapMeters,
  ) {
    var i = 0;
    while (i < perPoint.length) {
      if (perPoint[i] != RouteQuality.good) {
        i++;
        continue;
      }
      final start = i;
      while (i < perPoint.length && perPoint[i] == RouteQuality.good) {
        i++;
      }
      final boundedBothSides = start > 0 && i < perPoint.length;
      final gapMeters =
          cumulative[math.min(i, perPoint.length - 1)] - cumulative[start];
      if (boundedBothSides && gapMeters <= maxGapMeters) {
        for (var j = start; j < i; j++) {
          perPoint[j] = RouteQuality.caution;
        }
      }
    }
  }

  static int _nearestIndex(List<int> times, int target) {
    var lo = 0;
    var hi = times.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (times[mid] < target) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 && (target - times[lo - 1]).abs() <= (times[lo] - target).abs()) {
      return lo - 1;
    }
    return lo;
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

class _CacheEntry {
  final List<DrivingEvent> events;
  final RouteQualityResult result;
  const _CacheEntry(this.events, this.result);
}

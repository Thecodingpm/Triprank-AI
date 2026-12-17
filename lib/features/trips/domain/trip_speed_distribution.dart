import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

/// A single bucket in a drive's speed distribution breakdown.
class SpeedBucketStat {
  final String label;
  final Color color;
  final int percent;
  final double seconds;

  const SpeedBucketStat({
    required this.label,
    required this.color,
    required this.percent,
    required this.seconds,
  });
}

/// Complete speed distribution summary for a trip.
class SpeedDistributionSummary {
  final List<SpeedBucketStat> buckets;
  final bool hasData;
  final String unitBadge;

  const SpeedDistributionSummary({
    required this.buckets,
    required this.hasData,
    required this.unitBadge,
  });
}

class _BucketSpec {
  final String label;
  final double maxExclusive;
  final Color color;

  const _BucketSpec({
    required this.label,
    required this.maxExclusive,
    required this.color,
  });
}

abstract final class TripSpeedDistribution {
  static const Color tealSlow = Color(0xFF2DD4BF);
  static const Color greenCity = Color(0xFF22C55E);
  static const Color yellowCruise = Color(0xFFF5B935);
  static const Color orangeFast = Color(0xFFF97316);
  static const Color redTop = Color(0xFFEF4444);

  static const List<_BucketSpec> _metricSpecs = [
    _BucketSpec(label: '<50', maxExclusive: 50, color: tealSlow),
    _BucketSpec(label: '50-80', maxExclusive: 80, color: greenCity),
    _BucketSpec(label: '80-110', maxExclusive: 110, color: yellowCruise),
    _BucketSpec(label: '110-160', maxExclusive: 160, color: orangeFast),
    _BucketSpec(label: '160+', maxExclusive: double.infinity, color: redTop),
  ];

  static const List<_BucketSpec> _imperialSpecs = [
    _BucketSpec(label: '<30', maxExclusive: 30, color: tealSlow),
    _BucketSpec(label: '30-50', maxExclusive: 50, color: greenCity),
    _BucketSpec(label: '50-70', maxExclusive: 70, color: yellowCruise),
    _BucketSpec(label: '70-100', maxExclusive: 100, color: orangeFast),
    _BucketSpec(label: '100+', maxExclusive: double.infinity, color: redTop),
  ];

  /// Derives effective speed (km/h) for segment [a] -> [b], falling back to
  /// Haversine displacement / elapsed time when GPS Doppler speed is 0 or absent.
  static double segmentSpeedKmh(GpsPoint a, GpsPoint b) {
    final gpsAvg = ((a.speedKmh + b.speedKmh) * 0.5).clamp(0.0, 350.0);
    if (gpsAvg >= 1.0) return gpsAvg;

    final rawDt = b.timestamp.difference(a.timestamp).inMilliseconds / 1000.0;
    if (rawDt <= 0.05) return gpsAvg;
    final meters = _haversineMeters(a, b);
    final derivedKmh = (meters / rawDt) * 3.6;
    if (!derivedKmh.isFinite || derivedKmh > 280.0) return gpsAvg;
    return derivedKmh;
  }

  /// Computes a 5-bucket speed distribution weighted by segment duration.
  static SpeedDistributionSummary compute(
    List<GpsPoint> route,
    UnitSystem unitSystem,
  ) {
    final isImperial = unitSystem == UnitSystem.imperial;
    final specs = isImperial ? _imperialSpecs : _metricSpecs;
    final unitBadge = isImperial ? 'MPH' : 'KM/H';

    if (route.length < 2) {
      return SpeedDistributionSummary(
        buckets: [
          for (final spec in specs)
            SpeedBucketStat(
              label: spec.label,
              color: spec.color,
              percent: 0,
              seconds: 0,
            ),
        ],
        hasData: false,
        unitBadge: unitBadge,
      );
    }

    final bucketSeconds = List<double>.filled(specs.length, 0);
    var totalMovingSeconds = 0.0;

    for (var i = 0; i < route.length - 1; i++) {
      final a = route[i];
      final b = route[i + 1];
      final avgKmh = segmentSpeedKmh(a, b);
      if (avgKmh < 1.0) continue;

      final rawDt = b.timestamp.difference(a.timestamp).inMilliseconds / 1000.0;
      final dt = rawDt <= 0 ? 1.0 : rawDt.clamp(0.5, 15.0);
      final displaySpeed = isImperial ? avgKmh * 0.621371 : avgKmh;

      final bucketIndex = specs.indexWhere(
        (spec) => displaySpeed < spec.maxExclusive,
      );
      final resolvedIndex = bucketIndex == -1 ? specs.length - 1 : bucketIndex;
      bucketSeconds[resolvedIndex] += dt;
      totalMovingSeconds += dt;
    }

    if (totalMovingSeconds <= 0) {
      return SpeedDistributionSummary(
        buckets: [
          for (final spec in specs)
            SpeedBucketStat(
              label: spec.label,
              color: spec.color,
              percent: 0,
              seconds: 0,
            ),
        ],
        hasData: false,
        unitBadge: unitBadge,
      );
    }

    final percents = _largestRemainderPercents(
      bucketSeconds,
      totalMovingSeconds,
    );

    return SpeedDistributionSummary(
      buckets: [
        for (var i = 0; i < specs.length; i++)
          SpeedBucketStat(
            label: specs[i].label,
            color: specs[i].color,
            percent: percents[i],
            seconds: bucketSeconds[i],
          ),
      ],
      hasData: true,
      unitBadge: unitBadge,
    );
  }

  /// Largest-remainder rounding so bucket percentages always total 100.
  static List<int> _largestRemainderPercents(
    List<double> weights,
    double total,
  ) {
    final floors = <int>[];
    final remainders = <(int index, double rem)>[];
    var sum = 0;
    for (var i = 0; i < weights.length; i++) {
      final exact = (weights[i] / total) * 100.0;
      final floored = exact.floor();
      floors.add(floored);
      sum += floored;
      remainders.add((i, exact - floored));
    }
    remainders.sort((a, b) => b.$2.compareTo(a.$2));
    var remaining = 100 - sum;
    for (var i = 0; i < remainders.length && remaining > 0; i++) {
      floors[remainders[i].$1] += 1;
      remaining--;
    }
    return floors;
  }

  /// Exact 1:1 color matching the 5 speed distribution buckets so route lines
  /// and speed distribution bars always agree.
  static Color colorForSpeedKmh(
    double speedKmh, {
    UnitSystem unitSystem = UnitSystem.metric,
  }) {
    final isImperial = unitSystem == UnitSystem.imperial;
    final specs = isImperial ? _imperialSpecs : _metricSpecs;
    final displaySpeed = isImperial ? speedKmh * 0.621371 : speedKmh;
    for (final spec in specs) {
      if (displaySpeed < spec.maxExclusive) return spec.color;
    }
    return redTop;
  }

  /// Computes smoothed per-point speeds (km/h) for a route, using Haversine fallback
  /// whenever point speeds are missing, and maps each point to the 5 speed colors.
  static List<Color> routeColorsForSpeed(
    List<GpsPoint> route, {
    UnitSystem unitSystem = UnitSystem.metric,
  }) {
    final n = route.length;
    if (n == 0) return const [];
    if (n == 1) {
      return [colorForSpeedKmh(route.first.speedKmh, unitSystem: unitSystem)];
    }

    final rawSpeeds = List<double>.filled(n, 0.0);
    for (var i = 0; i < n; i++) {
      if (route[i].speedKmh >= 1.0) {
        rawSpeeds[i] = route[i].speedKmh;
      } else if (i < n - 1) {
        rawSpeeds[i] = segmentSpeedKmh(route[i], route[i + 1]);
      } else {
        rawSpeeds[i] = segmentSpeedKmh(route[i - 1], route[i]);
      }
    }

    return [
      for (var i = 0; i < n; i++)
        () {
          final from = math.max(0, i - 1);
          final to = math.min(n - 1, i + 1);
          var sum = 0.0;
          for (var j = from; j <= to; j++) {
            sum += rawSpeeds[j];
          }
          final avg = sum / (to - from + 1);
          return colorForSpeedKmh(avg, unitSystem: unitSystem);
        }(),
    ];
  }

  static double _haversineMeters(GpsPoint a, GpsPoint b) {
    const radius = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLng = (b.longitude - a.longitude) * math.pi / 180;
    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final h =
        sinLat * sinLat +
        math.cos(a.latitude * math.pi / 180) *
            math.cos(b.latitude * math.pi / 180) *
            sinLng *
            sinLng;
    return 2 * radius * math.asin(math.sqrt(h.clamp(0.0, 1.0)));
  }

  static double resolvedDistanceKm(Trip trip) {
    if (trip.distanceKm > 0) return trip.distanceKm;
    return trip.analytics?.totalDistanceKm ?? 0.0;
  }

  static double resolvedMaxSpeedKmh(Trip trip) {
    final analyticsMax = trip.analytics?.maxSpeedKmh;
    if (analyticsMax != null && analyticsMax > 0) return analyticsMax;
    var result = 0.0;
    for (var i = 0; i < trip.route.length; i++) {
      final spd = trip.route[i].speedKmh;
      if (spd > result) result = spd;
      if (i < trip.route.length - 1) {
        final seg = segmentSpeedKmh(trip.route[i], trip.route[i + 1]);
        if (seg > result) result = seg;
      }
    }
    return result.clamp(0.0, 280.0);
  }

  /// Duration value formatted for metric displays (`38`, `1:12`, `45`).
  static String durationValue(Duration duration) {
    if (duration.inHours > 0) {
      return '${duration.inHours}:${(duration.inMinutes % 60).toString().padLeft(2, '0')}';
    }
    if (duration.inMinutes > 0) return '${duration.inMinutes}';
    return '${math.max(0, duration.inSeconds)}';
  }

  static String durationUnit(Duration duration) {
    if (duration.inHours > 0) return 'hrs';
    if (duration.inMinutes > 0) return 'min';
    return 'sec';
  }

  /// Compact duration string like `57m`, `1h 12m`, or `45s`.
  static String compactDuration(Duration duration) {
    if (duration.inHours > 0) {
      final mins = duration.inMinutes % 60;
      return mins == 0
          ? '${duration.inHours}h'
          : '${duration.inHours}h ${mins}m';
    }
    if (duration.inMinutes > 0) return '${duration.inMinutes}m';
    return '${math.max(0, duration.inSeconds)}s';
  }

  /// Wheelz-style timestamp header (`Today, 11:11 AM`, `Yesterday, ...`, or `Mon, Oct 3 • 9:30 AM`).
  static String formatTimestampHeader(DateTime startTime, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dateOnly = DateTime(startTime.year, startTime.month, startTime.day);
    final timeStr = DateFormat('h:mm a').format(startTime);

    if (dateOnly == today) return 'Today, $timeStr';
    if (dateOnly == yesterday) return 'Yesterday, $timeStr';
    return DateFormat('EEE, MMM d • h:mm a').format(startTime);
  }

  /// Resolves the best vehicle label shown in the VEHICLE tile.
  static String resolveVehicleLabel({
    required Vehicle vehicle,
    required CarMarkerOption carMarker,
  }) {
    if (vehicle.isNotEmpty) {
      final nick = vehicle.nickname?.trim();
      if (nick != null && nick.isNotEmpty) return nick;
      if (vehicle.fullName.isNotEmpty) return vehicle.fullName;
      if (vehicle.shortName.isNotEmpty) return vehicle.shortName;
    }
    if (!carMarker.isDefault && carMarker.displayName.trim().isNotEmpty) {
      return carMarker.displayName.trim();
    }
    return 'My Vehicle';
  }
}

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

/// High-resolution 4:5 card exported by the native share sheet.
class TripShareCard extends StatelessWidget {
  final Trip trip;
  final bool showRoute;
  final bool privacyTrim;
  final double privacyTrimMeters;
  final Vehicle vehicle;
  final UnitState unit;

  static const double cardWidth = 1080;
  static const double cardHeight = 1350;

  const TripShareCard({
    super.key,
    required this.trip,
    this.showRoute = true,
    this.privacyTrim = true,
    this.privacyTrimMeters = 300,
    this.vehicle = Vehicle.empty,
    this.unit = const UnitState(system: UnitSystem.metric),
  });

  @override
  Widget build(BuildContext context) {
    final analytics = trip.analytics;
    final distance = trip.distanceKm > 0
        ? trip.distanceKm
        : analytics?.totalDistanceKm ?? 0;
    final maxSpeed = analytics?.maxSpeedKmh ?? _maxSpeed(trip.route);
    final minSpeed = _minMovingSpeed(trip.route);
    final route = _sanitizedRoute(trip.route);

    return FittedBox(
      fit: BoxFit.contain,
      child: Container(
        width: cardWidth,
        height: cardHeight,
        padding: const EdgeInsets.all(64),
        decoration: BoxDecoration(
          color: const Color(0xFF080808),
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: const Color(0xFF242426), width: 3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'TripRank',
              style: TextStyle(
                color: Colors.white,
                fontSize: 42,
                fontWeight: FontWeight.w700,
                fontStyle: FontStyle.italic,
                letterSpacing: -1.5,
              ),
            ),
            const SizedBox(height: 52),
            Text(
              trip.name?.trim().isNotEmpty == true
                  ? trip.name!.trim()
                  : 'My drive',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 64,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.8,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              DateFormat('EEEE, MMMM d • h:mm a').format(trip.startTime),
              style: const TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 25,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (vehicle.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                vehicle.fullName,
                style: const TextStyle(
                  color: Color(0xFFAEAEB2),
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 46),
            _StatsRow(
              children: [
                _ShareStat(
                  label: 'DISTANCE',
                  value: unit.formatDistanceValue(distance),
                  unit: unit.distanceLabelLower,
                ),
                _ShareStat(
                  label: 'DURATION',
                  value: _durationValue(trip.duration),
                  unit: _durationUnit(trip.duration),
                ),
              ],
            ),
            const SizedBox(height: 30),
            _StatsRow(
              children: [
                _ShareStat(
                  label: 'MIN SPEED',
                  value: unit.formatSpeedValue(minSpeed),
                  unit: unit.speedLabelLower,
                ),
                _ShareStat(
                  label: 'MAX SPEED',
                  value: unit.formatSpeedValue(maxSpeed),
                  unit: unit.speedLabelLower,
                ),
              ],
            ),
            const SizedBox(height: 48),
            Expanded(
              child: Container(
                width: double.infinity,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: const Color(0xFF121214),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: const Color(0xFF2C2C2E), width: 2),
                ),
                child: showRoute && route.length >= 2
                    ? Stack(
                        children: [
                          const Positioned.fill(child: _MapGrid()),
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _RoutePainter(route: route),
                            ),
                          ),
                        ],
                      )
                    : const _PrivateRoute(),
              ),
            ),
            const SizedBox(height: 36),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'YOUR DRIVE. YOUR ROUTE.',
                  style: TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5,
                  ),
                ),
                Text(
                  'TRIPRANK',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.5,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<GpsPoint> _sanitizedRoute(List<GpsPoint> raw) {
    if (!privacyTrim || raw.length < 4) return raw;
    var start = 0;
    while (start < raw.length - 2 &&
        _haversine(raw.first, raw[start]) < privacyTrimMeters) {
      start++;
    }
    var end = raw.length - 1;
    while (end > start + 1 &&
        _haversine(raw.last, raw[end]) < privacyTrimMeters) {
      end--;
    }
    return end - start >= 2 ? raw.sublist(start, end + 1) : raw;
  }

  static double _maxSpeed(List<GpsPoint> points) {
    var result = 0.0;
    for (final point in points) {
      if (point.speedKmh > result) result = point.speedKmh;
    }
    return result;
  }

  static double _minMovingSpeed(List<GpsPoint> points) {
    final speeds = points
        .map((point) => point.speedKmh)
        .where((speed) => speed >= 1)
        .toList();
    if (speeds.isEmpty) return 0;
    return speeds.reduce(math.min);
  }

  static double _haversine(GpsPoint a, GpsPoint b) {
    const radius = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLng = (b.longitude - a.longitude) * math.pi / 180;
    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final value =
        sinLat * sinLat +
        math.cos(a.latitude * math.pi / 180) *
            math.cos(b.latitude * math.pi / 180) *
            sinLng *
            sinLng;
    return 2 * radius * math.asin(math.sqrt(value));
  }

  static String _durationValue(Duration duration) {
    if (duration.inHours > 0) {
      return '${duration.inHours}:${(duration.inMinutes % 60).toString().padLeft(2, '0')}';
    }
    if (duration.inMinutes > 0) return '${duration.inMinutes}';
    return '${duration.inSeconds}';
  }

  static String _durationUnit(Duration duration) {
    if (duration.inHours > 0) return 'hrs';
    if (duration.inMinutes > 0) return 'min';
    return 'sec';
  }
}

class _StatsRow extends StatelessWidget {
  final List<Widget> children;

  const _StatsRow({required this.children});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: children[0]),
        Container(width: 2, height: 72, color: const Color(0xFF2C2C2E)),
        Expanded(child: children[1]),
      ],
    );
  }
}

class _ShareStat extends StatelessWidget {
  final String label;
  final String value;
  final String unit;

  const _ShareStat({
    required this.label,
    required this.value,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF8E8E93),
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 47,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  unit,
                  style: const TextStyle(
                    color: Color(0xFF8E8E93),
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrivateRoute extends StatelessWidget {
  const _PrivateRoute();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_outline_rounded, color: Colors.white54, size: 52),
          SizedBox(height: 18),
          Text(
            'ROUTE PROTECTED',
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
          SizedBox(height: 8),
          Text(
            'Coordinates hidden for driver privacy',
            style: TextStyle(color: Color(0xFF8E8E93), fontSize: 18),
          ),
        ],
      ),
    );
  }
}

class _MapGrid extends StatelessWidget {
  const _MapGrid();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _MapGridPainter());
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final minor = Paint()
      ..color = const Color(0xFF252527)
      ..strokeWidth = 2;
    final major = Paint()
      ..color = const Color(0xFF333336)
      ..strokeWidth = 5;
    for (double y = 50; y < size.height; y += 88) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 25), minor);
    }
    for (double x = -50; x < size.width; x += 120) {
      canvas.drawLine(Offset(x, 0), Offset(x + 90, size.height), minor);
    }
    canvas.drawLine(
      Offset(0, size.height * .72),
      Offset(size.width, size.height * .35),
      major,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _RoutePainter extends CustomPainter {
  final List<GpsPoint> route;

  const _RoutePainter({required this.route});

  @override
  void paint(Canvas canvas, Size size) {
    if (route.length < 2) return;
    var minLat = route.first.latitude;
    var maxLat = minLat;
    var minLng = route.first.longitude;
    var maxLng = minLng;
    for (final point in route) {
      minLat = math.min(minLat, point.latitude);
      maxLat = math.max(maxLat, point.latitude);
      minLng = math.min(minLng, point.longitude);
      maxLng = math.max(maxLng, point.longitude);
    }
    final latRange = math.max(maxLat - minLat, .000001);
    final lngRange = math.max(maxLng - minLng, .000001);
    const padding = 70.0;
    Offset position(GpsPoint point) => Offset(
      padding +
          ((point.longitude - minLng) / lngRange) * (size.width - padding * 2),
      size.height -
          padding -
          ((point.latitude - minLat) / latRange) * (size.height - padding * 2),
    );
    final path = Path()
      ..moveTo(position(route.first).dx, position(route.first).dy);
    for (final point in route.skip(1)) {
      final offset = position(point);
      path.lineTo(offset.dx, offset.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black.withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(position(route.first), 13, Paint()..color = Colors.white);
    canvas.drawCircle(position(route.first), 7, Paint()..color = Colors.black);
    canvas.drawCircle(position(route.last), 14, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _RoutePainter oldDelegate) =>
      oldDelegate.route != route;
}

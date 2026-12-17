import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/domain/trip_speed_distribution.dart';
import 'package:trip_pulse_ai/features/trips/presentation/services/mapbox_static_map_service.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/wheelz_drive_summary_card.dart';

/// High-resolution 9:16 vertical Story card exported by the native share sheet.
class TripShareCard extends StatelessWidget {
  final Trip trip;
  final bool showRoute;
  final bool privacyTrim;
  final double privacyTrimMeters;
  final Vehicle vehicle;
  final UnitState unit;
  final String displayName;
  final String? avatarId;
  final CarMarkerOption carMarker;
  final Uint8List? mapSnapshotBytes;
  final String roleLabel;

  static const double cardWidth = 1080;
  static const double cardHeight = 1920;

  const TripShareCard({
    super.key,
    required this.trip,
    this.showRoute = true,
    this.privacyTrim = true,
    this.privacyTrimMeters = 300,
    this.vehicle = Vehicle.empty,
    this.unit = const UnitState(system: UnitSystem.metric),
    this.displayName = 'Driver',
    this.avatarId,
    this.carMarker = CarMarkerOption.defaultOption,
    this.mapSnapshotBytes,
    this.roleLabel = 'Driver',
  });

  /// Returns the route points after applying optional privacy endpoint trimming.
  static List<GpsPoint> sanitizeRoute(
    List<GpsPoint> raw, {
    required bool privacyTrim,
    double privacyTrimMeters = 300,
  }) {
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

  @override
  Widget build(BuildContext context) {
    final route = sanitizeRoute(
      trip.route,
      privacyTrim: privacyTrim,
      privacyTrimMeters: privacyTrimMeters,
    );
    final hasVisibleRoute = showRoute && route.length >= 2;
    final camera = hasVisibleRoute
        ? StaticMapCamera.fitRoute(route: route)
        : null;

    return FittedBox(
      fit: BoxFit.contain,
      child: Container(
        width: cardWidth,
        height: cardHeight,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF0A0F14),
          borderRadius: BorderRadius.circular(48),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
            width: 3,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // 1. Background: Dark real Mapbox snapshot (or dark grid fallback)
            if (hasVisibleRoute && mapSnapshotBytes != null)
              Positioned.fill(
                child: Image.memory(
                  mapSnapshotBytes!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                ),
              )
            else
              const Positioned.fill(child: _StoryDarkMapSurface()),

            // Subtle contrast scrims at top and bottom
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.34),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.25),
                      Colors.black.withValues(alpha: 0.72),
                    ],
                    stops: const [0.0, 0.22, 0.56, 1.0],
                  ),
                ),
              ),
            ),

            // 2. Speed-colored route overlay or privacy lock state
            if (hasVisibleRoute && camera != null)
              Positioned.fill(
                child: CustomPaint(
                  painter: _StoryRoutePainter(
                    route: route,
                    camera: camera,
                    unitSystem: unit.system,
                  ),
                ),
              )
            else
              const Positioned(
                top: 220,
                left: 60,
                right: 60,
                bottom: 920,
                child: _PrivateRoute(),
              ),

            // 3. Top overlay: Driver identity pill + TripRank brand badge
            Positioned(
              top: 56,
              left: 44,
              right: 44,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: WheelzIdentityPill(
                      displayName: displayName,
                      avatarId: avatarId,
                      carMarker: carMarker,
                      scale: 2.35,
                    ),
                  ),
                  const SizedBox(width: 24),
                  const WheelzBrandBadge(scale: 2.35),
                ],
              ),
            ),

            // 4. Bottom floating glass summary card
            Positioned(
              left: 38,
              right: 38,
              bottom: 42,
              child: WheelzDriveSummaryCard(
                trip: trip,
                vehicle: vehicle,
                carMarker: carMarker,
                unit: unit,
                avatarId: avatarId,
                roleLabel: roleLabel,
                scale: 2.55,
                showTripTitle: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrivateRoute extends StatelessWidget {
  const _PrivateRoute();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0x990D1117),
        borderRadius: BorderRadius.circular(36),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 2,
        ),
      ),
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline_rounded, color: Colors.white70, size: 72),
            SizedBox(height: 22),
            Text(
              'ROUTE PROTECTED',
              style: TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Coordinates hidden for driver privacy',
              style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 24),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoryDarkMapSurface extends StatelessWidget {
  const _StoryDarkMapSurface();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.0, -0.35),
          radius: 1.1,
          colors: [Color(0xFF152028), Color(0xFF0C1218), Color(0xFF080B0F)],
        ),
      ),
      child: CustomPaint(painter: _MapGridPainter()),
    );
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final minor = Paint()
      ..color = Colors.white.withValues(alpha: 0.045)
      ..strokeWidth = 2;
    final secondary = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 3.5;
    final arterial = Paint()
      ..color = const Color(0xFF233240)
      ..strokeWidth = 7;

    for (double y = 80; y < size.height; y += 110) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y + 40), minor);
    }
    for (double x = -80; x < size.width; x += 145) {
      canvas.drawLine(Offset(x, 0), Offset(x + 120, size.height), minor);
    }
    canvas.drawLine(
      Offset(0, size.height * 0.42),
      Offset(size.width, size.height * 0.24),
      arterial,
    );
    canvas.drawLine(
      Offset(size.width * 0.18, 0),
      Offset(size.width * 0.72, size.height * 0.65),
      secondary,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StoryRoutePainter extends CustomPainter {
  final List<GpsPoint> route;
  final StaticMapCamera camera;
  final UnitSystem unitSystem;

  const _StoryRoutePainter({
    required this.route,
    required this.camera,
    required this.unitSystem,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (route.length < 2) return;

    // 512 * (size.width / 540) aligns pixel-for-pixel with Mapbox Static 540x960@2x.
    final baseTileSize = 512.0 * (size.width / 540.0);
    final offsets = <Offset>[
      for (final point in route)
        () {
          final p = camera.project(
            point.latitude,
            point.longitude,
            viewportWidth: size.width,
            viewportHeight: size.height,
            baseTileSize: baseTileSize,
          );
          return Offset(p.dx, p.dy);
        }(),
    ];

    final fullPath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (final offset in offsets.skip(1)) {
      fullPath.lineTo(offset.dx, offset.dy);
    }

    // Outer dark separation casing
    canvas.drawPath(
      fullPath,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 24
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Speed-colored route segments using the same smoothed 5-band palette
    // as the Speed Distribution breakdown.
    final segmentColors = TripSpeedDistribution.routeColorsForSpeed(
      route,
      unitSystem: unitSystem,
    );
    for (var i = 0; i < offsets.length - 1; i++) {
      final segColor = i < segmentColors.length
          ? segmentColors[i]
          : TripSpeedDistribution.colorForSpeedKmh(
              TripSpeedDistribution.segmentSpeedKmh(route[i], route[i + 1]),
              unitSystem: unitSystem,
            );
      canvas.drawLine(
        offsets[i],
        offsets[i + 1],
        Paint()
          ..color = segColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 13
          ..strokeCap = StrokeCap.round,
      );
    }

    // Green start marker + dark ring
    final start = offsets.first;
    canvas.drawCircle(start, 20, Paint()..color = const Color(0xFF0A0F14));
    canvas.drawCircle(start, 14, Paint()..color = const Color(0xFF22C55E));

    // Red end marker + dark ring
    final end = offsets.last;
    canvas.drawCircle(end, 20, Paint()..color = const Color(0xFF0A0F14));
    canvas.drawCircle(end, 14, Paint()..color = const Color(0xFFEF4444));
  }

  @override
  bool shouldRepaint(covariant _StoryRoutePainter oldDelegate) =>
      oldDelegate.route != route ||
      oldDelegate.camera != camera ||
      oldDelegate.unitSystem != unitSystem;
}

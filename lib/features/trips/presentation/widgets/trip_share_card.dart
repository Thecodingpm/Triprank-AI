import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/ui/theme/app_theme.dart';

/// High-resolution 1080x1350 (4:5) branded TripRank share card.
///
/// Designed with pure automotive aesthetics, #FFB800 amber accents,
/// privacy-safe route options (hide route or endpoint trimming),
/// and responsive scaling for previews and offscreen rendering.
class TripShareCard extends StatelessWidget {
  final Trip trip;
  final bool showRoute;
  final bool privacyTrim;
  final double privacyTrimMeters;
  final Vehicle vehicle;
  final UnitState unit;

  /// Canonical social post dimensions (1080 x 1350, 4:5 portrait)
  static const double cardWidth = 1080.0;
  static const double cardHeight = 1350.0;

  const TripShareCard({
    super.key,
    required this.trip,
    this.showRoute = true,
    this.privacyTrim = true,
    this.privacyTrimMeters = 300.0,
    this.vehicle = Vehicle.empty,
    this.unit = const UnitState(system: UnitSystem.metric),
  });

  @override
  Widget build(BuildContext context) {
    final analytics = trip.analytics;
    final score = (analytics?.overallScore.round() ?? 100);
    final grade = analytics?.grade ?? 'A+';
    final gradeColor = AppTheme.gradeColor(grade);

    final distanceKm = trip.distanceKm > 0
        ? trip.distanceKm
        : (analytics?.totalDistanceKm ?? 0.0);
    final duration = trip.duration;
    final avgSpeed = analytics?.avgSpeedKmh ?? 0.0;
    final topSpeed = analytics?.maxSpeedKmh ?? 0.0;

    final sanitizedRoute = _getSanitizedRoute(trip.route);

    return FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: cardWidth,
        height: cardHeight,
        child: Container(
          width: cardWidth,
          height: cardHeight,
          decoration: BoxDecoration(
            color: const Color(0xFF090A0D),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: const Color(0xFF1F2430), width: 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0xCC000000),
                blurRadius: 40,
                offset: Offset(0, 16),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              // Background carbon / fine grid
              Positioned.fill(
                child: CustomPaint(painter: _ShareCardGridPainter()),
              ),

              // Ambient amber corner glow
              Positioned(
                top: -120,
                right: -120,
                width: 480,
                height: 480,
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFFFB800).withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),

              // Main Card Layout
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 64,
                  vertical: 56,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── 1. Top Header: Branding + Grade Badge ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFB800),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 16),
                            const Text(
                              'TRIPRANK',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 8,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: gradeColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: gradeColor.withValues(alpha: 0.5),
                              width: 2,
                            ),
                          ),
                          child: Text(
                            'GRADE $grade',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 3,
                              color: gradeColor,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 48),

                    // ── 2. Driver Index Hero Display ──
                    Center(
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$score',
                                style: const TextStyle(
                                  fontSize: 144,
                                  fontWeight: FontWeight.w900,
                                  fontStyle: FontStyle.italic,
                                  color: Colors.white,
                                  letterSpacing: -4,
                                  height: 1.0,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '/100',
                                style: TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white.withValues(alpha: 0.35),
                                  letterSpacing: 2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'DRIVER INDEX',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 6,
                              color: const Color(
                                0xFFFFB800,
                              ).withValues(alpha: 0.9),
                            ),
                          ),
                          if (vehicle.isNotEmpty || trip.vehicleId != null) ...[
                            const SizedBox(height: 18),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF131722),
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(
                                  color: const Color(0xFF283044),
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                vehicle.isNotEmpty
                                    ? '${vehicle.emoji} ${vehicle.fullName.toUpperCase()}'
                                    : 'TAGGED VEHICLE',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 2,
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 44),

                    // ── 3. Visual Center: Route or Privacy Shield ──
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D0F14),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFF1E2330),
                            width: 2,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: (showRoute && sanitizedRoute.length >= 2)
                            ? CustomPaint(
                                painter: _ShareRouteCanvasPainter(
                                  route: sanitizedRoute,
                                  lineColor: const Color(0xFFFFB800),
                                  glowColor: const Color(0x44FFB800),
                                ),
                              )
                            : _buildPrivacyShieldContent(analytics),
                      ),
                    ),

                    const SizedBox(height: 48),

                    // ── 4. Core Driving Statistics Grid ──
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 32,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF11141C),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFF22283A),
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _StatColumn(
                              label: 'DISTANCE',
                              value: unit.formatDistanceValue(distanceKm),
                              unit: unit.distanceLabelLower,
                            ),
                          ),
                          Container(
                            width: 2,
                            height: 64,
                            color: const Color(0xFF22283A),
                          ),
                          Expanded(
                            child: _StatColumn(
                              label: 'DURATION',
                              value: _formatDurationValue(duration),
                              unit: _formatDurationUnit(duration),
                            ),
                          ),
                          Container(
                            width: 2,
                            height: 64,
                            color: const Color(0xFF22283A),
                          ),
                          Expanded(
                            child: _StatColumn(
                              label: 'AVG SPEED',
                              value: unit.formatSpeedValue(avgSpeed),
                              unit: unit.speedLabelLower,
                            ),
                          ),
                          if (topSpeed > 0) ...[
                            Container(
                              width: 2,
                              height: 64,
                              color: const Color(0xFF22283A),
                            ),
                            Expanded(
                              child: _StatColumn(
                                label: 'TOP SPEED',
                                value: unit.formatSpeedValue(topSpeed),
                                unit: unit.speedLabelLower,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 36),

                    // ── 5. Footer Branding & Date ──
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            _formatTripDate(trip.startTime).toUpperCase(),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.5,
                              color: Colors.white.withValues(alpha: 0.4),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Text(
                          'TRACKED WITH TRIPRANK',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2,
                            color: Color(0xFFFFB800),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPrivacyShieldContent(TripAnalytics? analytics) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 48),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF141824),
                border: Border.all(color: const Color(0xFF2B334A), width: 2),
              ),
              child: const Icon(
                Icons.shield_outlined,
                size: 48,
                color: Color(0xFFFFB800),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'ROUTE PROTECTED',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Coordinates hidden for driver privacy',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 32),
            // Mini score metrics
            if (analytics != null)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _MiniScoreBadge(
                    label: 'SMOOTHNESS',
                    score: analytics.smoothnessScore.round(),
                  ),
                  const SizedBox(width: 24),
                  _MiniScoreBadge(
                    label: 'BRAKING',
                    score: analytics.brakingScore.round(),
                  ),
                  const SizedBox(width: 24),
                  _MiniScoreBadge(
                    label: 'CORNERING',
                    score: analytics.corneringScore.round(),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<GpsPoint> _getSanitizedRoute(List<GpsPoint> raw) {
    if (raw.length < 4) return raw;
    if (!privacyTrim) return raw;

    // Privacy Trim: remove points within privacyTrimMeters of start and destination
    final startPoint = raw.first;
    final endPoint = raw.last;

    int startIndex = 0;
    while (startIndex < raw.length - 2 &&
        _haversine(startPoint, raw[startIndex]) < privacyTrimMeters) {
      startIndex++;
    }

    int endIndex = raw.length - 1;
    while (endIndex > startIndex + 1 &&
        _haversine(endPoint, raw[endIndex]) < privacyTrimMeters) {
      endIndex--;
    }

    if (endIndex - startIndex >= 2) {
      return raw.sublist(startIndex, endIndex + 1);
    }
    return raw;
  }

  static double _haversine(GpsPoint a, GpsPoint b) {
    const r = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
    final dLng = (b.longitude - a.longitude) * math.pi / 180.0;
    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final h =
        sinLat * sinLat +
        math.cos(a.latitude * math.pi / 180.0) *
            math.cos(b.latitude * math.pi / 180.0) *
            sinLng *
            sinLng;
    return 2 * r * math.asin(math.sqrt(h));
  }

  String _formatDurationValue(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}';
    if (m > 0) return '$m';
    return '$s';
  }

  String _formatDurationUnit(Duration d) {
    if (d.inHours > 0) return 'hrs';
    if (d.inMinutes > 0) return 'min';
    return 'sec';
  }

  String _formatTripDate(DateTime dt) {
    return DateFormat('MMMM d, yyyy • h:mm a').format(dt);
  }
}

class _StatColumn extends StatelessWidget {
  final String label;
  final String value;
  final String unit;

  const _StatColumn({
    required this.label,
    required this.value,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            letterSpacing: 2,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
        const SizedBox(height: 10),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Colors.white,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniScoreBadge extends StatelessWidget {
  final String label;
  final int score;

  const _MiniScoreBadge({required this.label, required this.score});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141822),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF273145)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$score',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: Color(0xFFFFB800),
            ),
          ),
        ],
      ),
    );
  }
}

/// Canvas painter for rendering high-resolution route previews on share cards.
class _ShareRouteCanvasPainter extends CustomPainter {
  final List<GpsPoint> route;
  final Color lineColor;
  final Color glowColor;

  _ShareRouteCanvasPainter({
    required this.route,
    required this.lineColor,
    required this.glowColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (route.length < 2) return;

    double minLat = route.first.latitude;
    double maxLat = route.first.latitude;
    double minLng = route.first.longitude;
    double maxLng = route.first.longitude;

    for (final p in route) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }

    final latRange = maxLat - minLat;
    final lngRange = maxLng - minLng;
    final range = math.max(latRange, lngRange);
    if (range == 0) return;

    final centerLat = (minLat + maxLat) / 2;
    final centerLng = (minLng + maxLng) / 2;
    final halfRange = range / 2 * 1.25; // 25% padding

    Offset toCanvas(GpsPoint p) {
      final x =
          (p.longitude - (centerLng - halfRange)) /
          (halfRange * 2) *
          size.width;
      final y =
          ((centerLat + halfRange) - p.latitude) /
          (halfRange * 2) *
          size.height;
      return Offset(x, y);
    }

    final path = Path();
    final first = toCanvas(route.first);
    path.moveTo(first.dx, first.dy);
    for (int i = 1; i < route.length; i++) {
      final pt = toCanvas(route[i]);
      path.lineTo(pt.dx, pt.dy);
    }

    // Route Outer Glow
    final glowPaint = Paint()
      ..color = glowColor
      ..strokeWidth = 14
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, glowPaint);

    // Route Core Line
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // Start Dot (Cyan/Emerald)
    const startColor = Color(0xFF10B981);
    canvas.drawCircle(first, 12, Paint()..color = startColor);
    canvas.drawCircle(
      first,
      20,
      Paint()
        ..color = startColor.withValues(alpha: 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );

    // End Dot (Amber with white center)
    final last = toCanvas(route.last);
    canvas.drawCircle(last, 12, Paint()..color = lineColor);
    canvas.drawCircle(last, 6, Paint()..color = Colors.white);
    canvas.drawCircle(
      last,
      20,
      Paint()
        ..color = lineColor.withValues(alpha: 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }

  @override
  bool shouldRepaint(covariant _ShareRouteCanvasPainter oldDelegate) {
    return oldDelegate.route != route ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.glowColor != glowColor;
  }
}

class _ShareCardGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.02)
      ..strokeWidth = 1.0;
    const step = 48.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/features/trip_history/viewmodel/trip_history_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/ui/theme/app_theme.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';

class TripHistoryScreen extends ConsumerWidget {
  const TripHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(tripHistoryProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _GridPainter())),
          SafeArea(
            child: Column(
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      if (context.canPop()) ...[
                        GestureDetector(
                          onTap: () => context.pop(),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF111111),
                              border: Border.all(color: const Color(0xFF222222)),
                            ),
                            child: const Icon(
                              Icons.arrow_back_ios_new,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                      ],
                      const Text(
                        'HISTORY',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 4,
                        ),
                      ),
                      const Spacer(),
                    ],
                  ),
                ),

                // Body
                Expanded(
                  child: state.isLoading && state.trips.isEmpty
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white24,
                            strokeWidth: 2,
                          ),
                        )
                      : state.trips.isEmpty
                      ? _buildEmptyState(context)
                      : RefreshIndicator(
                          color: Colors.white,
                          backgroundColor: const Color(0xFF111111),
                          onRefresh: () =>
                              ref.read(tripHistoryProvider.notifier).refresh(),
                          child: ListView.builder(
                            physics: const BouncingScrollPhysics(
                              parent: AlwaysScrollableScrollPhysics(),
                            ),
                            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                            itemCount:
                                state.trips.length + (state.hasMore ? 1 : 0),
                            itemBuilder: (_, i) {
                              if (i == state.trips.length) {
                                ref
                                    .read(tripHistoryProvider.notifier)
                                    .loadMore();
                                return const Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      color: Colors.white24,
                                      strokeWidth: 2,
                                    ),
                                  ),
                                );
                              }
                              return _TripCard(trip: state.trips[i]);
                            },
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF222222)),
            ),
            child: Icon(
              Icons.directions_car_outlined,
              size: 32,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'NO TRIPS YET',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Colors.white.withValues(alpha: 0.5),
              letterSpacing: 3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Start driving to see your history',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 28),
          MaterialButton(
            onPressed: () => context.go('/'),
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            elevation: 0,
            child: const Text(
              'START FIRST TRIP',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w900,
                fontSize: 12,
                letterSpacing: 2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Trip Card (matching reference: vertical layout) ──────────────────────────

class _TripCard extends ConsumerWidget {
  final Trip trip;

  const _TripCard({required this.trip});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final dateFormat = DateFormat('MMM d, yyyy');
    final timeFormat = DateFormat('h:mm a');
    final analytics = trip.analytics;
    final score = analytics?.overallScore ?? 0;
    final grade = analytics?.grade ?? '-';
    final gradeColor = AppTheme.gradeColor(grade);

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: () => context.push('/trip-recap/${trip.id}', extra: trip),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0D0F14),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF1A2030)),
            boxShadow: const [
              BoxShadow(color: Color(0xCC000000), blurRadius: 20),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Top section: Name + Grade + Score ──
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                child: Row(
                  children: [
                    // Trip name
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              trip.name ?? dateFormat.format(trip.startTime),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: Colors.white,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 10),
                          // Grade badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: gradeColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: gradeColor.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              'GRADE $grade',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: gradeColor,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ),
                          if (trip.isBusiness) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF00E676,
                                ).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: const Color(
                                    0xFF00E676,
                                  ).withValues(alpha: 0.4),
                                ),
                              ),
                              child: const Text(
                                '💼 BIZ',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF00E676),
                                  letterSpacing: 1,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Score
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          score.toStringAsFixed(0),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            color: Color(0xFF4DB8FF),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'SCORE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF4DB8FF),
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Date + Time ──
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
                child: Text(
                  '${dateFormat.format(trip.startTime)} \u2022 ${timeFormat.format(trip.startTime)}',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.4),
                  ),
                ),
              ),

              // ── Divider ──
              Container(height: 1, color: const Color(0xFF1A2030)),

              // ── Stats Row: DISTANCE | DURATION | AVG SPEED ──
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 0,
                  vertical: 14,
                ),
                child: IntrinsicHeight(
                  child: Row(
                    children: [
                      _StatColumn(
                        label: 'DISTANCE',
                        value: analytics != null
                            ? unit.formatDistanceValue(
                                analytics.totalDistanceKm,
                                decimals: 1,
                              )
                            : '0',
                        unit: unit.distanceLabelLower,
                      ),
                      Container(width: 1, color: const Color(0xFF1A2030)),
                      _StatColumn(
                        label: 'DURATION',
                        value: _formatDurationValue(trip.duration),
                        unit: _formatDurationUnit(trip.duration),
                      ),
                      Container(width: 1, color: const Color(0xFF1A2030)),
                      _StatColumn(
                        label: 'AVG SPEED',
                        value: analytics != null
                            ? unit.formatSpeedValue(analytics.avgSpeedKmh)
                            : '0',
                        unit: unit.speedLabelLower,
                      ),
                    ],
                  ),
                ),
              ),

              // ── Route Map Preview ──
              if (trip.route.length >= 2)
                Container(
                  height: 120,
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Color(0xFF080A0F),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(6),
                      bottomRight: Radius.circular(6),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(6),
                      bottomRight: Radius.circular(6),
                    ),
                    child: Stack(
                      children: [
                        // Mini grid on route area
                        Positioned.fill(
                          child: CustomPaint(painter: _MiniGridPainter()),
                        ),
                        // Route path
                        Positioned.fill(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: CustomPaint(
                              painter: _RoutePainter(route: trip.route),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Container(
                  height: 120,
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Color(0xFF080A0F),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(6),
                      bottomRight: Radius.circular(6),
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.map_outlined,
                          size: 24,
                          color: Colors.white.withValues(alpha: 0.15),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'ROUTE MAP UNAVAILABLE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: Colors.white.withValues(alpha: 0.2),
                            letterSpacing: 2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Trip was too short to map.',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDurationValue(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h > 0) return '$h';
    return '$m';
  }

  String _formatDurationUnit(Duration d) {
    final h = d.inHours;
    if (h > 0) return 'hr';
    return 'min';
  }
}

// ── Stat Column for the stats row ────────────────────────────────────────────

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
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.4),
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                unit,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Route Painter (draws GPS path) ───────────────────────────────────────────

class _RoutePainter extends CustomPainter {
  final List<GpsPoint> route;

  _RoutePainter({required this.route});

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
    final halfRange = range / 2 * 1.15; // 15% padding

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

    // Glow
    final glowPaint = Paint()
      ..color = const Color(0xFF4DB8FF).withValues(alpha: 0.15)
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();
    final first = toCanvas(route.first);
    path.moveTo(first.dx, first.dy);
    for (int i = 1; i < route.length; i++) {
      final pt = toCanvas(route[i]);
      path.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(path, glowPaint);

    // Main line
    final linePaint = Paint()
      ..color = const Color(0xFFCCE8FF)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // Start dot
    canvas.drawCircle(first, 4, Paint()..color = const Color(0xFFCCE8FF));
    canvas.drawCircle(
      first,
      7,
      Paint()
        ..color = const Color(0xFF4DB8FF).withValues(alpha: 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _RoutePainter old) => old.route != route;
}

// ── Mini Grid for route area ─────────────────────────────────────────────────

class _MiniGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.04)
      ..strokeWidth = 0.5;
    const step = 30.0;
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

// ── Background Grid ──────────────────────────────────────────────────────────

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
      ..strokeWidth = 0.5;
    const step = 50.0;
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

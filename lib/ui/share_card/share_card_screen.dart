import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/services/share_card_generator/share_card_generator.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/theme/app_theme.dart';
import 'package:trip_pulse_ai/ui/widgets/premium_gate.dart';
import 'package:go_router/go_router.dart';

class ShareCardScreen extends ConsumerStatefulWidget {
  final TripAnalytics analytics;
  final String tripName;
  final DateTime tripDate;
  final List<GpsPoint> route;

  const ShareCardScreen({
    super.key,
    required this.analytics,
    required this.tripName,
    required this.tripDate,
    required this.route,
  });

  @override
  ConsumerState<ShareCardScreen> createState() => _ShareCardScreenState();
}

class _ShareCardScreenState extends ConsumerState<ShareCardScreen> {
  final GlobalKey _cardKey = GlobalKey();
  bool _isSharing = false;
  Vehicle _vehicle = Vehicle.empty;

  @override
  void initState() {
    super.initState();
    _loadVehicle();
  }

  Future<void> _loadVehicle() async {
    final v = await ref.read(userProfileServiceProvider).getVehicle();
    if (mounted) setState(() => _vehicle = v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Grid overlay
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
                      const Text(
                        'SHARE TRIP',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 4,
                        ),
                      ),
                    ],
                  ),
                ),

                // Content
                Expanded(
                  child: PremiumGate(
                    feature: PremiumFeature.customShareCards,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                      child: Column(
                        children: [
                          // ── The share card ──
                          RepaintBoundary(
                            key: _cardKey,
                            child: _ShareCardWidget(
                              analytics: widget.analytics,
                              tripName: widget.tripName,
                              tripDate: widget.tripDate,
                              route: widget.route,
                              vehicle: _vehicle,
                            ),
                          ),
                          const SizedBox(height: 28),

                          // ── Share label ──
                          Text(
                            'SHARE TO',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white.withValues(alpha: 0.4),
                              letterSpacing: 3,
                            ),
                          ),
                          const SizedBox(height: 16),

                          // ── Share buttons ──
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              _ShareButton(
                                icon: Icons.camera_alt_rounded,
                                label: 'INSTAGRAM',
                                onTap: () =>
                                    _share(ShareCardGenerator.shareToInstagram),
                              ),
                              _ShareButton(
                                icon: Icons.music_note_rounded,
                                label: 'TIKTOK',
                                onTap: () =>
                                    _share(ShareCardGenerator.shareToTikTok),
                              ),
                              _ShareButton(
                                icon: Icons.chat_rounded,
                                label: 'WHATSAPP',
                                onTap: () =>
                                    _share(ShareCardGenerator.shareToWhatsApp),
                              ),
                              _ShareButton(
                                icon: Icons.alternate_email_rounded,
                                label: 'TWITTER',
                                onTap: () =>
                                    _share(ShareCardGenerator.shareToTwitter),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),

                          // ── General share ──
                          GestureDetector(
                            onTap: () => _share(({
                              required GlobalKey<State<StatefulWidget>>
                              repaintKey,
                            }) async {
                              await ShareCardGenerator.captureAndShare(
                                repaintKey: repaintKey,
                                shareText:
                                    'My TripPulse AI Score: ${widget.analytics.overallScore.toStringAsFixed(0)}/100 (${widget.analytics.grade})${_vehicle.isNotEmpty ? ' in ${_vehicle.fullName}' : ''} 🚗',
                              );
                            }),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                color: const Color(0xFF111111),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: const Color(0xFF222222),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.share_rounded,
                                    size: 16,
                                    color: Colors.white.withValues(alpha: 0.5),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'MORE OPTIONS',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white.withValues(
                                        alpha: 0.5,
                                      ),
                                      letterSpacing: 2,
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
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _share(
    Future<void> Function({required GlobalKey repaintKey}) shareFn,
  ) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await shareFn(repaintKey: _cardKey);
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }
}

// ─── The Share Card ───────────────────────────────────────────────────────────

class _ShareCardWidget extends ConsumerWidget {
  final TripAnalytics analytics;
  final String tripName;
  final DateTime tripDate;
  final List<GpsPoint> route;
  final Vehicle vehicle;

  const _ShareCardWidget({
    required this.analytics,
    required this.tripName,
    required this.tripDate,
    required this.route,
    this.vehicle = Vehicle.empty,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final gradeColor = AppTheme.gradeColor(analytics.grade);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0A0C10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF1A2030)),
        boxShadow: const [BoxShadow(color: Color(0xCC000000), blurRadius: 30)],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Stack(
          children: [
            // Grid background
            Positioned.fill(child: CustomPaint(painter: _MiniGridPainter())),

            // Content
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ── Header: Brand + Grade ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'TRIPRANK AI',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 3,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: gradeColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: gradeColor.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Text(
                          'GRADE ${analytics.grade}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: gradeColor,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ── Score Hero ──
                  Center(
                    child: Column(
                      children: [
                        Text(
                          analytics.overallScore.toStringAsFixed(0),
                          style: const TextStyle(
                            fontSize: 72,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            color: Colors.white,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'DRIVER SCORE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.4),
                            letterSpacing: 3,
                          ),
                        ),
                        if (vehicle.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF131926),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF2C394F),
                                width: 0.9,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  vehicle.emoji,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  vehicle.fullName.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.5,
                                    color: Color(0xFF4DB8FF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ── Route Map Preview ──
                  if (route.length >= 2) ...[
                    Container(
                      height: 100,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFF060810),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFF1A2030)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: CustomPaint(
                            painter: _RoutePreviewPainter(route: route),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // ── Stats Grid ──
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF060810),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF1A2030)),
                    ),
                    child: Column(
                      children: [
                        IntrinsicHeight(
                          child: Row(
                            children: [
                              _StatTile(
                                label: 'DISTANCE',
                                value: unit.formatDistanceValue(
                                  analytics.totalDistanceKm,
                                ),
                                unit: unit.distanceLabelLower,
                              ),
                              Container(
                                width: 1,
                                color: const Color(0xFF1A2030),
                              ),
                              _StatTile(
                                label: 'DURATION',
                                value: _fmtDurVal(analytics.totalDuration),
                                unit: _fmtDurUnit(analytics.totalDuration),
                              ),
                              Container(
                                width: 1,
                                color: const Color(0xFF1A2030),
                              ),
                              _StatTile(
                                label: 'AVG SPEED',
                                value: unit.formatSpeedValue(
                                  analytics.avgSpeedKmh,
                                ),
                                unit: unit.speedLabelLower,
                              ),
                            ],
                          ),
                        ),
                        Container(height: 1, color: const Color(0xFF1A2030)),
                        IntrinsicHeight(
                          child: Row(
                            children: [
                              _StatTile(
                                label: 'MAX SPEED',
                                value: unit.formatSpeedValue(
                                  analytics.maxSpeedKmh,
                                ),
                                unit: unit.speedLabelLower,
                              ),
                              Container(
                                width: 1,
                                color: const Color(0xFF1A2030),
                              ),
                              _StatTile(
                                label: 'SCORE',
                                value: analytics.overallScore.toStringAsFixed(
                                  0,
                                ),
                                unit: 'pts',
                              ),
                              Container(
                                width: 1,
                                color: const Color(0xFF1A2030),
                              ),
                              _StatTile(
                                label: 'FUEL EST.',
                                value: analytics.fuelEfficiencyEstimate
                                    .toStringAsFixed(1),
                                unit: 'L/100km',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // ── Footer ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tripName.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.3),
                          letterSpacing: 1.5,
                        ),
                      ),
                      Text(
                        _formatDate(tripDate),
                        style: TextStyle(
                          fontSize: 10,
                          color: Colors.white.withValues(alpha: 0.3),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Top accent line
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                height: 2,
                color: Colors.white.withValues(alpha: 0.1),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtDurVal(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    final s = d.inSeconds % 60;
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}';
    if (m > 0) return '$m';
    return '$s';
  }

  String _fmtDurUnit(Duration d) {
    if (d.inHours > 0) return 'hr';
    if (d.inMinutes > 0) return 'min';
    return 'sec';
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}

// ─── Stat Tile ────────────────────────────────────────────────────────────────

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String unit;

  const _StatTile({
    required this.label,
    required this.value,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.35),
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    color: Colors.white,
                  ),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 2),
                  Text(
                    unit,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.35),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Route Preview Painter ────────────────────────────────────────────────────

class _RoutePreviewPainter extends CustomPainter {
  final List<GpsPoint> route;

  _RoutePreviewPainter({required this.route});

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
    final halfRange = range / 2 * 1.15;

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

    // End dot
    final last = toCanvas(route.last);
    canvas.drawCircle(last, 3, Paint()..color = const Color(0xFF4DB8FF));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─── Share Button ─────────────────────────────────────────────────────────────

class _ShareButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ShareButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF222222)),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.4),
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Grid Painters ────────────────────────────────────────────────────────────

class _MiniGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.03)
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

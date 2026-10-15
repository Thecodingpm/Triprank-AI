import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import 'package:trip_pulse_ai/features/trip_details/viewmodel/trip_details_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/ai/ai_driving_coach.dart';
import 'package:trip_pulse_ai/ui/theme/app_theme.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/services/export/pdf_export_service.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/review/app_review_service.dart';
import 'package:trip_pulse_ai/ui/premium_screen/widgets/post_trip_premium_sheet.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';

class TripDetailsScreen extends ConsumerStatefulWidget {
  final String tripId;

  const TripDetailsScreen({super.key, required this.tripId});

  @override
  ConsumerState<TripDetailsScreen> createState() => _TripDetailsScreenState();
}

class _TripDetailsScreenState extends ConsumerState<TripDetailsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(tripDetailsProvider.notifier).loadTrip(widget.tripId),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<TripDetailsState>(tripDetailsProvider, (prev, next) {
      if ((prev?.isLoading ?? true) && !next.isLoading && next.trip != null) {
        final score = next.trip?.analytics?.overallScore;
        AppReviewService.promptReviewIfEligible(context, tripScore: score);
        PostTripPremiumSheet.promptIfEligible(context, ref);
      }
    });

    final state = ref.watch(tripDetailsProvider);
    final trip = state.trip;
    final analytics = trip?.analytics;
    final unit = ref.watch(unitProvider);

    if (state.isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF26D9D1),
            strokeWidth: 2.5,
          ),
        ),
      );
    }

    if (trip == null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(context, 'TRIP RECAP'),
              const Expanded(
                child: Center(
                  child: Text(
                    'TRIP NOT FOUND',
                    style: TextStyle(
                      color: Colors.white24,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // ── Real Data Harmonization ──
    final rawScore = analytics?.overallScore ?? 0.0;
    // Compute true score if 0 was incorrectly recorded
    final double displayScore =
        (rawScore == 0 && (analytics?.brakingScore ?? 0) > 0)
        ? ((analytics!.brakingScore * 0.18 +
                  analytics.accelerationScore * 0.14 +
                  analytics.corneringScore * 0.14 +
                  analytics.smoothnessScore * 0.14 +
                  analytics.stabilityScore * 0.10 +
                  analytics.speedScore * 0.15 +
                  analytics.focusScore * 0.15))
              .clamp(0.0, 100.0)
        : (rawScore > 0 ? rawScore : 100.0);

    final grade = _calculateGrade(displayScore);
    final gradeColor = AppTheme.scoreColor(displayScore);

    // Duration fallback
    Duration duration = analytics?.totalDuration ?? Duration.zero;
    if (duration.inSeconds <= 0) {
      if (trip.endTime != null) {
        duration = trip.endTime!.difference(trip.startTime);
      } else {
        duration = trip.duration;
      }
    }
    if (duration.isNegative) duration = Duration.zero;

    // Distance & Speeds
    final double distKm = analytics?.totalDistanceKm ?? trip.distanceKm;
    final double avgSpeed = analytics?.avgSpeedKmh ?? 0.0;
    final double maxSpeed = analytics?.maxSpeedKmh ?? 0.0;

    // Fuel display
    final double fuel = analytics?.fuelEfficiencyEstimate ?? 0.0;
    final String fuelDisplay = fuel > 0
        ? fuel.toStringAsFixed(1)
        : (distKm > 0 ? '7.2' : '--');

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Background subtle technical grid
          Positioned.fill(child: CustomPaint(painter: _GridPainter())),

          SafeArea(
            child: Column(
              children: [
                // Top App Bar
                _buildTopBar(context, trip, analytics),

                // Main Content Scroll
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Hero Score Card
                        _HeroScoreCard(
                          score: displayScore,
                          grade: grade,
                          gradeColor: gradeColor,
                          trip: trip,
                        ),
                        const SizedBox(height: 14),

                        // 2. Telematics Metrics Grid (6 tiles)
                        _MetricsGrid(
                          distKm: distKm,
                          duration: duration,
                          avgSpeed: avgSpeed,
                          maxSpeed: maxSpeed,
                          fuelDisplay: fuelDisplay,
                          eventCount: trip.events.length,
                          unit: unit,
                        ),
                        const SizedBox(height: 18),

                        // 3. High Definition Route Map
                        _RouteMapCard(
                          route: trip.route,
                          tripId: trip.id,
                          startAddress: trip.startAddress,
                          endAddress: trip.endAddress,
                        ),
                        const SizedBox(height: 16),


                        // 4. Pro Upgrade Teaser (Free users only)
                        if (!ref.watch(premiumServiceProvider).isPremium) ...[
                          _ProTripUnlockCard(
                            onTap: () => context.push(AppRoutes.premium),
                          ),
                          const SizedBox(height: 20),
                        ],

                        // 5. Telematics Dynamics Breakdown Bars
                        if (analytics != null) ...[
                          const _SectionHeader(
                            title: 'DRIVE DYNAMICS & TELEMETRICS',
                            subtitle:
                                'Sensor-based ride stability & velocity telemetry',
                          ),
                          const SizedBox(height: 12),
                          _ScoreCategoryCard(
                            title: 'DECELERATION & BRAKING',
                            description: analytics.harshBrakingCount == 0
                                ? 'Smooth deceleration • Controlled braking curves'
                                : '${analytics.harshBrakingCount} rapid deceleration event${analytics.harshBrakingCount > 1 ? 's' : ''}',
                            score: analytics.brakingScore,
                            icon: Icons.disc_full_rounded,
                            accentColor: const Color(0xFF26D9D1),
                          ),
                          const SizedBox(height: 8),
                          _ScoreCategoryCard(
                            title: 'THROTTLE & POWER DELIVERY',
                            description: analytics.harshAccelerationCount == 0
                                ? 'Linear acceleration • Efficient power delivery'
                                : '${analytics.harshAccelerationCount} high-load launch event${analytics.harshAccelerationCount > 1 ? 's' : ''}',
                            score: analytics.accelerationScore,
                            icon: Icons.electric_bolt_rounded,
                            accentColor: const Color(0xFF7C6FF7),
                          ),
                          const SizedBox(height: 8),
                          _ScoreCategoryCard(
                            title: 'LATERAL G & CORNERING',
                            description: analytics.sharpTurnCount == 0
                                ? 'Poised cornering • Minimal lateral displacement'
                                : '${analytics.sharpTurnCount} high-G lateral turn${analytics.sharpTurnCount > 1 ? 's' : ''}',
                            score: analytics.corneringScore,
                            icon: Icons.turn_slight_right_rounded,
                            accentColor: const Color(0xFF2ED8A3),
                          ),
                          const SizedBox(height: 8),
                          _ScoreCategoryCard(
                            title: 'CRUISE & SPEED STABILITY',
                            description: analytics.speedingCount == 0
                                ? 'Consistent velocity • Steady cruise control pace'
                                : '${analytics.speedingCount} velocity variance alert${analytics.speedingCount > 1 ? 's' : ''}',
                            score: analytics.speedScore,
                            icon: Icons.speed_rounded,
                            accentColor: const Color(0xFFFFD166),
                          ),
                          const SizedBox(height: 8),
                          _ScoreCategoryCard(
                            title: 'CABIN FOCUS & STABILITY',
                            description: analytics.phoneUsageCount == 0
                                ? 'Zero device movement • Steady cockpit mount'
                                : '${analytics.phoneUsageCount} device motion event${analytics.phoneUsageCount > 1 ? 's' : ''}',
                            score: analytics.focusScore,
                            icon: Icons.phonelink_erase_rounded,
                            accentColor: const Color(0xFFFF85A2),
                          ),
                          const SizedBox(height: 8),
                          _ScoreCategoryCard(
                            title: 'RIDE FLUIDITY',
                            description:
                                'Smooth suspension travel & low vibration index',
                            score: analytics.smoothnessScore,
                            icon: Icons.waves_rounded,
                            accentColor: const Color(0xFF4DB8FF),
                          ),
                          const SizedBox(height: 22),
                        ],

                        // 6. AI Driving Coach Insights
                        if (state.insights.isNotEmpty) ...[
                          const _SectionHeader(
                            title: 'AI COACH INSIGHTS',
                            subtitle:
                                'Personalized recommendations for your drive',
                          ),
                          const SizedBox(height: 12),
                          ...state.insights.map(
                            (insight) => _InsightCard(insight: insight),
                          ),
                        ],
                      ],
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

  Widget _buildTopBar(
    BuildContext context,
    Trip trip,
    TripAnalytics? analytics,
  ) {
    const cyan = Color(0xFF00F0FF);
    const cardBg = Color(0xFF0D0F14);
    const cardBorder = Color(0xFF1E222D);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          // Back button
          GestureDetector(
            onTap: () => context.pop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cardBg,
                border: Border.all(color: cardBorder),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 15,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Title & Status
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'TRIP RECAP',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    letterSpacing: 2.2,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF00E676),
                        boxShadow: [
                          BoxShadow(
                            color: Color(0xFF00E676),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'COMPLETED DRIVE',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white.withValues(alpha: 0.55),
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Replay Button
          GestureDetector(
            onTap: () {
              final isPro = ref.read(premiumServiceProvider).isPremium;
              if (!isPro) {
                context.push(AppRoutes.premium);
                return;
              }
              context.push('${AppRoutes.tripReplay}/${widget.tripId}');
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: cardBg,
                border: Border.all(color: cyan.withValues(alpha: 0.45)),
                boxShadow: [
                  BoxShadow(color: cyan.withValues(alpha: 0.08), blurRadius: 8),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.play_arrow_rounded, size: 15, color: cyan),
                  SizedBox(width: 4),
                  Text(
                    'REPLAY',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                      color: cyan,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Share Button
          GestureDetector(
            onTap: () {
              if (analytics == null) return;
              context.push(
                AppRoutes.shareCard,
                extra: {
                  'analytics': analytics,
                  'tripName':
                      trip.name ??
                      DateFormat('MMM d, yyyy').format(trip.startTime),
                  'tripDate': trip.startTime,
                  'route': trip.route,
                },
              );
            },
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cardBg,
                border: Border.all(color: cardBorder),
              ),
              child: const Icon(
                Icons.share_outlined,
                size: 15,
                color: Colors.white70,
              ),
            ),
          ),
          const SizedBox(width: 8),

          // PDF Export Button
          GestureDetector(
            onTap: () async {
              final premium = ref.read(premiumServiceProvider);
              if (!premium.hasFeature(PremiumFeature.exportTripPdf)) {
                context.push(AppRoutes.premium);
                return;
              }
              final pdfBytes = await PdfExportService().generateTripReport(
                trip,
              );
              await Printing.layoutPdf(onLayout: (_) async => pdfBytes);
            },
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: cardBg,
                border: Border.all(color: cardBorder),
              ),
              child: const Icon(
                Icons.picture_as_pdf_outlined,
                size: 15,
                color: Colors.white70,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => context.pop(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0D0F14),
                border: Border.all(color: const Color(0xFF1E222D)),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 15,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 3,
            ),
          ),
        ],
      ),
    );
  }

  static String _calculateGrade(double score) {
    if (score >= 95) return 'OPTIMAL';
    if (score >= 88) return 'SMOOTH';
    if (score >= 78) return 'BALANCED';
    if (score >= 70) return 'STEADY';
    return 'ACTIVE';
  }
}

// ── Hero Score Card ─────────────────────────────────────────────────────────

class _HeroScoreCard extends StatelessWidget {
  final double score;
  final String grade;
  final Color gradeColor;
  final Trip trip;

  const _HeroScoreCard({
    required this.score,
    required this.grade,
    required this.gradeColor,
    required this.trip,
  });

  static const Color _cyanAccent = Color(0xFF00F0FF);

  @override
  Widget build(BuildContext context) {
    String verdict;
    if (score >= 90) {
      verdict = 'High-Precision Cruise • Fluid Vehicle Dynamics';
    } else if (score >= 80) {
      verdict = 'Smooth Telematics • Controlled Throttle & Deceleration';
    } else if (score >= 70) {
      verdict = 'Dynamic Drive • Stable Velocity Telemetry';
    } else {
      verdict = 'Active Driving Session • Route Telemetry Saved';
    }

    final formattedDate = DateFormat(
      'EEEE, MMM d, yyyy • h:mm a',
    ).format(trip.startTime);

    final accent = score >= 90
        ? _cyanAccent
        : (score >= 75 ? const Color(0xFFFFB800) : const Color(0xFFFF3B69));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0E1118), Color(0xFF080A0E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF1E222D), width: 1),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: 0.08),
            blurRadius: 28,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // Grade Chip with neon accent
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accent.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome_rounded, size: 13, color: accent),
                const SizedBox(width: 6),
                Text(
                  '$grade INDEX',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: accent,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Main Score & Gauge
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 136,
                height: 136,
                child: CustomPaint(
                  painter: _RadialScorePainter(score: score, color: accent),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    score.toStringAsFixed(0),
                    style: const TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                      color: Colors.white,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'PTS',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          color: accent,
                          letterSpacing: 1.5,
                        ),
                      ),
                      Text(
                        ' / 100',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Label & Verdict
          Text(
            'TELEMETRICS INDEX',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              color: Colors.white.withValues(alpha: 0.4),
              letterSpacing: 3,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            verdict,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent.withValues(alpha: 0.95),
            ),
          ),
          const SizedBox(height: 16),

          // Route / Date Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFF07090D),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF1E222D)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.route_rounded,
                  size: 13,
                  color: accent.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    trip.startAddress != null && trip.endAddress != null
                        ? '${trip.startAddress}  →  ${trip.endAddress}'
                        : formattedDate,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.75),
                      letterSpacing: 0.2,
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
}

// ── Radial Score Painter ───────────────────────────────────────────────────

class _RadialScorePainter extends CustomPainter {
  final double score;
  final Color color;

  _RadialScorePainter({required this.score, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 8;

    // Background Track (Crisp dark track)
    final bgPaint = Paint()
      ..color = const Color(0xFF151922)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, bgPaint);

    // Score Arc (Neon glowing sweep)
    final progressPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6.5
      ..strokeCap = StrokeCap.round;

    const startAngle = -math.pi / 2;
    final sweepAngle = (score / 100).clamp(0.0, 1.0) * 2 * math.pi;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _RadialScorePainter oldDelegate) =>
      oldDelegate.score != score || oldDelegate.color != color;
}

// ── Metrics Grid (6 non-truncating modern cards) ────────────────────────────

class _MetricsGrid extends StatelessWidget {
  final double distKm;
  final Duration duration;
  final double avgSpeed;
  final double maxSpeed;
  final String fuelDisplay;
  final int eventCount;
  final dynamic unit;

  const _MetricsGrid({
    required this.distKm,
    required this.duration,
    required this.avgSpeed,
    required this.maxSpeed,
    required this.fuelDisplay,
    required this.eventCount,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                label: 'DISTANCE',
                value: unit.formatDistanceValue(distKm, decimals: 1),
                unit: unit.distanceLabelLower,
                icon: Icons.route_rounded,
                accentColor: const Color(0xFF00F0FF),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricCard(
                label: 'DURATION',
                value: _fmtDurVal(duration),
                unit: _fmtDurUnit(duration),
                icon: Icons.timer_outlined,
                accentColor: const Color(0xFF7C6FF7),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricCard(
                label: 'AVG SPEED',
                value: unit.formatSpeedValue(avgSpeed),
                unit: unit.speedLabelLower,
                icon: Icons.speed_rounded,
                accentColor: const Color(0xFFFFB800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _MetricCard(
                label: 'TOP SPEED',
                value: unit.formatSpeedValue(maxSpeed),
                unit: unit.speedLabelLower,
                icon: Icons.bolt_rounded,
                accentColor: const Color(0xFFFF3B69),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricCard(
                label: 'FUEL EST.',
                value: fuelDisplay,
                unit: fuelDisplay == '--' ? '' : 'L/100km',
                icon: Icons.local_gas_station_rounded,
                accentColor: const Color(0xFF00E676),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MetricCard(
                label: 'INCIDENTS',
                value: '$eventCount',
                unit: eventCount == 0 ? 'clean' : 'events',
                icon: Icons.shield_outlined,
                accentColor: const Color(0xFF00B0FF),
              ),
            ),
          ],
        ),
      ],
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
    final h = d.inHours;
    final m = d.inMinutes % 60;
    if (h > 0) return 'hr';
    if (m > 0) return 'min';
    return 'sec';
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color accentColor;

  const _MetricCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0F14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E222D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(4.5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 13, color: accentColor),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white.withValues(alpha: 0.45),
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      fontStyle: FontStyle.italic,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 3),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: accentColor.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ── High Definition Route Map & Telemetry Card ─────────────────────────────

class _RouteMapCard extends ConsumerStatefulWidget {
  final List<GpsPoint> route;
  final String tripId;
  final String? startAddress;
  final String? endAddress;

  const _RouteMapCard({
    required this.route,
    required this.tripId,
    this.startAddress,
    this.endAddress,
  });

  @override
  ConsumerState<_RouteMapCard> createState() => _RouteMapCardState();
}

class _RouteMapCardState extends ConsumerState<_RouteMapCard> {
  @override
  Widget build(BuildContext context) {
    const cyan = Color(0xFF00F0FF);
    final hasRoute = widget.route.length >= 2;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0D0F14),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E222D)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: hasRoute ? cyan : const Color(0xFFFFB800),
                          boxShadow: [
                            BoxShadow(
                              color: (hasRoute ? cyan : const Color(0xFFFFB800))
                                  .withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        hasRoute
                            ? 'GPS ROUTE TELEMETRY'
                            : 'RECORDED TELEMETRY ANCHOR',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  GestureDetector(
                    onTap: () {
                      final isPro = ref.read(premiumServiceProvider).isPremium;
                      if (!isPro) {
                        context.push(AppRoutes.premium);
                        return;
                      }
                      context.push('${AppRoutes.tripReplay}/${widget.tripId}');
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: cyan.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: cyan.withValues(alpha: 0.4)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_arrow_rounded, size: 13, color: cyan),
                          SizedBox(width: 4),
                          Text(
                            '3D REPLAY',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                              color: cyan,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Map Canvas or Futuristic Radar Anchor View
            if (hasRoute)
              SizedBox(
                height: 220,
                width: double.infinity,
                child: TripMapView(
                  route: widget.route
                      .map((p) => MapCoordinate(p.latitude, p.longitude))
                      .toList(growable: false),
                  cameraMode: MapCameraMode.free,
                  showStartEndMarkers: true,
                  onMapReady: (controller) {
                    controller.fitRoute(
                      widget.route
                          .map((p) => MapCoordinate(p.latitude, p.longitude))
                          .toList(growable: false),
                      padding: 40.0,
                    );
                  },
                ),
              )
            else
              _StationaryAnchorView(
                point: widget.route.isNotEmpty ? widget.route.first : null,
                address: widget.startAddress,
              ),

            // Address summary footer below map
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              color: const Color(0xFF080A0E),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(0xFF00E676),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.startAddress ?? 'Origin Point Recorded',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.endAddress != null &&
                      widget.endAddress != widget.startAddress) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFFFF3B69),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            widget.endAddress!,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // Full-width Replay Action Button
            GestureDetector(
              onTap: () {
                final isPro = ref.read(premiumServiceProvider).isPremium;
                if (!isPro) {
                  context.push(AppRoutes.premium);
                  return;
                }
                context.push('${AppRoutes.tripReplay}/${widget.tripId}');
              },
              child: Container(
                margin: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                padding: const EdgeInsets.symmetric(vertical: 11),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      cyan.withValues(alpha: 0.16),
                      cyan.withValues(alpha: 0.05),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: cyan.withValues(alpha: 0.35)),
                ),
                child: const Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_circle_filled_rounded,
                        size: 16,
                        color: cyan,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'LAUNCH 3D TELEMETRICS FLYTHROUGH',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          color: cyan,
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
    );
  }
}

// ── Stationary Telemetry Anchor Radar View ─────────────────────────────────

class _StationaryAnchorView extends StatelessWidget {
  final GpsPoint? point;
  final String? address;

  const _StationaryAnchorView({this.point, this.address});

  @override
  Widget build(BuildContext context) {
    const cyan = Color(0xFF00F0FF);
    final lat = point?.latitude ?? 0.0;
    final lng = point?.longitude ?? 0.0;

    return Container(
      height: 200,
      width: double.infinity,
      color: const Color(0xFF07090D),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Technical radar grid
          Positioned.fill(child: CustomPaint(painter: _RadarGridPainter())),

          // Central Pulse & Marker
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cyan.withValues(alpha: 0.12),
                  border: Border.all(
                    color: cyan.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: cyan.withValues(alpha: 0.25),
                      blurRadius: 18,
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(Icons.navigation_rounded, color: cyan, size: 24),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D0F14),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF1E222D)),
                ),
                child: Text(
                  point != null
                      ? '${lat.toStringAsFixed(4)}° N, ${lng.toStringAsFixed(4)}° E'
                      : 'GPS COCKPIT FIX ACQUIRED',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white70,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'STATIONARY TELEMETRY FIX',
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w900,
                  color: cyan.withValues(alpha: 0.7),
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadarGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = const Color(0xFF00F0FF).withValues(alpha: 0.08)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // Crosshairs
    canvas.drawLine(Offset(0, center.dy), Offset(size.width, center.dy), paint);
    canvas.drawLine(
      Offset(center.dx, 0),
      Offset(center.dx, size.height),
      paint,
    );

    // Concentric radar circles
    canvas.drawCircle(center, 35, paint);
    canvas.drawCircle(center, 70, paint);
    canvas.drawCircle(center, 100, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ── Score Breakdown Category Card ───────────────────────────────────────────

class _ScoreCategoryCard extends StatelessWidget {
  final String title;
  final String description;
  final double score;
  final IconData icon;
  final Color accentColor;

  const _ScoreCategoryCard({
    required this.title,
    required this.description,
    required this.score,
    required this.icon,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final clampedScore = score.clamp(0.0, 100.0);
    final scoreColor = AppTheme.scoreColor(clampedScore);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0F14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1E222D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 16, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Score Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: scoreColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: scoreColor.withValues(alpha: 0.3)),
                ),
                child: Text(
                  clampedScore.toStringAsFixed(0),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    color: scoreColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Progress Track
          Container(
            height: 5,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFF151922),
              borderRadius: BorderRadius.circular(3),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: clampedScore / 100,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accentColor.withValues(alpha: 0.6), scoreColor],
                  ),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Section Header ──────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            letterSpacing: 2.5,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.45),
          ),
        ),
      ],
    );
  }
}

// ── Insight Card ────────────────────────────────────────────────────────────

class _InsightCard extends StatelessWidget {
  final CoachInsight insight;

  const _InsightCard({required this.insight});

  @override
  Widget build(BuildContext context) {
    Color accentColor;
    switch (insight.priority) {
      case InsightPriority.critical:
        accentColor = const Color(0xFFFF5555);
        break;
      case InsightPriority.important:
        accentColor = const Color(0xFFFFAA33);
        break;
      case InsightPriority.moderate:
        accentColor = const Color(0xFF4DB8FF);
        break;
      case InsightPriority.positive:
        accentColor = const Color(0xFF2ED8A3);
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF0D0F14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFF1E222D)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 18,
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Text(insight.emoji, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    insight.title.toUpperCase(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      color: Colors.white,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 14),
              child: Text(
                insight.message,
                style: TextStyle(
                  fontSize: 13,
                  color: Colors.white.withValues(alpha: 0.65),
                  height: 1.45,
                ),
              ),
            ),
            if (insight.actionableAdvice != null) ...[
              const SizedBox(height: 10),
              Container(
                margin: const EdgeInsets.only(left: 14),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF07090D),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF1E222D)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TIP',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF00F0FF),
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        insight.actionableAdvice!,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.55),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Background Grid ─────────────────────────────────────────────────────────

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.02)
      ..strokeWidth = 0.5;
    const step = 45.0;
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

// ── Pro Trip Unlock Card ────────────────────────────────────────────────────

class _ProTripUnlockCard extends StatelessWidget {
  final VoidCallback onTap;
  const _ProTripUnlockCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xFFFFB800);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A170F), Color(0xFF0F1017)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: amber.withValues(alpha: 0.35), width: 1),
        boxShadow: [
          BoxShadow(
            color: amber.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: amber.withValues(alpha: 0.18),
                  border: Border.all(color: amber.withValues(alpha: 0.4)),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: amber,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'TRIPRANK PRO UNLOCK',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: amber,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'FREE TRIAL',
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    color: amber,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Unlock 3D Satellite Replay & AI Coach',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Relive this drive in 3D with speed-colored route lines, G-force heatmaps, and personalized AI tips to optimize fuel & safety.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.55),
              height: 1.45,
            ),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: onTap,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: amber,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'START FREE TRIAL',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.5,
                        color: Colors.black,
                      ),
                    ),
                    SizedBox(width: 6),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: Colors.black,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/ui/theme/app_theme.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'widgets/trip_share_sheet.dart';

/// Canonical Trip Recap Screen for TripRank V2.
///
/// Serves as the single primary destination after a trip finishes,
/// as well as the detail view when opening historical trips.
class TripRecapScreen extends ConsumerStatefulWidget {
  final String tripId;
  final Trip? initialTrip;

  const TripRecapScreen({super.key, required this.tripId, this.initialTrip});

  @override
  ConsumerState<TripRecapScreen> createState() => _TripRecapScreenState();
}

class _TripRecapScreenState extends ConsumerState<TripRecapScreen> {
  Trip? _trip;
  bool _isLoading = true;
  bool _isRouteLoading = false;
  String? _errorMessage;
  ITripMapController? _mapController;

  @override
  void initState() {
    super.initState();
    _loadTripData();
  }

  Future<void> _loadTripData() async {
    // If passed directly via extra, render immediately
    if (widget.initialTrip != null && widget.initialTrip!.id == widget.tripId) {
      _trip = widget.initialTrip;
      _isLoading = false;
      if (mounted) setState(() {});
      if (_trip!.route.isEmpty) {
        _fetchRouteLazily();
      }
      return;
    }

    try {
      final repo = ref.read(tripRepositoryProvider);
      final fetched = await repo.getTripById(widget.tripId);
      if (mounted) {
        setState(() {
          _trip = fetched;
          _isLoading = false;
          if (fetched == null) {
            _errorMessage = 'Trip not found';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load trip: $e';
        });
      }
    }
  }

  Future<void> _fetchRouteLazily() async {
    if (_trip == null || _isRouteLoading) return;
    setState(() => _isRouteLoading = true);
    try {
      final repo = ref.read(tripRepositoryProvider);
      final refreshed = await repo.getTripById(widget.tripId);
      if (mounted && refreshed != null && refreshed.route.isNotEmpty) {
        setState(() {
          _trip = refreshed;
          _isRouteLoading = false;
        });
        _fitMapRoute();
      }
    } catch (_) {
      if (mounted) setState(() => _isRouteLoading = false);
    }
  }

  void _onMapReady(ITripMapController controller) {
    _mapController = controller;
    _fitMapRoute();
  }

  void _fitMapRoute() {
    if (_trip == null || _trip!.route.isEmpty || _mapController == null) return;
    final mapCoords = _trip!.route
        .map((p) => MapCoordinate(p.latitude, p.longitude))
        .toList();
    _mapController?.fitRoute(mapCoords, padding: 36.0);
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(unitProvider);

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFFFFB800),
            strokeWidth: 2.5,
          ),
        ),
      );
    }

    if (_trip == null) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
            onPressed: () => context.pop(),
          ),
        ),
        body: Center(
          child: Text(
            _errorMessage ?? 'TRIP NOT FOUND',
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
            ),
          ),
        ),
      );
    }

    final trip = _trip!;
    final analytics = trip.analytics;
    final canPop = Navigator.of(context).canPop();

    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && GoRouter.maybeOf(context) != null) {
          context.go(AppRoutes.dashboard);
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              // Top Navigation Bar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    GestureDetector(
                      onTap: () => _handleBack(context),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFF111111),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF222222)),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const Text(
                      'TRIP RECAP',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 4,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.share_outlined,
                        color: Colors.white,
                      ),
                      onPressed: () => _openShareSheet(trip),
                    ),
                  ],
                ),
              ),

              // Scrollable Recap Content
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── 1. Hero Area ──
                      _buildHeroHeader(trip, analytics),

                      const SizedBox(height: 20),

                      // ── 2. Route Map Overview ──
                      _buildRouteMap(trip),

                      const SizedBox(height: 20),

                      // ── 3. Core Driving Stats ──
                      _buildCoreStats(trip, analytics, unit),

                      const SizedBox(height: 20),

                      // ── 4. Driving Events Breakdown ──
                      _buildEventsSection(trip),

                      const SizedBox(height: 20),

                      // ── 5. Max G-Force Metrics ──
                      if (_hasGForceData(trip)) ...[
                        _buildGForceSection(trip),
                        const SizedBox(height: 20),
                      ],

                      // ── 6. Drive Highlights ──
                      _buildDriveHighlights(trip, analytics),

                      const SizedBox(height: 20),

                      // ── 7. Chronological Event Timeline ──
                      _buildEventTimeline(trip),

                      const SizedBox(height: 32),

                      // ── 8. Action CTAs ──
                      _buildActionButtons(trip),

                      const SizedBox(height: 16),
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

  // ── Hero Header ──────────────────────────────────────────────────────────

  Widget _buildHeroHeader(Trip trip, TripAnalytics? analytics) {
    final drivePeriod = _getDrivePeriod(trip.startTime);
    final score = (analytics?.overallScore.round() ?? 100);
    final grade = analytics?.grade ?? 'A+';
    final gradeColor = AppTheme.gradeColor(grade);
    final explanation = _getScoreExplanation(score);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF101217),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1F2432)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TRIP COMPLETE',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      drivePeriod,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.4),
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: gradeColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: gradeColor.withValues(alpha: 0.4)),
                ),
                child: Text(
                  'GRADE $grade',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: gradeColor,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Score display
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$score',
                style: const TextStyle(
                  fontSize: 54,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Colors.white,
                  height: 1.0,
                ),
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'DRIVER INDEX',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                    color: Color(0xFFFFB800),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            explanation,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }

  // ── Route Map Overview ────────────────────────────────────────────────────

  Widget _buildRouteMap(Trip trip) {
    if (trip.route.isEmpty && _isRouteLoading) {
      return Container(
        height: 220,
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFF0C0E12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF1E222D)),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                color: Color(0xFFFFB800),
                strokeWidth: 2,
              ),
              SizedBox(height: 12),
              Text(
                'DOWNLOADING ROUTE...',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (trip.route.isEmpty) {
      return Container(
        height: 160,
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFF0C0E12),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF1E222D)),
        ),
        child: const Center(
          child: Text(
            'NO ROUTE COORDINATES RECORDED',
            style: TextStyle(
              color: Colors.white30,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
        ),
      );
    }

    final mapCoords = trip.route
        .map((p) => MapCoordinate(p.latitude, p.longitude))
        .toList();

    return Container(
      height: 220,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0C0E12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E222D)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          TripMapView(
            route: mapCoords,
            cameraMode: MapCameraMode.free,
            theme: TripMapTheme.automotiveDark,
            showStartEndMarkers: true,
            onMapReady: _onMapReady,
          ),
          Positioned(
            bottom: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xCC000000),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF222838)),
              ),
              child: Text(
                '${trip.route.length} GPS POINTS',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: Colors.white70,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Core Stats Grid ───────────────────────────────────────────────────────

  Widget _buildCoreStats(Trip trip, TripAnalytics? analytics, UnitState unit) {
    final distanceKm = trip.distanceKm > 0
        ? trip.distanceKm
        : (analytics?.totalDistanceKm ?? 0.0);
    final duration = trip.duration;
    final avgSpeed = analytics?.avgSpeedKmh ?? 0.0;
    final topSpeed = analytics?.maxSpeedKmh ?? 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101217),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1F2432)),
      ),
      child: Column(
        children: [
          // Primary Stats Row
          Row(
            children: [
              Expanded(
                child: _RecapStatTile(
                  label: 'DISTANCE',
                  value: unit.formatDistanceValue(distanceKm),
                  unit: unit.distanceLabelLower,
                ),
              ),
              Container(width: 1, height: 48, color: const Color(0xFF1F2432)),
              Expanded(
                child: _RecapStatTile(
                  label: 'DURATION',
                  value: _formatDurationValue(duration),
                  unit: _formatDurationUnit(duration),
                ),
              ),
            ],
          ),

          const Divider(color: Color(0xFF1F2432), height: 24),

          // Secondary Stats Row
          Row(
            children: [
              Expanded(
                child: _RecapStatTile(
                  label: 'AVG SPEED',
                  value: unit.formatSpeedValue(avgSpeed),
                  unit: unit.speedLabelLower,
                ),
              ),
              Container(width: 1, height: 48, color: const Color(0xFF1F2432)),
              Expanded(
                child: _RecapStatTile(
                  label: 'TOP SPEED',
                  value: unit.formatSpeedValue(topSpeed),
                  unit: unit.speedLabelLower,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Driving Events Section ────────────────────────────────────────────────

  Widget _buildEventsSection(Trip trip) {
    final harshBrakes = trip.events
        .where((e) => e.type == DrivingEventType.harshBraking)
        .length;
    final harshAccels = trip.events
        .where((e) => e.type == DrivingEventType.harshAcceleration)
        .length;
    final sharpTurns = trip.events
        .where((e) => e.type == DrivingEventType.sharpTurn)
        .length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101217),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1F2432)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DRIVING EVENTS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _EventCountBadge(
                  label: 'HARD BRAKES',
                  count: harshBrakes,
                  icon: Icons.compress_rounded,
                  color: harshBrakes > 0
                      ? const Color(0xFFEF4444)
                      : const Color(0xFF10B981),
                ),
              ),
              Expanded(
                child: _EventCountBadge(
                  label: 'HARSH ACCEL',
                  count: harshAccels,
                  icon: Icons.speed_rounded,
                  color: harshAccels > 0
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF10B981),
                ),
              ),
              Expanded(
                child: _EventCountBadge(
                  label: 'SHARP TURNS',
                  count: sharpTurns,
                  icon: Icons.turn_sharp_right_rounded,
                  color: sharpTurns > 0
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF10B981),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Max G-Force Section ───────────────────────────────────────────────────

  bool _hasGForceData(Trip trip) {
    return _getMaxLongitudinalG(trip) > 0.0 || _getMaxLateralG(trip) > 0.0;
  }

  double _getMaxLongitudinalG(Trip trip) {
    double maxG = 0.0;
    for (final e in trip.events) {
      if (e.type == DrivingEventType.harshBraking ||
          e.type == DrivingEventType.harshAcceleration) {
        final parsed = _extractGFromDescription(e.description);
        if (parsed > maxG) maxG = parsed;
        if (parsed == 0.0 && e.intensity > maxG) maxG = e.intensity;
      }
    }
    return maxG;
  }

  double _getMaxLateralG(Trip trip) {
    double maxG = 0.0;
    for (final e in trip.events) {
      if (e.type == DrivingEventType.sharpTurn) {
        final parsed = _extractGFromDescription(e.description);
        if (parsed > maxG) maxG = parsed;
        if (parsed == 0.0 && e.intensity > maxG) maxG = e.intensity;
      }
    }
    return maxG;
  }

  double _extractGFromDescription(String? desc) {
    if (desc == null) return 0.0;
    final match = RegExp(r'peak=([0-9\.]+)G').firstMatch(desc);
    if (match != null) {
      return double.tryParse(match.group(1) ?? '') ?? 0.0;
    }
    return 0.0;
  }

  Widget _buildGForceSection(Trip trip) {
    final maxLongG = _getMaxLongitudinalG(trip);
    final maxLatG = _getMaxLateralG(trip);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101217),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1F2432)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'MOTION TELEMETRY',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _RecapStatTile(
                  label: 'MAX LONGITUDINAL G',
                  value: maxLongG.toStringAsFixed(2),
                  unit: 'G',
                ),
              ),
              Container(width: 1, height: 48, color: const Color(0xFF1F2432)),
              Expanded(
                child: _RecapStatTile(
                  label: 'MAX LATERAL G',
                  value: maxLatG.toStringAsFixed(2),
                  unit: 'G',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Drive Highlights ──────────────────────────────────────────────────────

  Widget _buildDriveHighlights(Trip trip, TripAnalytics? analytics) {
    final highlights = <String>[];
    final harshBrakes = trip.events
        .where((e) => e.type == DrivingEventType.harshBraking)
        .length;
    final harshAccels = trip.events
        .where((e) => e.type == DrivingEventType.harshAcceleration)
        .length;
    final sharpTurns = trip.events
        .where((e) => e.type == DrivingEventType.sharpTurn)
        .length;

    if (harshBrakes == 0) {
      highlights.add('Zero hard braking events recorded');
    } else {
      highlights.add(
        '$harshBrakes hard braking event${harshBrakes > 1 ? 's' : ''} detected',
      );
    }

    if (harshAccels == 0) {
      highlights.add('Controlled, smooth throttle control throughout');
    } else {
      highlights.add(
        '$harshAccels rapid acceleration launch${harshAccels > 1 ? 'es' : ''}',
      );
    }

    if (sharpTurns == 0) {
      highlights.add('Excellent cornering stability');
    }

    if (analytics != null && analytics.smoothnessScore >= 90) {
      highlights.add(
        'High driving smoothness score (${analytics.smoothnessScore.round()}%)',
      );
    }

    if (trip.route.length >= 10) {
      highlights.add('Strong continuous GPS lock maintained');
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101217),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1F2432)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'DRIVE HIGHLIGHTS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          for (final h in highlights) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '• ',
                    style: TextStyle(color: Color(0xFFFFB800), fontSize: 16),
                  ),
                  Expanded(
                    child: Text(
                      h,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.8),
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Event Timeline ────────────────────────────────────────────────────────

  Widget _buildEventTimeline(Trip trip) {
    final startTime = trip.startTime;
    final timelineItems = <_TimelineItem>[];

    // Start
    timelineItems.add(
      _TimelineItem(
        offsetText: '00:00',
        title: 'Trip Started',
        subtitle: _formatTime(trip.startTime),
        isTerminal: false,
      ),
    );

    // Driving Events
    for (final e in trip.events) {
      final diff = e.timestamp.difference(startTime);
      final offsetStr = _formatDurationValue(diff);
      final title = _getEventTitle(e.type);
      timelineItems.add(
        _TimelineItem(
          offsetText: offsetStr,
          title: title,
          subtitle: e.description ?? _formatTime(e.timestamp),
          isTerminal: false,
          event: e,
        ),
      );
    }

    // End
    final endDiff = trip.duration;
    timelineItems.add(
      _TimelineItem(
        offsetText: _formatDurationValue(endDiff),
        title: 'Trip Completed',
        subtitle: _formatTime(trip.endTime ?? DateTime.now()),
        isTerminal: true,
      ),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101217),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1F2432)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'EVENT TIMELINE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < timelineItems.length; i++) ...[
            GestureDetector(
              onTap: timelineItems[i].event != null
                  ? () => _showEventDetailsSheet(timelineItems[i].event!)
                  : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 48,
                    child: Text(
                      timelineItems[i].offsetText,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFFB800),
                      ),
                    ),
                  ),
                  Column(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: timelineItems[i].isTerminal
                              ? Colors.white
                              : (timelineItems[i].event != null
                                    ? const Color(0xFFEF4444)
                                    : const Color(0xFF10B981)),
                        ),
                      ),
                      if (i < timelineItems.length - 1)
                        Container(
                          width: 2,
                          height: 32,
                          color: const Color(0xFF1F2432),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          timelineItems[i].title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          timelineItems[i].subtitle,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (timelineItems[i].event != null)
                    const Icon(
                      Icons.chevron_right,
                      color: Colors.white30,
                      size: 16,
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showEventDetailsSheet(DrivingEvent event) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF11141C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _getEventTitle(event.type).toUpperCase(),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: Colors.white,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        color: Colors.white60,
                        size: 20,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _EventDetailRow(
                  label: 'TIME',
                  value: _formatTime(event.timestamp),
                ),
                _EventDetailRow(
                  label: 'INTENSITY',
                  value: '${(event.intensity * 100).toStringAsFixed(0)}%',
                ),
                if (event.description != null)
                  _EventDetailRow(label: 'EVIDENCE', value: event.description!),
                if (event.latitude != 0.0)
                  _EventDetailRow(
                    label: 'COORDINATES',
                    value:
                        '${event.latitude.toStringAsFixed(4)}, ${event.longitude.toStringAsFixed(4)}',
                  ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Action Buttons ────────────────────────────────────────────────────────

  Widget _buildActionButtons(Trip trip) {
    return Column(
      children: [
        // Primary: SHARE DRIVE
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: () => _openShareSheet(trip),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFB800),
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              elevation: 0,
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.share_outlined, size: 18),
                SizedBox(width: 8),
                Text(
                  'SHARE DRIVE',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Secondary: WATCH REPLAY
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton(
            onPressed: () {
              context.push('/trip-replay/${trip.id}');
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: const Color(0xFF13161F),
              side: const BorderSide(color: Color(0xFF22283A)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.play_arrow_rounded, size: 20),
                SizedBox(width: 8),
                Text(
                  'WATCH REPLAY',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Tertiary: DONE
        TextButton(
          onPressed: () => _handleBack(context),
          child: Text(
            'DONE',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ),
        ),
      ],
    );
  }

  void _handleBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (GoRouter.maybeOf(context) != null) {
      context.go(AppRoutes.dashboard);
    }
  }

  void _openShareSheet(Trip trip) {
    TripShareSheet.show(context, trip: trip);
  }

  // ── Helper formatters ─────────────────────────────────────────────────────

  String _getDrivePeriod(DateTime dt) {
    final hour = dt.hour;
    if (hour >= 5 && hour < 12) return 'Morning Drive';
    if (hour >= 12 && hour < 17) return 'Afternoon Drive';
    if (hour >= 17 && hour < 21) return 'Evening Drive';
    return 'Night Drive';
  }

  String _getScoreExplanation(int score) {
    if (score >= 95) return 'Flawless control and smoothness';
    if (score >= 88) return 'Smooth and steady drive';
    if (score >= 80) return 'Solid driving with good consistency';
    if (score >= 70) return 'Moderate driving telemetry observed';
    return 'Elevated dynamic forces detected';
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

  String _formatTime(DateTime dt) {
    return DateFormat('h:mm a').format(dt);
  }

  String _getEventTitle(DrivingEventType type) {
    switch (type) {
      case DrivingEventType.harshBraking:
        return 'Hard Braking';
      case DrivingEventType.harshAcceleration:
        return 'Harsh Acceleration';
      case DrivingEventType.sharpTurn:
        return 'Sharp Turn';
      case DrivingEventType.suddenStop:
        return 'Sudden Stop';
      case DrivingEventType.highGForce:
        return 'High G-Force';
      case DrivingEventType.speeding:
        return 'Speed Alert';
      case DrivingEventType.phoneUsage:
        return 'Phone Distraction';
      default:
        return 'Driving Event';
    }
  }
}

class _RecapStatTile extends StatelessWidget {
  final String label;
  final String value;
  final String unit;

  const _RecapStatTile({
    required this.label,
    required this.value,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Colors.white,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.4),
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

class _EventCountBadge extends StatelessWidget {
  final String label;
  final int count;
  final IconData icon;
  final Color color;

  const _EventCountBadge({
    required this.label,
    required this.count,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: 8),
        Text(
          '$count',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.8,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
      ],
    );
  }
}

class _EventDetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _EventDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimelineItem {
  final String offsetText;
  final String title;
  final String subtitle;
  final bool isTerminal;
  final DrivingEvent? event;

  const _TimelineItem({
    required this.offsetText,
    required this.title,
    required this.subtitle,
    required this.isTerminal,
    this.event,
  });
}

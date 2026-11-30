import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/constants/app_constants.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/review/app_review_service.dart';
import 'package:trip_pulse_ai/services/automatic_trips/automatic_trips_prompt.dart';

import 'widgets/trip_share_sheet.dart';
import 'package:trip_pulse_ai/core/scoring/driver_scoring_engine.dart';
import 'package:trip_pulse_ai/features/trips/domain/route_visualization.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_preview_map_style.dart';
import 'package:trip_pulse_ai/features/maps/data/route_map_matching_service.dart';

/// A factual, share-first summary of a completed drive.
class TripRecapScreen extends ConsumerStatefulWidget {
  final String tripId;
  final Trip? initialTrip;

  const TripRecapScreen({super.key, required this.tripId, this.initialTrip});

  @override
  ConsumerState<TripRecapScreen> createState() => _TripRecapScreenState();
}

class _TripRecapScreenState extends ConsumerState<TripRecapScreen> {
  Trip? _trip;
  List<MapCoordinate>? _snappedRoute;
  bool _isLoading = true;
  bool _isRouteLoading = false;
  String? _errorMessage;
  ITripMapController? _mapController;
  bool _reviewPrompted = false;

  @override
  void initState() {
    super.initState();
    _loadTripData();
  }

  Future<void> _loadTripData() async {
    if (widget.initialTrip != null && widget.initialTrip!.id == widget.tripId) {
      _trip = widget.initialTrip;
      _isLoading = false;
      if (mounted) setState(() {});
      if (_trip!.route.isEmpty) {
        _fetchRouteLazily();
      } else {
        _snapRouteToRoads(_trip!);
      }
      _maybePromptReview();
      return;
    }
    try {
      final fetched = await ref
          .read(tripRepositoryProvider)
          .getTripById(widget.tripId);
      if (!mounted) return;
      setState(() {
        _trip = fetched;
        _isLoading = false;
        if (fetched == null) _errorMessage = 'Trip not found';
      });
      if (fetched != null) {
        if (fetched.route.isEmpty) {
          _fetchRouteLazily();
        } else {
          _snapRouteToRoads(fetched);
        }
      }
      _maybePromptReview();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Could not load this trip.';
      });
    }
  }

  Future<void> _fetchRouteLazily() async {
    if (_trip == null || _isRouteLoading) return;
    setState(() => _isRouteLoading = true);
    try {
      final refreshed = await ref
          .read(tripRepositoryProvider)
          .getTripById(widget.tripId);
      if (!mounted) return;
      setState(() {
        if (refreshed != null && refreshed.route.isNotEmpty) _trip = refreshed;
        _isRouteLoading = false;
      });
      if (refreshed != null && refreshed.route.isNotEmpty) {
        _snapRouteToRoads(refreshed);
      }
      _fitMapRoute();
    } catch (_) {
      if (mounted) setState(() => _isRouteLoading = false);
    }
  }

  Future<void> _snapRouteToRoads(Trip trip) async {
    if (trip.route.length < 2) return;
    final rawCoords = trip.route
        .map((p) => MapCoordinate(p.latitude, p.longitude))
        .toList();
    final snapped = await RouteMapMatchingService.instance.snapToRoad(
      tripId: trip.id,
      rawRoute: rawCoords,
    );
    if (!mounted || identical(snapped, rawCoords)) return;
    // Guard against an empty result from a failed map-matching call — using
    // an empty route would render a blank map tile.
    if (snapped.isEmpty) return;
    setState(() => _snappedRoute = snapped);
  }

  void _maybePromptReview() {
    if (_reviewPrompted || _trip == null) return;
    _reviewPrompted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Automatic trip detection is offered once, right after the user's
      // first trip — the moment they've just felt the friction of starting
      // it by hand. Skip the review ask this visit if that sheet showed,
      // so the two never stack on top of each other.
      final showedAutoTripsPrompt = await AutomaticTripsPrompt.maybeShow(
        context,
        ref,
      );
      if (showedAutoTripsPrompt || !mounted) return;
      AppReviewService.promptReviewIfEligible(
        context,
        tripScore: _trip?.analytics?.overallScore,
      );
    });
  }

  void _onMapReady(ITripMapController controller) {
    _mapController = controller;
    _fitMapRoute();
  }

  void _fitMapRoute() {
    final trip = _trip;
    if (trip == null || trip.route.isEmpty || _mapController == null) return;
    _mapController!.fitRoute(
      trip.route
          .map((point) => MapCoordinate(point.latitude, point.longitude))
          .toList(),
      padding: 44,
    );
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(unitProvider);
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
        ),
      );
    }

    final trip = _trip;
    if (trip == null) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black),
        body: Center(
          child: Text(
            _errorMessage ?? 'Trip not found',
            style: const TextStyle(color: Colors.white54, fontSize: 15),
          ),
        ),
      );
    }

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
              _Header(
                onBack: () => _handleBack(context),
                onShare: () => TripShareSheet.show(context, trip: trip),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip.name?.trim().isNotEmpty == true
                            ? trip.name!.trim()
                            : 'Drive complete',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.7,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        DateFormat(
                          'EEEE, MMMM d • h:mm a',
                        ).format(trip.startTime),
                        style: const TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 24),
                      _buildStatsCard(trip, unit),
                      const SizedBox(height: 16),
                      _buildRouteMap(trip),
                      if (_hasLocations(trip)) ...[
                        const SizedBox(height: 16),
                        _RouteLocations(trip: trip),
                      ],
                      if (AppConstants.driveTogetherEnabled &&
                          trip.driveTogetherSessionId != null &&
                          trip.driveTogetherSessionId!.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _DriveTogetherRecapBanner(
                          sessionId: trip.driveTogetherSessionId!,
                        ),
                      ],
                      const SizedBox(height: 24),
                      _buildActions(trip),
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

  Widget _buildStatsCard(Trip trip, UnitState unit) {
    final analytics = trip.analytics;
    final distance = trip.distanceKm > 0
        ? trip.distanceKm
        : analytics?.totalDistanceKm ?? 0;
    final maxSpeed = analytics?.maxSpeedKmh ?? _maxRouteSpeed(trip);
    final minSpeed = _minMovingRouteSpeed(trip);
    final score = analytics?.overallScore;
    final grade = score != null ? DriverScoringEngine.gradeForScore(score) : null;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF27272A)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _Stat(
                label: 'DISTANCE',
                value: unit.formatDistanceValue(distance),
                unit: unit.distanceLabelLower,
              ),
              const _Divider(),
              _Stat(
                label: 'DURATION',
                value: _durationValue(trip.duration),
                unit: _durationUnit(trip.duration),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Divider(height: 1, color: Color(0xFF27272A)),
          ),
          Row(
            children: [
              _Stat(
                label: 'MIN SPEED',
                value: unit.formatSpeedValue(minSpeed),
                unit: unit.speedLabelLower,
              ),
              const _Divider(),
              _Stat(
                label: 'MAX SPEED',
                value: unit.formatSpeedValue(maxSpeed),
                unit: unit.speedLabelLower,
              ),
            ],
          ),
          if (score != null) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Divider(height: 1, color: Color(0xFF27272A)),
            ),
            Row(
              children: [
                _Stat(
                  label: 'DRIVER SCORE',
                  value: score.round().toString(),
                  unit: 'pts',
                ),
                const _Divider(),
                _Stat(
                  label: 'GRADE',
                  value: grade ?? '—',
                  unit: '',
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRouteMap(Trip trip) {
    if (trip.route.isEmpty) {
      return Container(
        height: 300,
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFF121212),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF27272A)),
        ),
        child: Center(
          child: _isRouteLoading
              ? const CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                )
              : const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.route_outlined, color: Colors.white38, size: 30),
                    SizedBox(height: 10),
                    Text(
                      'Route was not recorded',
                      style: TextStyle(color: Colors.white54, fontSize: 14),
                    ),
                  ],
                ),
        ),
      );
    }
    return Container(
      height: 220,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF27272A)),
      ),
      child: Stack(
        children: [
          Builder(
            builder: (context) {
              final rawCoords = trip.route
                  .map((point) => MapCoordinate(point.latitude, point.longitude))
                  .toList();
              final displayRoute = _snappedRoute ?? rawCoords;
              final rawColors = RouteVisualization.pointColors(trip);
              final displayColors =
                  RouteMapMatchingService.mapColorsToSnappedRoute(
                    rawColors: rawColors,
                    snappedLength: displayRoute.length,
                  );
              return TripMapView(
                route: displayRoute,
                // Green / amber / red by speed (slow / medium / fast).
                routePointColors: displayColors,
                cameraMode: MapCameraMode.free,
                theme: const TripMapTheme(
                  routeColor: Color(0xFFE8E8E8),
                  routeWidth: 4,
                  routeGlowWidth: 0,
                  outerRouteColor: Color(0xB3000000),
                  outerRouteWidth: 7,
                  startMarkerColor: Color(0xFFE8E8E8),
                  endMarkerColor: TripPreviewMapStyle.amberAccent,
                  vehicleColor: Color(0xFF1687FF),
                  showLocationPuck: false,
                ),
                showStartEndMarkers: true,
                onMapReady: _onMapReady,
              );
            },
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: _ReplayFab(
              onPressed: () => context.push('/trip-replay/${trip.id}'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions(Trip trip) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton.icon(
        onPressed: () => TripShareSheet.show(context, trip: trip),
        icon: const Icon(Icons.ios_share_rounded, size: 19),
        label: const Text('Share trip'),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  double _maxRouteSpeed(Trip trip) {
    var result = 0.0;
    for (final point in trip.route) {
      if (point.speedKmh > result) result = point.speedKmh;
    }
    // Cap at 280 km/h to filter GPS glitches from pre-V2-pipeline trips.
    return result.clamp(0.0, 280.0);
  }

  double _minMovingRouteSpeed(Trip trip) {
    final moving = trip.route
        .map((point) => point.speedKmh)
        .where((speed) => speed >= 1)
        .toList();
    if (moving.isEmpty) return 0;
    return moving.reduce((a, b) => a < b ? a : b);
  }

  bool _hasLocations(Trip trip) =>
      (trip.startAddress?.trim().isNotEmpty ?? false) ||
      (trip.endAddress?.trim().isNotEmpty ?? false);

  String _durationValue(Duration duration) {
    if (duration.inHours > 0) {
      return '${duration.inHours}:${(duration.inMinutes % 60).toString().padLeft(2, '0')}';
    }
    if (duration.inMinutes > 0) return '${duration.inMinutes}';
    return '${duration.inSeconds}';
  }

  String _durationUnit(Duration duration) {
    if (duration.inHours > 0) return 'hrs';
    if (duration.inMinutes > 0) return 'min';
    return 'sec';
  }

  void _handleBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (GoRouter.maybeOf(context) != null) {
      context.go(AppRoutes.dashboard);
    }
  }
}

/// Overlaid on the route map card so the 3D replay entry point is visible
/// alongside the map itself, with no scrolling required.
class _ReplayFab extends StatelessWidget {
  final VoidCallback onPressed;

  const _ReplayFab({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const StadiumBorder(),
      elevation: 4,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onPressed,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.play_arrow_rounded, color: Colors.black, size: 18),
              SizedBox(width: 6),
              Text(
                'Replay',
                style: TextStyle(
                  color: Colors.black,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback onShare;

  const _Header({required this.onBack, required this.onShare});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            color: Colors.white,
          ),
          const Expanded(
            child: Text(
              'Trip summary',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Share trip',
            onPressed: onShare,
            icon: const Icon(Icons.ios_share_rounded, size: 21),
            color: Colors.white,
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String unit;

  const _Stat({required this.label, required this.value, required this.unit});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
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
                      fontSize: 29,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    unit,
                    style: const TextStyle(
                      color: Color(0xFF8E8E93),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 50,
      child: VerticalDivider(width: 1, color: Color(0xFF2C2C2E)),
    );
  }
}

class _RouteLocations extends StatelessWidget {
  final Trip trip;

  const _RouteLocations({required this.trip});

  @override
  Widget build(BuildContext context) {
    final hasStart = trip.startAddress?.trim().isNotEmpty ?? false;
    final hasEnd = trip.endAddress?.trim().isNotEmpty ?? false;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF27272A)),
      ),
      child: Column(
        children: [
          if (hasStart)
            _LocationRow(
              icon: Icons.radio_button_checked_rounded,
              label: 'Start',
              value: trip.startAddress!.trim(),
            ),
          if (hasStart && hasEnd)
            const Padding(
              padding: EdgeInsets.only(left: 14),
              child: Divider(color: Color(0xFF27272A), height: 24),
            ),
          if (hasEnd)
            _LocationRow(
              icon: Icons.location_on_rounded,
              label: 'Finish',
              value: trip.endAddress!.trim(),
            ),
        ],
      ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _LocationRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, color: Colors.white70, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DriveTogetherRecapBanner extends StatelessWidget {
  final String sessionId;

  const _DriveTogetherRecapBanner({required this.sessionId});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF14171F),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF282D3D)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            context.push('${AppRoutes.driveTogetherRecap}/$sessionId');
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF272115),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.groups_rounded,
                    color: Color(0xFFE5A93C),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Drive Together Recap',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'View convoy results & group highlights',
                        style: TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.white38,
                  size: 15,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

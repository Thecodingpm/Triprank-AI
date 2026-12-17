import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/constants/app_constants.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/maps/data/route_map_matching_service.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/features/trips/domain/trip_speed_distribution.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/trip_share_sheet.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/wheelz_drive_summary_card.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/automatic_trips/automatic_trips_prompt.dart';
import 'package:trip_pulse_ai/services/review/app_review_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

/// Clean, Wheelz-style summary of a completed drive with hero dark map,
/// floating telemetry glass card, speed distribution, and Story share action.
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

  Vehicle _vehicle = Vehicle.empty;
  String _displayName = 'Driver';
  String? _avatarId;
  CarMarkerOption _carMarker = CarMarkerOption.defaultOption;

  @override
  void initState() {
    super.initState();
    _loadTripData();
    _loadProfileMetadata();
  }

  Future<void> _loadProfileMetadata() async {
    try {
      final profileService = ref.read(userProfileServiceProvider);
      final results = await Future.wait<Object?>([
        profileService.getVehicle(),
        profileService.getDisplayName(),
        profileService.getAvatarId(),
        CarMarkerCatalog.getSelected(),
      ]);
      if (!mounted) return;
      setState(() {
        _vehicle = results[0] as Vehicle;
        _displayName = (results[1] as String?) ?? 'Driver';
        _avatarId = results[2] as String?;
        _carMarker = results[3] as CarMarkerOption;
      });
    } catch (_) {}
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
    if (!mounted || identical(snapped, rawCoords) || snapped.isEmpty) return;
    setState(() => _snappedRoute = snapped);
    _fitMapRoute();
  }

  void _maybePromptReview() {
    if (_reviewPrompted || _trip == null) return;
    _reviewPrompted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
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
    if (trip == null || _mapController == null) return;
    final route =
        _snappedRoute ??
        trip.route
            .map((point) => MapCoordinate(point.latitude, point.longitude))
            .toList();
    if (route.length < 2) return;
    _mapController!.fitRoute(route, padding: 52);
  }

  void _openShare(Trip trip) => TripShareSheet.show(context, trip: trip);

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

    final screenSize = MediaQuery.of(context).size;
    final mapHeight = math.min(
      450.0,
      math.max(235.0, screenSize.height * 0.47),
    );
    final isCompactWidth = screenSize.width < 360;
    final horizontalInset = isCompactWidth ? 12.0 : 16.0;
    final topInset = isCompactWidth ? 10.0 : 14.0;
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
        body: LayoutBuilder(
          builder: (context, viewport) {
            return SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: viewport.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Hero Dark Map + Overlapping Wheelz Summary Card ──
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          SizedBox(
                            height: mapHeight,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _HeroRouteMap(
                                  trip: trip,
                                  snappedRoute: _snappedRoute,
                                  isRouteLoading: _isRouteLoading,
                                  unitSystem: unit.system,
                                  onMapReady: _onMapReady,
                                ),

                                // Subtle bottom fade into the dark canvas & floating glass card
                                const IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0x66000000),
                                          Colors.transparent,
                                          Color(0xE6000000),
                                        ],
                                        stops: [0.0, 0.44, 1.0],
                                      ),
                                    ),
                                  ),
                                ),

                                // Safe top bar: Back + Driver Identity pill
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  child: SafeArea(
                                    bottom: false,
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        topInset,
                                        8,
                                        topInset,
                                        0,
                                      ),
                                      child: Row(
                                        children: [
                                          _GlassIconButton(
                                            tooltip: 'Back',
                                            icon: Icons
                                                .arrow_back_ios_new_rounded,
                                            onPressed: () =>
                                                _handleBack(context),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: WheelzIdentityPill(
                                                displayName: _displayName,
                                                avatarId: _avatarId,
                                                carMarker: _carMarker,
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
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              horizontalInset,
                              mapHeight - 34,
                              horizontalInset,
                              0,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                WheelzDriveSummaryCard(
                                  trip: trip,
                                  vehicle: _vehicle,
                                  carMarker: _carMarker,
                                  unit: unit,
                                  avatarId: _avatarId,
                                ),
                                if (_hasLocations(trip)) ...[
                                  const SizedBox(height: 12),
                                  _RouteLocations(trip: trip),
                                ],
                                if (AppConstants.driveTogetherEnabled &&
                                    trip.driveTogetherSessionId != null &&
                                    trip
                                        .driveTogetherSessionId!
                                        .isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  _DriveTogetherRecapBanner(
                                    sessionId: trip.driveTogetherSessionId!,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),
                      const Spacer(),

                      // ── Bottom Actions (pinned near bottom safe area) ──
                      SafeArea(
                        top: false,
                        minimum: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            horizontalInset,
                            0,
                            horizontalInset,
                            8,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _PrimaryActionsRow(
                                canReplay: trip.route.length >= 2,
                                onShare: () => _openShare(trip),
                                onReplay: () =>
                                    context.push('/trip-replay/${trip.id}'),
                              ),
                              const SizedBox(height: 12),
                              const Center(
                                child: Text(
                                  'Trip summary',
                                  style: TextStyle(
                                    color: Color(0xFF52525B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.4,
                                  ),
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
          },
        ),
      ),
    );
  }

  bool _hasLocations(Trip trip) =>
      (trip.startAddress?.trim().isNotEmpty ?? false) ||
      (trip.endAddress?.trim().isNotEmpty ?? false);

  void _handleBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else if (GoRouter.maybeOf(context) != null) {
      context.go(AppRoutes.dashboard);
    }
  }
}

class _HeroRouteMap extends StatelessWidget {
  final Trip trip;
  final List<MapCoordinate>? snappedRoute;
  final bool isRouteLoading;
  final UnitSystem unitSystem;
  final void Function(ITripMapController) onMapReady;

  const _HeroRouteMap({
    required this.trip,
    required this.snappedRoute,
    required this.isRouteLoading,
    required this.unitSystem,
    required this.onMapReady,
  });

  @override
  Widget build(BuildContext context) {
    if (trip.route.isEmpty) {
      return Container(
        color: const Color(0xFF0B0E14),
        child: Center(
          child: isRouteLoading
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

    final rawCoords = trip.route
        .map((point) => MapCoordinate(point.latitude, point.longitude))
        .toList();
    final displayRoute = snappedRoute ?? rawCoords;
    final rawColors = TripSpeedDistribution.routeColorsForSpeed(
      trip.route,
      unitSystem: unitSystem,
    );
    final displayColors = RouteMapMatchingService.mapColorsToSnappedRoute(
      rawColors: rawColors,
      snappedLength: displayRoute.length,
    );

    return TripMapView(
      route: displayRoute,
      routePointColors: displayColors,
      cameraMode: MapCameraMode.free,
      theme: const TripMapTheme(
        routeColor: Color(0xFFF5B935),
        routeWidth: 4.5,
        routeGlowWidth: 0,
        outerRouteColor: Color(0xCC000000),
        outerRouteWidth: 7.5,
        startMarkerColor: Color(0xFF22C55E),
        endMarkerColor: Color(0xFFEF4444),
        vehicleColor: Color(0xFF1687FF),
        showLocationPuck: false,
      ),
      showStartEndMarkers: true,
      onMapReady: onMapReady,
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  const _GlassIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: const Color(0xCC0D1016),
        shape: CircleBorder(
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, color: Colors.white, size: 19),
          ),
        ),
      ),
    );
  }
}

class _PrimaryActionsRow extends StatelessWidget {
  final bool canReplay;
  final VoidCallback onShare;
  final VoidCallback onReplay;

  const _PrimaryActionsRow({
    required this.canReplay,
    required this.onShare,
    required this.onReplay,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: onShare,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.ios_share_rounded, size: 19),
                    SizedBox(width: 8),
                    Text('Share story card'),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (canReplay) ...[
          const SizedBox(width: 10),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: onReplay,
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              label: const Text('Replay'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: const Color(0xFF12141A),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ],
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101216),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        children: [
          if (hasStart)
            _LocationRow(
              dotColor: const Color(0xFF22C55E),
              label: 'Start',
              value: trip.startAddress!.trim(),
            ),
          if (hasStart && hasEnd)
            Padding(
              padding: const EdgeInsets.only(left: 20),
              child: Divider(
                color: Colors.white.withValues(alpha: 0.08),
                height: 22,
              ),
            ),
          if (hasEnd)
            _LocationRow(
              dotColor: const Color(0xFFEF4444),
              label: 'Finish',
              value: trip.endAddress!.trim(),
            ),
        ],
      ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  final Color dotColor;
  final String label;
  final String value;

  const _LocationRow({
    required this.dotColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Color(0xFF9CA3AF),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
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

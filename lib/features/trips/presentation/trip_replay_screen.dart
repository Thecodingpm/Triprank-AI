import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/replay/trip_replay_engine.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_preview_map_style.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/maps/presentation/car_marker_vehicle_widget.dart';
import 'package:trip_pulse_ai/features/trip_replay/viewmodel/trip_replay_viewmodel.dart';
import 'package:trip_pulse_ai/features/trips/domain/route_visualization.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';

// TEMPORARY — testing only. Not publishing yet, so this stays disabled
// while there's still time to fix things. Set back to false ahead of the
// real release.
const _kDevDisableTripReplayPaywall = true;

@visibleForTesting
List<MapCoordinate> replayRouteAtFrame(
  List<GpsPoint> route,
  ReplayFrame? frame,
) {
  if (route.isEmpty || frame == null || frame.progress <= 0) return const [];
  if (frame.progress >= 1) {
    return route
        .map((point) => MapCoordinate(point.latitude, point.longitude))
        .toList(growable: false);
  }

  final segment = frame.segmentIndex.clamp(0, route.length - 2);
  final visible = route
      .take(segment + 1)
      .map((point) => MapCoordinate(point.latitude, point.longitude))
      .toList();
  final current = MapCoordinate(frame.latitude, frame.longitude);
  if (visible.isEmpty || visible.last != current) visible.add(current);
  return visible;
}

/// Slices [RouteVisualization.pointColors] to match the length of whatever
/// [replayRouteAtFrame] returned for the same frame, so the replay line is
/// colored by speed exactly like the Dashboard's Latest Drive card and the
/// trip summary map — instead of the flat color it used to fall back to.
@visibleForTesting
List<Color>? replayRouteColorsAtFrame(
  List<Color>? fullRouteColors,
  int visibleLength,
) {
  if (fullRouteColors == null || fullRouteColors.isEmpty) return null;
  if (visibleLength <= fullRouteColors.length) {
    return fullRouteColors.take(visibleLength).toList(growable: false);
  }
  // replayRouteAtFrame appends one interpolated "current position" point
  // beyond the real route — give it the last known color.
  return [
    ...fullRouteColors,
    ...List.filled(visibleLength - fullRouteColors.length, fullRouteColors.last),
  ];
}

/// Fullscreen animated route replay using Chunk 8 map architecture.
///
/// Features smooth 2D vehicle marker animation, follow/free camera control,
/// scrubbing, 0.5x-4x playback speeds, and event annotations.
class TripReplayScreen extends ConsumerStatefulWidget {
  final String tripId;

  const TripReplayScreen({super.key, required this.tripId});

  @override
  ConsumerState<TripReplayScreen> createState() => _TripReplayScreenState();
}

class _TripReplayScreenState extends ConsumerState<TripReplayScreen>
    with SingleTickerProviderStateMixin {
  ITripMapController? _mapController;
  bool _isFollowing = true;
  DrivingEvent? _toastEvent;
  late final AnimationController _toastAnimController;

  @override
  void initState() {
    super.initState();
    _toastAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(tripReplayProvider.notifier).loadTrip(widget.tripId);
    });
  }

  @override
  void dispose() {
    _toastAnimController.dispose();
    super.dispose();
  }

  void _onMapReady(ITripMapController controller) {
    _mapController = controller;
    if (_isFollowing) {
      _mapController?.followVehicle(followHeading: true);
    }
  }

  void _showEventToast(DrivingEvent event) {
    setState(() => _toastEvent = event);
    _toastAnimController.forward(from: 0.0);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        _toastAnimController.reverse().then((_) {
          if (mounted) setState(() => _toastEvent = null);
        });
      }
    });
  }

  void _recenter() {
    setState(() => _isFollowing = true);
    _mapController?.recenter();
    _mapController?.followVehicle(followHeading: true);
  }

  @override
  Widget build(BuildContext context) {
    final premium = ref.watch(premiumServiceProvider);
    if (!_kDevDisableTripReplayPaywall &&
        !premium.isLoading &&
        !premium.hasFeature(PremiumFeature.tripReplay)) {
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
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF14171E),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.replay_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: TripPreviewMapStyle.amberAccent.withValues(
                      alpha: 0.12,
                    ),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: TripPreviewMapStyle.amberAccent.withValues(
                        alpha: 0.3,
                      ),
                    ),
                  ),
                  child: Text(
                    'PRO EXCLUSIVE',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: TripPreviewMapStyle.amberAccent,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '3D ROUTE REPLAY',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Relive every moment of your trip on a live map with speed telemetry and turn-by-turn playback.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: Colors.white.withValues(alpha: 0.5),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () => context.push(AppRoutes.premium),
                  child: const Text(
                    'UPGRADE TO PRO',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final state = ref.watch(tripReplayProvider);
    final unit = ref.watch(unitProvider);

    // Listen for event triggers
    ref.listen<TripReplayState>(tripReplayProvider, (prev, next) {
      if (next.latestEvent != null && next.latestEvent != prev?.latestEvent) {
        _showEventToast(next.latestEvent!);
      }
    });

    if (state.isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(
                color: Colors.white54,
                strokeWidth: 2.5,
              ),
              SizedBox(height: 16),
              Text(
                'PREPARING REPLAY...',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (state.errorMessage != null || state.trip == null) {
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
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              state.errorMessage ?? 'Route data unavailable for replay',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ),
      );
    }

    final trip = state.trip!;
    final frame = state.currentFrame;

    final mapCoords = replayRouteAtFrame(trip.route, frame);
    final mapColors = replayRouteColorsAtFrame(
      RouteVisualization.pointColors(trip),
      mapCoords.length,
    );

    final vehicleState = frame != null
        ? MapVehicleState(
            position: MapCoordinate(frame.latitude, frame.longitude),
            bearing: frame.heading,
            speedKmh: frame.speedKmh,
          )
        : null;

    final selectedCar = ref.watch(selectedCarMarkerProvider).asData?.value;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── 1. Map Layer (Chunk 8 TripMapView) ──
          Positioned.fill(
            child: TripMapView(
              route: mapCoords,
              routePointColors: mapColors,
              vehicleModelAssetPath: selectedCar?.modelAssetPath,
              vehicleState: vehicleState,
              cameraMode: _isFollowing
                  ? MapCameraMode.followHeading
                  : MapCameraMode.free,
              showStartEndMarkers: false,
              theme: const TripMapTheme(
                // Flat fallback for trips without enough points for
                // per-point speed coloring (see routePointColors above).
                routeColor: Color(0xFFE8E8E8),
                routeWidth: 4,
                routeGlowWidth: 0,
                outerRouteColor: Color(0xB3000000),
                outerRouteWidth: 7,
                showStartEndMarkers: false,
                showLocationPuck: false,
                useNavigationPointer: true,
              ),
              vehicleBuilder: (context, vehicle) =>
                  CarMarkerVehicleWidget(bearing: vehicle.bearing, size: 76),
              onMapReady: _onMapReady,
              onGesture: () {
                if (_isFollowing) {
                  setState(() => _isFollowing = false);
                }
              },
            ),
          ),

          // ── 2. Top Header Bar ──
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Back button
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => context.pop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xCC000000),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),

                    // Title — wrapped in an opaque absorber: a plain
                    // Container's padding doesn't register as a hit on its
                    // own, so without this a tap that lands just off the
                    // text (easy to do with a real finger) falls straight
                    // through to the map below and silently drops out of
                    // follow mode.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC000000),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              DateFormat(
                                'MMM d • h:mm a',
                              ).format(trip.startTime),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Speed indicator
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xCC000000),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.12),
                          ),
                        ),
                        child: Text(
                          unit.formatSpeed(frame?.speedKmh ?? 0.0),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── 3. Subtle Event Toast Notification ──
          if (_toastEvent != null)
            Positioned(
              top: MediaQuery.of(context).padding.top + 60,
              left: 24,
              right: 24,
              child: FadeTransition(
                opacity: _toastAnimController,
                child: SlideTransition(
                  position:
                      Tween<Offset>(
                        begin: const Offset(0, -0.4),
                        end: Offset.zero,
                      ).animate(
                        CurvedAnimation(
                          parent: _toastAnimController,
                          curve: Curves.easeOutCubic,
                        ),
                      ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xEE111318),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _getEventLabel(_toastEvent!),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ── 4. Recenter Button (when camera is free) ──
          if (!_isFollowing)
            Positioned(
              right: 20,
              bottom: 128,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _recenter,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xCC000000),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12),
                    ),
                  ),
                  child: const Icon(
                    Icons.my_location_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ),

          // ── 5. Bottom Playback Controls — iOS Control Center-style capsule ──
          Positioned(
            left: 0,
            right: 0,
            bottom: 28,
            child: Center(
              // An opaque absorber around the whole capsule: without it, a
              // tap that lands on the capsule's own background — just off
              // the play icon or the slim track, easy to do with a real
              // finger — isn't claimed by anything here and falls straight
              // through to the map behind it, silently dropping out of
              // follow mode. That's what made this feel "glitchy": the
              // controls worked, but touching near them did something
              // unrelated and invisible.
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GestureDetector(
                            onTap: () {
                              ref
                                  .read(tripReplayProvider.notifier)
                                  .togglePlayPause();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                state.isPlaying
                                    ? Icons.pause_rounded
                                    : Icons.play_arrow_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 90,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 2,
                                activeTrackColor: Colors.white,
                                inactiveTrackColor: Colors.white.withValues(
                                  alpha: 0.25,
                                ),
                                thumbColor: Colors.white,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 4,
                                ),
                                overlayColor: Colors.white.withValues(
                                  alpha: 0.15,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 10,
                                ),
                              ),
                              child: Slider(
                                value: frame?.progress ?? 0.0,
                                // Pausing on grab and resuming on release
                                // (via the view model's startScrubbing/
                                // endScrubbing, previously unused) stops the
                                // drag and the playback ticker from fighting
                                // over the position at the same time, which
                                // is what made scrubbing while playing feel
                                // like it froze.
                                onChangeStart: (_) {
                                  ref
                                      .read(tripReplayProvider.notifier)
                                      .startScrubbing();
                                },
                                onChanged: (val) {
                                  ref
                                      .read(tripReplayProvider.notifier)
                                      .seekTo(val);
                                },
                                onChangeEnd: (_) {
                                  ref
                                      .read(tripReplayProvider.notifier)
                                      .endScrubbing();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () {
                              ref
                                  .read(tripReplayProvider.notifier)
                                  .cycleSpeed();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                state.speed.label,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getEventLabel(DrivingEvent e) {
    if (e.description != null && e.description!.isNotEmpty) {
      return e.description!;
    }
    switch (e.type) {
      case DrivingEventType.harshBraking:
        return 'Hard Braking Detected';
      case DrivingEventType.harshAcceleration:
        return 'Harsh Acceleration';
      case DrivingEventType.sharpTurn:
        return 'Sharp Turn';
      default:
        return 'Driving Event';
    }
  }
}

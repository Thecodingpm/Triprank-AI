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
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/maps/presentation/automotive_location_puck.dart';
import 'package:trip_pulse_ai/features/trip_replay/viewmodel/trip_replay_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';

// TEMPORARY — testing only. Lets 3D Route Replay be opened without a Pro
// subscription while the app is still in production testing. Set back to
// false before the paywall-removal decision is made / before any real
// release build.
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
                      color: const Color(0xFF1687FF).withValues(alpha: 0.4),
                      width: 1.5,
                    ),
                  ),
                  child: const Icon(
                    Icons.replay_rounded,
                    color: Color(0xFF1687FF),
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
                    color: const Color(0xFF1687FF).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: const Color(0xFF1687FF).withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Text(
                    'PRO EXCLUSIVE',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: Color(0xFF1687FF),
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
                    backgroundColor: const Color(0xFF1687FF),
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
                color: Color(0xFF1687FF),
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

    final vehicleState = frame != null
        ? MapVehicleState(
            position: MapCoordinate(frame.latitude, frame.longitude),
            bearing: frame.heading,
            speedKmh: frame.speedKmh,
          )
        : null;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── 1. Map Layer (Chunk 8 TripMapView) ──
          Positioned.fill(
            child: TripMapView(
              route: mapCoords,
              vehicleState: vehicleState,
              cameraMode: _isFollowing
                  ? MapCameraMode.followHeading
                  : MapCameraMode.free,
              showStartEndMarkers: false,
              theme: const TripMapTheme(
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
                  const AutomotiveLocationPuck(size: 76),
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
                      onTap: () => context.pop(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xCC000000),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFF222838)),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),

                    // Title
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF222838)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.play_circle_fill_rounded,
                            size: 14,
                            color: Color(0xFF1687FF),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            DateFormat('MMM d • h:mm a').format(trip.startTime),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Speed indicator badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xCC000000),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF222838)),
                      ),
                      child: Text(
                        unit.formatSpeed(frame?.speedKmh ?? 0.0),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          color: Color(0xFF1687FF),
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
                        color: const Color(0xEE11141C),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: const Color(0xFF1687FF).withValues(alpha: 0.6),
                          width: 1.5,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x66000000),
                            blurRadius: 16,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: Color(0xFF1687FF),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _getEventLabel(_toastEvent!),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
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
              bottom: 140,
              child: FloatingActionButton.small(
                onPressed: _recenter,
                backgroundColor: const Color(0xFF1A1F2C),
                foregroundColor: const Color(0xFF1687FF),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: Color(0xFF2C354B)),
                ),
                child: const Icon(Icons.my_location_rounded, size: 20),
              ),
            ),

          // ── 5. Bottom Playback Controls Bar ──
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: BoxDecoration(
                color: const Color(0xEE101217),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF222838), width: 1.5),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x88000000),
                    blurRadius: 24,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Scrubber and Timestamps
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDuration(frame?.elapsed ?? Duration.zero),
                        style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                      Text(
                        _formatDuration(frame?.totalDuration ?? trip.duration),
                        style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          color: Colors.white38,
                        ),
                      ),
                    ],
                  ),

                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      activeTrackColor: const Color(0xFF1687FF),
                      inactiveTrackColor: const Color(0xFF222838),
                      thumbColor: Colors.white,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                      overlayColor: const Color(0x331687FF),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 14,
                      ),
                    ),
                    child: Slider(
                      value: frame?.progress ?? 0.0,
                      onChanged: (val) {
                        ref.read(tripReplayProvider.notifier).seekTo(val);
                      },
                    ),
                  ),

                  // Controls: Skip Prev, Play/Pause, Skip Next, Speed
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Skip Prev Event
                      IconButton(
                        icon: const Icon(
                          Icons.skip_previous_rounded,
                          color: Colors.white70,
                          size: 24,
                        ),
                        onPressed: () {
                          ref
                              .read(tripReplayProvider.notifier)
                              .skipToPreviousEvent();
                        },
                      ),

                      // Play / Pause
                      GestureDetector(
                        onTap: () {
                          ref
                              .read(tripReplayProvider.notifier)
                              .togglePlayPause();
                        },
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: Color(0xFF1687FF),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            state.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),

                      // Skip Next Event
                      IconButton(
                        icon: const Icon(
                          Icons.skip_next_rounded,
                          color: Colors.white70,
                          size: 24,
                        ),
                        onPressed: () {
                          ref
                              .read(tripReplayProvider.notifier)
                              .skipToNextEvent();
                        },
                      ),

                      // Speed Switcher
                      GestureDetector(
                        onTap: () {
                          ref.read(tripReplayProvider.notifier).cycleSpeed();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF191D28),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFF2C344A)),
                          ),
                          child: Text(
                            state.speed.label,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF1687FF),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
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

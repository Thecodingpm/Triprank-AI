import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/notifications/auto_weekly_report_service.dart';
import 'package:trip_pulse_ai/core/notifications/smart_notification_engine.dart';
import 'package:trip_pulse_ai/core/scoring/driver_scoring_engine.dart';
import 'package:trip_pulse_ai/core/scoring/models/driver_score.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/live_heading_controller.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/speedometer/viewmodel/speedometer_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_progress.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/live_drive/domain/solo_destination_provider.dart';
import 'package:trip_pulse_ai/services/leaderboard/score_submission_helper.dart';
import 'package:trip_pulse_ai/services/review/app_review_service.dart';
import 'package:trip_pulse_ai/ui/widgets/prominent_disclosure_dialog.dart';

import 'components/drive_together_live_hud.dart';
import 'components/drive_together_map_pins.dart';
import 'components/end_drive_control.dart';
import 'components/live_map_controls.dart';
import 'package:trip_pulse_ai/features/maps/presentation/automotive_location_puck.dart';
import 'components/live_speed_display.dart';
import 'components/trip_complete_preview.dart';
import 'components/trip_telemetry_bar.dart';

/// Master Canonical Live Drive Cockpit Screen for TripRank V2.
///
/// Designed with a modern, high-contrast automotive aesthetic inspired by
/// Tesla and Porsche cockpits. Built for glanceable readability in < 1 second.
class LiveDriveScreen extends ConsumerStatefulWidget {
  const LiveDriveScreen({super.key});

  @override
  ConsumerState<LiveDriveScreen> createState() => _LiveDriveScreenState();
}

class _LiveDriveScreenState extends ConsumerState<LiveDriveScreen>
    with SingleTickerProviderStateMixin {
  ITripMapController? _mapController;
  bool _mapReady = true;
  bool _isFollowing = true;
  bool _telemetryExpanded = false;

  // Real device compass + GPS course -> smoothed heading for the pointer and
  // the compass dial. Notifier-driven, so it never rebuilds the whole screen.
  late final LiveHeadingController _headingController = LiveHeadingController(
    vsync: this,
  );
  Trip? _recentlyCompletedTrip;

  // Transient event banner
  String? _recentEventBanner;
  Timer? _eventBannerTimer;
  int _lastEventCount = 0;

  // Cached domain route coordinates to avoid per-build allocations
  List<MapCoordinate> _cachedDomainRoute = const [];
  int _cachedRoutePointsLength = -1;
  TripAnalytics? _cachedAnalytics;
  TripScore _cachedLiveScore = TripScore.empty;

  // Drive Together arrival detector
  final _arrivalDetector = DriveTogetherArrivalDetector();

  @override
  void initState() {
    super.initState();
    _headingController.start();
    _headingController.heading.addListener(_onFusedHeadingChanged);
  }

  @override
  void dispose() {
    _arrivalDetector.reset();
    _eventBannerTimer?.cancel();
    _headingController.heading.removeListener(_onFusedHeadingChanged);
    _headingController.dispose();
    super.dispose();
  }

  // Drives the native map puck's rotation from our fused (compass + GPS,
  // smoothed) heading instead of the SDK's raw sensor tracking, so the
  // on-map pointer keeps the same "glides like Google Maps" feel while still
  // being rendered natively (zero lag while panning). See AutomotiveLocationPuck.
  void _onFusedHeadingChanged() {
    _mapController?.updatePuckBearing(_headingController.heading.value);
  }

  void _fitGroupBounds(
    MapCoordinate? userPos,
    List<FriendPresence> groupPresence,
    DriveTogetherDestination? destination,
  ) {
    final points = <MapCoordinate>[];
    if (userPos != null) points.add(userPos);
    for (final p in groupPresence) {
      points.add(MapCoordinate(p.latitude, p.longitude));
    }
    if (destination != null) {
      points.add(MapCoordinate(destination.latitude, destination.longitude));
    }
    if (points.isNotEmpty && _mapController != null) {
      setState(() => _isFollowing = false);
      _mapController!.fitRoute(points, padding: 60.0);
    }
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }

  void _triggerEventBanner(String text) {
    if (!mounted) return;
    _eventBannerTimer?.cancel();
    setState(() {
      _recentEventBanner = text;
    });
    _eventBannerTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() {
          _recentEventBanner = null;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final recording = ref.watch(tripRecordingProvider);
    final speedometer = ref.watch(speedometerProvider);
    final unit = ref.watch(unitProvider);
    final mapConfig = ref.watch(mapConfigProvider);

    final isRecording = recording.status == RecordingState.recording;
    final isIdle = recording.status == RecordingState.idle;

    // Check for new driving events to show transient feedback
    if (recording.events.length > _lastEventCount) {
      _lastEventCount = recording.events.length;
      final latest = recording.events.last;
      String? msg;
      if (latest.type == DrivingEventType.harshBraking) {
        msg = 'Hard Braking Detected';
      } else if (latest.type == DrivingEventType.harshAcceleration) {
        msg = 'Strong Acceleration Detected';
      } else if (latest.type == DrivingEventType.sharpTurn) {
        msg = 'Hard Cornering Detected';
      }
      if (msg != null) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _triggerEventBanner(msg!),
        );
      }
    } else if (recording.events.isEmpty) {
      _lastEventCount = 0;
    }

    // Live driver index calculation
    final liveAnalytics = recording.liveAnalytics;
    // UI timers and speed updates must not rescore unchanged trip analytics.
    if (!identical(liveAnalytics, _cachedAnalytics)) {
      _cachedAnalytics = liveAnalytics;
      _cachedLiveScore = liveAnalytics != null
          ? DriverScoringEngine.computeTripScore(liveAnalytics)
          : TripScore.empty;
    }
    final liveScore = _cachedLiveScore;

    // Last GPS fix for vehicle marker and GPS quality (prefer latest live point even if not yet in route)
    final hasRoute = recording.routePoints.isNotEmpty;
    final lastPoint =
        recording.lastLivePoint ??
        (hasRoute ? recording.routePoints.last : null);

    // Feed the heading fusion (compass when slow, GPS course when driving).
    _headingController.updateGps(
      courseDeg: lastPoint?.heading,
      speedKmh: speedometer.currentSpeedKmh,
    );

    final vehicleState = lastPoint != null
        ? MapVehicleState(
            position: MapCoordinate(lastPoint.latitude, lastPoint.longitude),
            bearing: lastPoint.heading,
            speedKmh: speedometer.currentSpeedKmh,
          )
        : null;

    if (_cachedRoutePointsLength != recording.routePoints.length) {
      _cachedRoutePointsLength = recording.routePoints.length;
      _cachedDomainRoute = recording.routePoints
          .map((p) => MapCoordinate(p.latitude, p.longitude))
          .toList(growable: false);
    }
    final domainRoute = _cachedDomainRoute;

    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final topSafe = mediaQuery.padding.top;
    final bottomSafe = mediaQuery.padding.bottom;

    // Top overlay clearance (status bar + top action row)
    final topOverlayHeight = topSafe + 50.0;

    // Bottom overlay height accounting for telemetry and end-drive controls
    final double bottomOverlayHeight;
    if (isIdle) {
      bottomOverlayHeight = 56.0 + 20.0 + bottomSafe;
    } else if (_telemetryExpanded) {
      bottomOverlayHeight = 155.0 + 42.0 + 30.0 + bottomSafe;
    } else {
      bottomOverlayHeight = 46.0 + 42.0 + 30.0 + bottomSafe;
    }

    // Top boundary of the bottom controls
    final controlsTopY = screenHeight - bottomOverlayHeight;
    final usableMapHeight = (controlsTopY - topOverlayHeight).clamp(
      100.0,
      screenHeight,
    );

    // Target framing:
    // - Vehicle marker sits roughly 60-65% down from top of usable map viewport
    // - Keep at least 120-160 logical pixels clear above bottom controls
    // - Maintain more visible map space ahead of the vehicle than behind it
    final targetFromUsableTop = topOverlayHeight + (usableMapHeight * 0.63);
    final maxAllowedTargetY = controlsTopY - 140.0;
    final effectiveTargetY =
        (targetFromUsableTop > maxAllowedTargetY
                ? maxAllowedTargetY
                : targetFromUsableTop)
            .clamp(screenHeight * 0.48, screenHeight * 0.64);

    final dy = effectiveTargetY - (screenHeight / 2.0);
    final dynamicViewportPadding = EdgeInsets.only(
      top: dy < 0 ? 2 * (-dy) : 0.0,
      bottom: dy > 0 ? 2 * dy : 0.0,
    );
    final controlsRowTop = (topSafe + 54.0).clamp(76.0, 105.0);

    // ── Drive Together Active Group State ──
    final activeGroup = ref.watch(activeDriveTogetherSessionProvider);
    final isGroupDrive =
        activeGroup != null &&
        activeGroup.session.status == DriveTogetherStatus.active;

    final List<DriveTogetherParticipant> participants;
    final List<FriendPresence> allPresence;
    final List<FriendProfile> friends;
    if (isGroupDrive) {
      participants =
          ref
              .watch(driveTogetherParticipantsProvider(activeGroup.session.id))
              .valueOrNull ??
          const [];
      allPresence = ref.watch(friendPresenceProvider).valueOrNull ?? const [];
      friends = ref.watch(friendsProvider).valueOrNull ?? const [];
    } else {
      participants = const [];
      allPresence = const [];
      friends = const [];
    }

    final String? currentUid;
    if (isGroupDrive) {
      currentUid = ref.read(driveTogetherRepositoryProvider).currentUid;
    } else {
      currentUid = null;
    }
    final participantNames = {for (final f in friends) f.uid: f.displayName};
    final participantAvatarIds = {for (final f in friends) f.uid: f.avatarId};
    final groupPresence = isGroupDrive
        ? filterDriveTogetherPresence(
            presence: allPresence,
            participants: participants,
          ).where((p) => p.uid != currentUid).toList(growable: false)
        : const <FriendPresence>[];

    final groupProgressList = isGroupDrive
        ? deriveGroupProgress(
            session: activeGroup.session,
            participants: participants,
            presenceList: allPresence,
            now: DateTime.now(),
          )
        : const <DriveTogetherParticipantProgress>[];

    // Build custom map markers for destination & participants
    final customMarkers = <MapCustomMarker>[];
    if (isGroupDrive) {
      final destination = activeGroup.session.destination;
      if (destination != null) {
        customMarkers.add(
          MapCustomMarker(
            id: 'dt_destination',
            coordinate: MapCoordinate(
              destination.latitude,
              destination.longitude,
            ),
            width: 140,
            height: 44,
            child: DestinationMapPin(destination: destination),
          ),
        );
      }

      final participantsByUid = {for (final p in participants) p.userId: p};
      for (final p in groupPresence) {
        final participant = participantsByUid[p.uid];
        if (participant != null) {
          final freshness = evaluatePresenceFreshness(
            p.updatedAt,
            DateTime.now(),
          );
          customMarkers.add(
            MapCustomMarker(
              id: 'dt_participant_${p.uid}',
              coordinate: MapCoordinate(p.latitude, p.longitude),
              width: 120,
              height: 40,
              child: GroupParticipantPin(
                name: participantNames[p.uid] ?? 'Driver',
                avatarId: participantAvatarIds[p.uid] ?? 'img1',
                state: participant.state,
                freshness: freshness,
                speedKmh: p.speedKmh,
                onTap: () {
                  if (_mapController != null) {
                    setState(() => _isFollowing = false);
                    _mapController!.setCamera(
                      MapCameraState(
                        center: MapCoordinate(p.latitude, p.longitude),
                        zoom: 15.5,
                      ),
                    );
                  }
                },
              ),
            ),
          );
        }
      }

      // Conservative destination arrival detection
      if (destination != null &&
          activeGroup.participant.state ==
              DriveTogetherParticipantState.driving &&
          lastPoint != null) {
        final arrived = _arrivalDetector.evaluateSample(
          latitude: lastPoint.latitude,
          longitude: lastPoint.longitude,
          speedKmh: speedometer.currentSpeedKmh,
          accuracyMeters: lastPoint.accuracy,
          sampleTimestamp: lastPoint.timestamp,
          destination: destination,
          now: DateTime.now(),
        );
        if (arrived) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            try {
              await ref
                  .read(driveTogetherRepositoryProvider)
                  .markArrived(activeGroup.session.id);
              _triggerEventBanner(
                'Arrived at ${destination.name.split(',').first}!',
              );
            } catch (_) {}
          });
        }
      }
    } else {
      // Solo trip with an optional destination set from the dashboard.
      final soloDestination = ref.watch(soloDestinationProvider);
      if (soloDestination != null) {
        customMarkers.add(
          MapCustomMarker(
            id: 'solo_destination',
            coordinate: MapCoordinate(
              soloDestination.latitude,
              soloDestination.longitude,
            ),
            width: 140,
            height: 44,
            child: DestinationMapPin(destination: soloDestination),
          ),
        );

        if (isRecording && lastPoint != null) {
          final arrived = _arrivalDetector.evaluateSample(
            latitude: lastPoint.latitude,
            longitude: lastPoint.longitude,
            speedKmh: speedometer.currentSpeedKmh,
            accuracyMeters: lastPoint.accuracy,
            sampleTimestamp: lastPoint.timestamp,
            destination: soloDestination,
            now: DateTime.now(),
          );
          if (arrived) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _triggerEventBanner(
                'Arrived at ${soloDestination.name.split(',').first}!',
              );
            });
          }
        }
      }
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── 0. Dark Automotive Fallback Background ──
            Positioned.fill(
              child: Container(
                color: Colors.black,
                child: const Opacity(
                  opacity: 0.08,
                  child: CustomPaint(painter: _LiveDriveGridPainter()),
                ),
              ),
            ),

            // ── 1. Full-screen Automotive Map (Fades in when ready) ──
            Positioned.fill(
              child: AnimatedOpacity(
                opacity: _mapReady ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 300),
                child: TripMapView(
                  config: mapConfig,
                  theme: const TripMapTheme(
                    routeColor: Color(0xFFE8E8E8),
                    routeWidth: 4,
                    routeGlowWidth: 0,
                    outerRouteColor: Color(0xB3000000),
                    outerRouteWidth: 7,
                    showStartEndMarkers: false,
                  ),
                  showStartEndMarkers: false,
                  route: domainRoute,
                  vehicleState: vehicleState,
                  smoothVehicleMotion: true,
                  // The camera follows GPS course while driving and holds its
                  // bearing while parked. The pointer is drawn at
                  // (device heading - camera bearing), so it points straight up
                  // when driving and swings with the phone's compass when
                  // standing still, like Google Maps.
                  vehicleBuilder: (context, vehicle) => AnimatedBuilder(
                    animation: _headingController.puckListenable,
                    builder: (context, _) => AutomotiveLocationPuck(
                      size: 96,
                      heading: _headingController.puckRotation,
                    ),
                  ),
                  viewportPadding: dynamicViewportPadding,
                  customMarkers: customMarkers,
                  // The own-vehicle dot is rendered as a native Mapbox puck
                  // (see MapboxTripMapAdapter.updatePuckBearing) so it pans
                  // in lockstep with the map instead of lagging behind a
                  // Flutter overlay reprojected after each camera move.
                  useNativeLocationPuck: true,
                  cameraMode: _isFollowing
                      ? (isRecording
                            ? MapCameraMode.followHeading
                            : MapCameraMode.follow)
                      : MapCameraMode.free,
                  onGesture: () {
                    if (_isFollowing) {
                      setState(() => _isFollowing = false);
                    }
                  },
                  onCameraChanged: (camera) {
                    // Notifier only: no setState, so camera animation at
                    // display rate never rebuilds the whole cockpit.
                    _headingController.cameraBearing.value =
                        ((camera.bearing % 360) + 360) % 360;
                  },
                  onMapReady: (controller) {
                    _mapController = controller;
                    controller.updatePuckBearing(_headingController.heading.value);
                    if (!_mapReady && mounted) {
                      setState(() => _mapReady = true);
                    }
                  },
                ),
              ),
            ),

            // ── 2. Top and Bottom Ambient Vignettes ──
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 160,
              child: IgnorePointer(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xDD000000), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 260,
              child: IgnorePointer(
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xFA000000), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),

            // ── 3. Back navigation ──
            if (Navigator.canPop(context))
              Positioned(
                top: 0,
                left: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _GlassIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
              ),

            // ── 4. Transient Driving Event Feedback ──
            if (_recentEventBanner != null)
              Positioned(
                top: 80,
                left: 20,
                right: 20,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xE61E2538),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFFFF9F0A),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: Color(0xFFFF9F0A),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _recentEventBanner!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // ── 5. Speed Display (Active or Ready) ──
            Positioned(
              top: controlsRowTop,
              left: 16,
              child: LiveSpeedDisplay(
                speedKmh: speedometer.currentSpeedKmh,
                formattedSpeed: unit.formatSpeedValue(
                  speedometer.currentSpeedKmh,
                ),
                speedUnitLabel: unit.speedLabel,
                onToggleUnit: () => ref.read(unitProvider.notifier).toggle(),
                isRecording: isRecording,
              ),
            ),

            // ── 5b. Drive Together Live Group HUD ──
            if (isGroupDrive)
              Positioned(
                top: controlsRowTop + 74.0,
                left: 16,
                child: DriveTogetherLiveHud(
                  session: activeGroup.session,
                  progressList: groupProgressList,
                  participantNames: participantNames,
                  currentUid: currentUid ?? '',
                  isMetric: unit.isMetric,
                  onFitGroup: () => _fitGroupBounds(
                    vehicleState?.position,
                    groupPresence,
                    activeGroup.session.destination,
                  ),
                ),
              ),

            // ── 6. Floating Map Controls (Right Side) ──
            Positioned(
              top: controlsRowTop,
              right: 16,
              child: LiveMapControls(
                isFollowing: _isFollowing,
                headingController: _headingController,
                onRecenter: () async {
                  setState(() => _isFollowing = true);
                  if (vehicleState != null) {
                    await _mapController?.setVehiclePosition(vehicleState);
                  }
                  await _mapController?.followVehicle(
                    followHeading: isRecording,
                  );
                },
                onResetNorth: () async {
                  setState(() => _isFollowing = false);
                  _headingController.cameraBearing.value = 0;
                  _mapController?.stopFollowing();
                  await _mapController?.setBearing(0);
                },
              ),
            ),

            // ── 7. Bottom Floating Telemetry & Controls ──
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // During Active/Paused trip: Telemetry Bar
                      if (!isIdle) ...[
                        TripTelemetryBar(
                          formattedDistance: unit.formatDistance(
                            recording.totalDistanceKm,
                            decimals: 2,
                          ),
                          formattedDuration: _formatDuration(recording.elapsed),
                          formattedAvgSpeed: unit.formatSpeed(
                            speedometer.averageSpeedKmh,
                          ),
                          formattedTopSpeed: unit.formatSpeed(
                            speedometer.maxSpeedKmh,
                          ),
                          scoreValue: liveScore.overall,
                          scoreGrade: liveScore.grade,
                          longitudinalG: recording.liveDisplayLongitudinalG,
                          lateralG: recording.liveDisplayLateralG,
                          calibrationState: recording.motionCalibrationState,
                          eventCount: recording.events.length,
                          isExpanded: _telemetryExpanded,
                          onToggleExpand: () {
                            setState(() {
                              _telemetryExpanded = !_telemetryExpanded;
                            });
                          },
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Start or End Control
                      EndDriveControl(
                        isRecording: !isIdle,
                        onStart: () async {
                          final agreed = await showBackgroundLocationDisclosure(
                            context,
                          );
                          if (agreed && context.mounted) {
                            setState(() => _isFollowing = true);
                            ref
                                .read(tripRecordingProvider.notifier)
                                .startTrip();
                          }
                        },
                        onConfirmEnd: () async {
                          final trip = await ref
                              .read(tripRecordingProvider.notifier)
                              .stopTrip();
                          ref.read(soloDestinationProvider.notifier).state =
                              null;
                          if (trip == null) {
                            if (mounted && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Drive at least 10 metres to save a trip.',
                                  ),
                                ),
                              );
                            }
                          } else {
                            ref
                                .read(smartNotificationProvider.notifier)
                                .onTripCompleted(trip);
                            ref
                                .read(autoWeeklyReportProvider.notifier)
                                .checkForNewReport();
                            submitScoreAfterTrip(ref, trip);
                            AppReviewService.onTripCompleted();
                            if (mounted && context.mounted) {
                              context.pushReplacement(
                                '/trip-recap/${trip.id}',
                                extra: trip,
                              );
                            }
                          }
                        },
                        onDiscard: () {
                          ref
                              .read(tripRecordingProvider.notifier)
                              .discardTrip();
                          ref.read(soloDestinationProvider.notifier).state =
                              null;
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // ── 8. Trip Completed Summary Preview (Overlay) ──
            if (_recentlyCompletedTrip != null)
              Positioned(
                left: 20,
                right: 20,
                bottom: 40,
                child: TripCompletePreview(
                  trip: _recentlyCompletedTrip!,
                  formattedDistance: unit.formatDistance(
                    _recentlyCompletedTrip!.distanceKm,
                    decimals: 2,
                  ),
                  formattedDuration: _formatDuration(
                    _recentlyCompletedTrip!.duration,
                  ),
                  formattedTopSpeed: unit.formatSpeed(
                    _recentlyCompletedTrip!.analytics?.maxSpeedKmh ?? 0.0,
                  ),
                  scoreValue:
                      (_recentlyCompletedTrip!.analytics?.overallScore
                                  .round() ??
                              100)
                          .toDouble(),
                  scoreGrade: _recentlyCompletedTrip!.analytics?.grade ?? 'A',
                  onViewRecap: () {
                    final trip = _recentlyCompletedTrip!;
                    setState(() => _recentlyCompletedTrip = null);
                    context.push('/trip-recap/${trip.id}', extra: trip);
                  },
                  onDismiss: () {
                    setState(() => _recentlyCompletedTrip = null);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _GlassIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: const Color(0xEE111111),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF222222), width: 1),
        ),
        child: Icon(icon, color: Colors.white70, size: 18),
      ),
    );
  }
}

class _LiveDriveGridPainter extends CustomPainter {
  const _LiveDriveGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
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

/// Alias for canonical active drive mode view.
typedef ActiveDriveView = LiveDriveScreen;

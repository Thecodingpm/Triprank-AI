import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_history/viewmodel/trip_history_viewmodel.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/notifications/auto_weekly_report_service.dart';
import 'package:trip_pulse_ai/core/notifications/smart_notification_engine.dart';
import 'package:trip_pulse_ai/core/scoring/driver_scoring_engine.dart';
import 'package:trip_pulse_ai/core/scoring/models/driver_score.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/presentation/map_puck_image_generator.dart';
import 'package:trip_pulse_ai/features/maps/presentation/live_heading_controller.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/speedometer/viewmodel/speedometer_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/features/trips/domain/trip_speed_distribution.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_progress.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/live_drive/domain/solo_destination_provider.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/leaderboard/score_submission_helper.dart';
import 'package:trip_pulse_ai/ui/widgets/prominent_disclosure_dialog.dart';

import 'components/drive_together_live_hud.dart';
import 'components/drive_together_map_pins.dart';
import 'components/live_drive_palette.dart';
import 'components/participant_pin_image.dart';
import 'components/end_drive_control.dart';
import 'components/live_map_controls.dart';
import 'components/trip_complete_preview.dart';
import 'components/trip_telemetry_bar.dart';
import 'package:trip_pulse_ai/features/trips/presentation/widgets/trip_share_sheet.dart';

/// Temporary raw-GPS diagnostic overlay for testing a live simulated/spoofed
/// drive against a release build with no console access. Never on unless
/// explicitly built with --dart-define=SHOW_GPS_DIAGNOSTICS=true — never
/// true in a real release build.
const bool _kShowGpsDiagnostics = bool.fromEnvironment('SHOW_GPS_DIAGNOSTICS');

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

  // Tracks each Drive Together participant's last-seen state so we can
  // banner a transition into finished/left — otherwise a participant who
  // ends their trip just silently vanishes from the live HUD with no
  // indication anything happened.
  final Map<String, DriveTogetherParticipantState> _lastParticipantStates = {};

  TripAnalytics? _cachedAnalytics;
  TripScore _cachedLiveScore = TripScore.empty;

  // Drive Together arrival detector
  final _arrivalDetector = DriveTogetherArrivalDetector();

  // Arrival is detected from build(), which can run many times per second while
  // GPS updates. These latch so the banner and the Firestore write happen once.
  bool _hasMarkedGroupArrival = false;
  bool _hasAnnouncedSoloArrival = false;

  // The user's own pointer: an upright native marker drawn at the same
  // smoothed position the camera follows (see TripMapView.selfMarkerImage),
  // matching the first-drive map's pointer. The SDK puck lies flat on the
  // tilted driving map and squashes into an oval.
  Uint8List? _selfMarkerImage;
  String? _selfVehicleModelAssetPath;
  String? _loadedSelfCarId;
  bool _selfMarkerRotates = true;
  bool _hasCrossed3dSpeedInTrip = false;
  // Map lighting the current pointer image was drawn for; the default
  // pointer has a darker variant for the light daytime map.
  bool? _selfMarkerForLight;
  final ValueNotifier<double> _selfMarkerRotation = ValueNotifier<double>(0);

  void _syncSelfMarkerRotation() =>
      _selfMarkerRotation.value = _headingController.puckRotation;

  // Latest rendered pin per participant uid, and the content key it was
  // requested for, so a pin only re-rasterizes when what it shows changes.
  final Map<String, Uint8List> _participantPinImages = {};
  final Map<String, String> _participantPinKeys = {};
  final Map<String, CarMarkerOption> _participantCarOptions = {};
  final Set<String> _participantCarLookupsInFlight = {};
  final Map<String, Uint8List> _participantCarPngBytes = {};

  void _ensureParticipantCarResolved(String? carMarkerId) {
    if (carMarkerId == null || carMarkerId.isEmpty) return;
    if (_participantCarOptions.containsKey(carMarkerId) ||
        _participantCarLookupsInFlight.contains(carMarkerId)) {
      return;
    }
    _participantCarLookupsInFlight.add(carMarkerId);
    CarMarkerCatalog.optionForId(carMarkerId)
        .then((option) async {
          _participantCarOptions[carMarkerId] = option;
          if (!option.isDefault &&
              !option.has3dModel &&
              option.assetPath != null &&
              !_participantCarPngBytes.containsKey(option.assetPath!)) {
            final bytes = await MapPuckImageGenerator.loadCarMarkerBytes(
              option.assetPath!,
            );
            _participantCarPngBytes[option.assetPath!] = bytes;
          }
          if (mounted) setState(() {});
        })
        .whenComplete(() => _participantCarLookupsInFlight.remove(carMarkerId));
  }

  void _ensureParticipantPinImage(
    String uid, {
    required String name,
    required String avatarId,
    required ParticipantPinStyle style,
    required double pixelRatio,
  }) {
    final key =
        '$name|$avatarId|${style.statusText}|${style.accent.toARGB32()}|${style.dimmed}|$pixelRatio';
    if (_participantPinKeys[uid] == key) return;
    _participantPinKeys[uid] = key;
    ParticipantPinImage.render(
          name: name,
          avatarId: avatarId,
          statusText: style.statusText,
          accent: style.accent,
          dimmed: style.dimmed,
          pixelRatio: pixelRatio,
        )
        .then((bytes) {
          if (!mounted || _participantPinKeys[uid] != key) return;
          setState(() => _participantPinImages[uid] = bytes);
        })
        .catchError((Object e) {
          debugPrint('Participant pin render failed: $e');
          if (_participantPinKeys[uid] == key) _participantPinKeys.remove(uid);
        });
  }

  // Same pointer choice as the map SDK puck elsewhere: the saved pin
  // identity, or the default dot-and-cone. Only the dot-and-cone rotates
  // with heading; an avatar/emoji badge stays upright.
  Future<void> _loadSelfMarkerImage({required bool forLightMap}) async {
    Uint8List bytes;
    String? modelAssetPath;
    String loadedCarId = CarMarkerOption.defaultOption.id;
    var rotates = true;
    try {
      final selectedCar = await CarMarkerCatalog.getSelected();
      loadedCarId = selectedCar.id;
      modelAssetPath = selectedCar.modelAssetPath;
      if (!selectedCar.isDefault && !selectedCar.has3dModel) {
        bytes = await MapPuckImageGenerator.loadCarMarkerBytes(
          selectedCar.assetPath!,
        );
      } else {
        final prefs = await SharedPreferences.getInstance();
        final pinType = prefs.getString('user_map_pin_type');
        if (pinType == null ||
            pinType == 'minimal_puck' ||
            pinType == 'default') {
          bytes = await MapPuckImageGenerator.generateMinimalCompositePuckBytes(
            forLightMap: forLightMap,
          );
        } else {
          bytes = await MapPuckImageGenerator.generatePuckBytes({
            'pinType': pinType,
            'avatarId': prefs.getString('user_avatar_id') ?? 'img1',
            'pinEmoji': prefs.getString('user_map_pin_emoji') ?? '😎',
            'pinSkin': prefs.getString('user_map_pin_skin') ?? 'cyber_puck',
          });
          rotates = false;
        }
      }
    } catch (_) {
      bytes = await MapPuckImageGenerator.generateMinimalCompositePuckBytes(
        forLightMap: forLightMap,
      );
    }
    if (mounted && _selfMarkerForLight == forLightMap) {
      setState(() {
        _selfMarkerImage = bytes;
        _selfVehicleModelAssetPath = modelAssetPath;
        _loadedSelfCarId = loadedCarId;
        _selfMarkerRotates = rotates;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _headingController.start();
    _headingController.heading.addListener(_onFusedHeadingChanged);
    _headingController.puckListenable.addListener(_syncSelfMarkerRotation);
  }

  @override
  void dispose() {
    _arrivalDetector.reset();
    _eventBannerTimer?.cancel();
    _headingController.heading.removeListener(_onFusedHeadingChanged);
    _headingController.puckListenable.removeListener(_syncSelfMarkerRotation);
    _headingController.dispose();
    _selfMarkerRotation.dispose();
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
    final isSaving = recording.status == RecordingState.saving;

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

    // Override vehicleState with static Developer Location only when idle or on
    // real GPS checks; never pin it over an active simulated road drive, or the
    // car pointer stays frozen at the mock spot instead of driving the route.
    final isDeveloperSimulation =
        recording.currentTrip?.startSource == 'developer_simulation';
    final mockLocation = ref.watch(developerMockLocationProvider);
    final useMockLocation =
        !isDeveloperSimulation &&
        developerLocationToolsAvailable() &&
        mockLocation.enabled;
    final vehicleState = useMockLocation
        ? MapVehicleState(
            position: MapCoordinate(
              mockLocation.latitude,
              mockLocation.longitude,
            ),
            bearing: 0,
            speedKmh: 0,
          )
        : (lastPoint != null
              ? MapVehicleState(
                  position: MapCoordinate(
                    lastPoint.latitude,
                    lastPoint.longitude,
                  ),
                  bearing: lastPoint.heading,
                  speedKmh: speedometer.currentSpeedKmh,
                )
              : null);
    final simulationRouteCoords = isDeveloperSimulation
        ? [
            for (final point in recording.routePoints)
              MapCoordinate(point.latitude, point.longitude),
          ]
        : const <MapCoordinate>[];
    final simulationRouteColors = isDeveloperSimulation
        ? TripSpeedDistribution.routeColorsForSpeed(
            recording.routePoints,
            unitSystem: unit.system,
          )
        : null;

    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final topSafe = mediaQuery.padding.top;
    final bottomSafe = mediaQuery.padding.bottom;

    // Top overlay clearance (status bar + top action row)
    final topOverlayHeight = topSafe + 50.0;

    // Bottom overlay height accounting for telemetry and end-drive controls
    // Bottom sheet: padding + optional drag handle and stats card + the
    // 56pt start/end pill.
    final double bottomOverlayHeight;
    if (isIdle) {
      bottomOverlayHeight = 16.0 + 56.0 + 12.0 + bottomSafe;
    } else if (_telemetryExpanded) {
      bottomOverlayHeight = 26.0 + 146.0 + 14.0 + 56.0 + 12.0 + bottomSafe;
    } else {
      bottomOverlayHeight = 26.0 + 76.0 + 14.0 + 56.0 + 12.0 + bottomSafe;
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
    final participantCarMarkerIds = {
      for (final f in friends) f.uid: f.carMarkerId,
    };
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

    // Notify when a friend finishes or leaves the shared drive — otherwise
    // they just silently vanish from the live HUD with no indication.
    if (isGroupDrive) {
      for (final p in participants) {
        if (p.userId == currentUid) continue;
        final previous = _lastParticipantStates[p.userId];
        final isNowGone =
            p.state == DriveTogetherParticipantState.finished ||
            p.state == DriveTogetherParticipantState.left;
        final wasActive =
            previous != null &&
            previous != DriveTogetherParticipantState.finished &&
            previous != DriveTogetherParticipantState.left;
        if (isNowGone && wasActive) {
          final name = participantNames[p.userId] ?? 'Your friend';
          final msg = p.state == DriveTogetherParticipantState.finished
              ? '$name finished their drive'
              : '$name left the drive';
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _triggerEventBanner(msg),
          );
        }
        _lastParticipantStates[p.userId] = p.state;
      }
    }

    // Build custom map markers for destination & participants
    final customMarkers = <MapCustomMarker>[];
    // Friends are native map annotations, not Flutter overlays: the map
    // engine positions them in the same frame as the camera, like the own
    // GPS puck. An overlay has to be reprojected through an async platform
    // round trip, which can't keep up with the tilted follow camera and made
    // friend pins lag and jump.
    final participantMarkers = <NativeMapMarker>[];
    final extra3dVehicles = <Extra3dVehicleMarker>[];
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
          final friendCarId = participantCarMarkerIds[p.uid];
          _ensureParticipantCarResolved(friendCarId);
          final friendCar = friendCarId == null
              ? null
              : _participantCarOptions[friendCarId];
          final coord = MapCoordinate(p.latitude, p.longitude);
          if (friendCar != null &&
              friendCar.modelAssetPath != null &&
              p.speedKmh >= 4.0) {
            extra3dVehicles.add(
              Extra3dVehicleMarker(
                id: p.uid,
                coordinate: coord,
                bearing: p.heading,
                modelAssetPath: friendCar.modelAssetPath!,
              ),
            );
          } else if (friendCar != null &&
              !friendCar.isDefault &&
              friendCar.assetPath != null) {
            final carPng = _participantCarPngBytes[friendCar.assetPath!];
            if (carPng != null) {
              participantMarkers.add(
                NativeMapMarker(
                  id: 'dt_car_${p.uid}',
                  coordinate: coord,
                  image: carPng,
                  rotationDeg: p.heading,
                ),
              );
            }
          }

          final freshness = evaluatePresenceFreshness(
            p.updatedAt,
            DateTime.now(),
          );
          _ensureParticipantPinImage(
            p.uid,
            name: participantNames[p.uid] ?? 'Driver',
            avatarId: participantAvatarIds[p.uid] ?? 'img1',
            style: participantPinStyle(
              state: participant.state,
              freshness: freshness,
              speedKmh: p.speedKmh,
            ),
            pixelRatio: mediaQuery.devicePixelRatio,
          );
          final pinImage = _participantPinImages[p.uid];
          if (pinImage == null) continue;
          participantMarkers.add(
            NativeMapMarker(
              id: 'dt_participant_${p.uid}',
              coordinate: coord,
              image: pinImage,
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
        if (arrived && !_hasMarkedGroupArrival) {
          _hasMarkedGroupArrival = true;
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
          if (arrived && !_hasAnnouncedSoloArrival) {
            _hasAnnouncedSoloArrival = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _triggerEventBanner(
                'Arrived at ${soloDestination.name.split(',').first}!',
              );
            });
          }
        }
      }
    }

    final effectiveSpeedKmh = useMockLocation
        ? 0.0
        : speedometer.currentSpeedKmh;
    if (!isRecording) {
      _hasCrossed3dSpeedInTrip = false;
    } else if (effectiveSpeedKmh >= 4.0) {
      _hasCrossed3dSpeedInTrip = true;
    }

    final selectedCar = ref.watch(selectedCarMarkerProvider).asData?.value;
    final rawVehicleModelAssetPath = selectedCar != null
        ? selectedCar.modelAssetPath
        : _selfVehicleModelAssetPath;
    // Only render the 3D .glb car once actively driving outdoors (>= 4 km/h);
    // while stationary/indoors, keep the flat 2D puck so 3D buildings don't
    // clip through a parked vehicle mesh.
    final vehicleModelAssetPath =
        (rawVehicleModelAssetPath != null &&
            isRecording &&
            _hasCrossed3dSpeedInTrip)
        ? rawVehicleModelAssetPath
        : null;

    final mapLook = _LiveMapLook.forTime(DateTime.now());
    final selectedCarChanged =
        selectedCar != null && _loadedSelfCarId != selectedCar.id;
    if (_selfMarkerForLight != mapLook.isLight || selectedCarChanged) {
      final targetLight = mapLook.isLight;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_selfMarkerForLight == targetLight &&
            _loadedSelfCarId == selectedCar?.id) {
          return;
        }
        _selfMarkerForLight = targetLight;
        _loadSelfMarkerImage(forLightMap: targetLight);
      });
    }
    final Widget scaffold = Scaffold(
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
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                // Dark status-bar icons over the light daytime map.
                value: mapLook.isLight
                    ? SystemUiOverlayStyle.dark
                    : SystemUiOverlayStyle.light,
                child: AnimatedOpacity(
                  opacity: _mapReady ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 300),
                  child: TripMapView(
                    config: mapConfig,
                    styleUri: _LiveMapLook.styleUri,
                    theme: mapLook.theme,
                    showStartEndMarkers: false,
                    // During an active real drive we keep the map uncluttered;
                    // during a developer simulation we draw the live road trail
                    // behind the moving car so movement and speed colors are
                    // immediately verifiable on the map.
                    route: simulationRouteCoords,
                    routePointColors: simulationRouteColors,
                    vehicleState: vehicleState,
                    smoothVehicleMotion: true,
                    // The pointer turns with (device heading - camera
                    // bearing): straight up while driving, swinging with the
                    // compass when parked, like Google Maps. Developer
                    // Location just moves vehicleState, so it needs nothing
                    // special here.
                    selfMarkerImage: _selfMarkerImage,
                    selfMarkerRotation: _selfMarkerRotates
                        ? _selfMarkerRotation
                        : null,
                    vehicleModelAssetPath: vehicleModelAssetPath,
                    extra3dVehicles: extra3dVehicles,
                    viewportPadding: dynamicViewportPadding,
                    customMarkers: customMarkers,
                    nativeMarkers: participantMarkers,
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
                      controller.updatePuckBearing(
                        _headingController.heading.value,
                      );
                      if (!_mapReady && mounted) {
                        setState(() => _mapReady = true);
                      }
                    },
                  ),
                ),
              ),
            ),

            // ── 3. Back navigation ──
            // Reached via context.go(AppRoutes.liveDrive) (e.g. starting a
            // Drive Together trip) replaces the stack, leaving nothing to
            // pop — hiding the button there left no way back to the
            // dashboard at all (e.g. after a too-short trip that discards
            // instead of navigating to a recap). Always show it; fall back
            // to the dashboard when there's truly nothing to pop to.
            // Hidden while a trip runs (End Trip is the way out then).
            if (isIdle)
              Positioned(
                top: 0,
                left: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _GlassIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).maybePop();
                        } else {
                          context.go(AppRoutes.dashboard);
                        }
                      },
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
                        Flexible(
                          child: Text(
                            _recentEventBanner!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // ── 5b. Drive Together Live Group HUD ──
            if (isGroupDrive)
              Positioned(
                top: controlsRowTop,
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
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: LiveDrivePalette.sheet,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  border: Border(
                    top: BorderSide(color: LiveDrivePalette.glassBorder),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(16, isIdle ? 16 : 0, 16, 12),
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
                            formattedDuration: _formatDuration(
                              recording.elapsed,
                            ),
                            formattedSpeed: unit.formatSpeed(
                              speedometer.currentSpeedKmh,
                            ),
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
                          const SizedBox(height: 14),
                        ],

                        // Start or End Control
                        EndDriveControl(
                          isRecording:
                              recording.status == RecordingState.recording,
                          isSaving: isSaving,
                          onStart: () async {
                            final agreed =
                                await showBackgroundLocationDisclosure(context);
                            if (agreed && context.mounted) {
                              _arrivalDetector.reset();
                              _hasMarkedGroupArrival = false;
                              _hasAnnouncedSoloArrival = false;
                              setState(() => _isFollowing = true);
                              await ref
                                  .read(tripRecordingProvider.notifier)
                                  .startTrip();
                              if (context.mounted) {
                                final err = ref
                                    .read(tripRecordingProvider)
                                    .errorMessage;
                                if (err != null && err.isNotEmpty) {
                                  ScaffoldMessenger.of(
                                    context,
                                  ).showSnackBar(SnackBar(content: Text(err)));
                                }
                              }
                            }
                          },
                          onConfirmEnd: () async {
                            final trip = await ref
                                .read(tripRecordingProvider.notifier)
                                .stopTrip();
                            if (!mounted) return;
                            ref.read(soloDestinationProvider.notifier).state =
                                null;
                            if (trip == null) {
                              if (mounted && context.mounted) {
                                final outcome = ref
                                    .read(tripRecordingProvider.notifier)
                                    .lastStopOutcome;
                                final message = switch (outcome) {
                                  TripStopOutcome.saveFailed =>
                                    'Could not save this trip. Please try again.',
                                  TripStopOutcome.tooShort =>
                                    'Trip too short to save — drive at least '
                                        '${TripRecordingViewModel.minTripDistanceMeters.round()} m '
                                        'before ending.',
                                  _ => 'Nothing to save yet.',
                                };
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(message)),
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
                              // Refresh all dashboard/history providers so
                              // the UI reflects the new trip immediately.
                              ref.invalidate(dashboardTripsProvider);
                              ref.invalidate(driverScoreProvider);
                              ref.invalidate(tripHistoryProvider);
                              ref.invalidate(accountTripSyncProvider);
                              if (mounted) {
                                setState(() => _recentlyCompletedTrip = trip);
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
                  onShare: () {
                    final trip = _recentlyCompletedTrip!;
                    setState(() => _recentlyCompletedTrip = null);
                    TripShareSheet.show(context, trip: trip);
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

    if (!_kShowGpsDiagnostics) return scaffold;
    return Stack(
      children: [
        scaffold,
        _GpsDiagnosticsOverlay(
          status: recording.status,
          lastPoint: lastPoint,
          routePointCount: recording.routePoints.length,
          totalDistanceKm: recording.totalDistanceKm,
          speedKmh: speedometer.currentSpeedKmh,
        ),
      ],
    );
  }
}

class _GpsDiagnosticsOverlay extends StatelessWidget {
  final RecordingState status;
  final GpsPoint? lastPoint;
  final int routePointCount;
  final double totalDistanceKm;
  final double speedKmh;

  const _GpsDiagnosticsOverlay({
    required this.status,
    required this.lastPoint,
    required this.routePointCount,
    required this.totalDistanceKm,
    required this.speedKmh,
  });

  @override
  Widget build(BuildContext context) {
    final p = lastPoint;
    final text = StringBuffer()
      ..writeln(
        'GPS-DIAG  now=${DateTime.now().toIso8601String().substring(11, 19)}',
      )
      ..writeln('status=${status.name}  routePts=$routePointCount')
      ..writeln(
        'distanceKm=${totalDistanceKm.toStringAsFixed(4)}  speedKmh=${speedKmh.toStringAsFixed(1)}',
      );
    if (p != null) {
      text
        ..writeln(
          'lastPoint: lat=${p.latitude.toStringAsFixed(6)} lon=${p.longitude.toStringAsFixed(6)}',
        )
        ..writeln(
          '  acc=${p.accuracy.toStringAsFixed(1)}m speed=${p.speedKmh.toStringAsFixed(1)}km/h',
        )
        ..write('  ts=${p.timestamp.toIso8601String().substring(11, 19)}');
    } else {
      text.write('lastPoint: NULL (no GPS point received yet)');
    }
    return Positioned(
      top: 50,
      left: 10,
      right: 10,
      child: Container(
        padding: const EdgeInsets.all(8),
        color: Colors.black.withValues(alpha: 0.85),
        child: SelectableText(
          text.toString(),
          style: const TextStyle(
            color: Colors.greenAccent,
            fontSize: 11,
            fontFamily: 'monospace',
          ),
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
        width: 44,
        height: 44,
        decoration: const BoxDecoration(
          color: LiveDrivePalette.glass,
          shape: BoxShape.circle,
          border: Border.fromBorderSide(
            BorderSide(color: LiveDrivePalette.glassBorder),
          ),
          boxShadow: LiveDrivePalette.floatingShadow,
        ),
        child: Icon(icon, color: Colors.white, size: 20),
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

/// Driving map look: Mapbox Standard (3D buildings, landmarks, places) with
/// its lighting following the time of day, like Google Maps' automatic night
/// mode. One instance per preset, so rebuilds don't re-apply the theme.
class _LiveMapLook {
  static const styleUri = 'mapbox://styles/mapbox/standard';
  static const _gold = Color(0xFFE0B556);
  static final Map<String, _LiveMapLook> _byPreset = {};

  final String preset;
  final TripMapTheme theme;

  bool get isLight => preset == 'day' || preset == 'dawn';

  _LiveMapLook._(this.preset)
    : theme = TripMapTheme(
        routeColor: _gold,
        routeWidth: 5,
        routeGlowWidth: 0,
        outerRouteColor: preset == 'day' || preset == 'dawn'
            ? const Color(0xE6FFFFFF)
            : const Color(0xB3000000),
        outerRouteWidth: 8,
        showStartEndMarkers: false,
        // Drawn as an upright marker instead; see _selfMarkerImage.
        showLocationPuck: false,
        basemapConfig: {
          'lightPreset': preset,
          'show3dObjects': true,
          'showPointOfInterestLabels': true,
        },
      );

  static _LiveMapLook forTime(DateTime now) {
    final hour = now.hour;
    final preset = hour >= 7 && hour < 17
        ? 'day'
        : hour >= 17 && hour < 19
        ? 'dusk'
        : hour >= 5 && hour < 7
        ? 'dawn'
        : 'night';
    return _byPreset.putIfAbsent(preset, () => _LiveMapLook._(preset));
  }
}

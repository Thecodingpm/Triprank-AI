import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:compassx/compassx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';

import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/features/friends/ghost_mode_provider.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/friends/friend_invite_link_service.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_config.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/friend_interaction_sheet.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/map_identity_sheet.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/map_reactions_overlay.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/drive_together_panel.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Friends Screen — Fullscreen Map + Floating Draggable Sheet (Wheelz-style)
// Dark automotive map, heading radar beam, friends live speed pins,
// and an "Invite friends 🔗" link-sharing loop.
// ─────────────────────────────────────────────────────────────────────────────

@visibleForTesting
MapCustomMarker? buildOwnLocationMarker({
  required SocialLocationState? location,
  required String avatarId,
  required double fallbackHeading,
  ValueListenable<double>? headingListenable,
}) {
  final sample = location?.sample;
  if (location?.status != SocialLocationStatus.ready || sample == null) {
    return null;
  }
  return MapCustomMarker(
    id: '__triprank_self__',
    coordinate: MapCoordinate(sample.latitude, sample.longitude),
    width: 48,
    height: 48,
    child: _OwnLocationPin(
      avatarId: avatarId,
      heading: sample.heading.isFinite ? sample.heading : fallbackHeading,
      headingListenable: headingListenable,
    ),
  );
}

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  static const _mapStylePreferenceKey = 'friends_map_style';
  ITripMapController? _mapController;
  _FriendsMapStyle _mapStyle = _FriendsMapStyle.dark;
  final ValueNotifier<double> _deviceHeading = ValueNotifier<double>(0.0);
  StreamSubscription<CompassXEvent>? _compassSubscription;
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  // _displayName
  String _displayName = 'Ahmad';
  String _initial = 'A';
  String _avatarId = 'img1';
  Map<String, String> _pinIdentity = {
    'pinType': 'avatar',
    'pinSkin': 'cyber_puck',
    'pinEmoji': '😎',
    'pinStatus': 'Cruising 🏎️',
    'avatarId': 'img1',
  };

  final MapReactionsController _reactionsController = MapReactionsController();

  @override
  void initState() {
    super.initState();
    _startSensorStreams();
    _loadProfile();
    _loadMapStyle();
  }

  @override
  void dispose() {
    _compassSubscription?.cancel();
    _deviceHeading.dispose();
    _reactionsController.dispose();
    _sheetController.dispose();
    super.dispose();
  }

  void _startSensorStreams() {
    // Native, tilt-compensated compass heading. CompassX performs the
    // platform sensor fusion that raw accelerometer/magnetometer math lacked.
    try {
      _compassSubscription = CompassX.events.listen((event) {
        if (!mounted || !event.heading.isFinite) return;
        final next = event.heading % 360;
        final current = _deviceHeading.value;
        final smoothed = _smoothHeading(current, next, 0.18);
        final delta = _headingDelta(current, smoothed).abs();
        if (delta < 0.75) return;
        // Updating a notifier rebuilds only the small compass control. Sensor
        // events must never rebuild the native map platform view.
        _deviceHeading.value = smoothed;
      }, onError: (_) {});
    } catch (_) {}
  }

  double _headingDelta(double from, double to) =>
      ((to - from + 540.0) % 360.0) - 180.0;

  double _smoothHeading(double from, double to, double amount) =>
      (from + _headingDelta(from, to) * amount + 360.0) % 360.0;

  void _handleMapReady(ITripMapController controller) {
    _mapController = controller;
    controller.setStyle(_mapStyle.uri);
    final sample = ref.read(socialLocationProvider).valueOrNull?.sample;
    if (sample != null) {
      controller.setCamera(
        MapCameraState(
          center: MapCoordinate(sample.latitude, sample.longitude),
          zoom: 14.2,
        ),
      );
    }
  }

  void _alignMapToHeading() {
    HapticFeedback.selectionClick();
    final sample = ref.read(socialLocationProvider).valueOrNull?.sample;
    if (sample == null) return;
    _mapController?.setCamera(
      MapCameraState(
        center: MapCoordinate(sample.latitude, sample.longitude),
        zoom: 14.8,
        bearing: _deviceHeading.value,
        pitch: 0.0,
      ),
    );
  }

  Future<void> _loadProfile() async {
    try {
      final service = ref.read(userProfileServiceProvider);
      final name = await service.getDisplayName();
      final avatarId = await service.getAvatarId();
      final pinData = await service.getMapPinIdentity();
      if (mounted) {
        setState(() {
          if (name.isNotEmpty) {
            _displayName = name;
            _initial = name.substring(0, 1).toUpperCase();
          }
          if (avatarId != null && avatarId.isNotEmpty) {
            _avatarId = avatarId;
          }
          _pinIdentity = pinData;
        });
        _mapController?.updateLocationPuckIdentity(_pinIdentity);
      }
    } catch (_) {}
  }

  Future<void> _openMapIdentitySheet() async {
    HapticFeedback.lightImpact();
    final updated = await showMapIdentitySheet(context);
    if (updated != null && mounted) {
      setState(() {
        _pinIdentity = updated;
        if (updated['avatarId'] != null) {
          _avatarId = updated['avatarId']!;
        }
      });
      _mapController?.updateLocationPuckIdentity(_pinIdentity);
      _loadProfile();
    }
  }

  void _toggleGhostMode() {
    HapticFeedback.mediumImpact();
    final next = !ref.read(ghostModeProvider);
    ref.read(ghostModeProvider.notifier).setEnabled(next);
    showAppToast(
      context,
      message: next
          ? 'Ghost Mode on — your location is hidden from friends'
          : 'Ghost Mode off — friends can see you while driving',
      icon: next ? Icons.gps_off_rounded : Icons.gps_fixed_rounded,
    );
  }

  void _recenterMap() {
    HapticFeedback.lightImpact();
    final sample = ref.read(socialLocationProvider).valueOrNull?.sample;
    if (sample == null) return;
    _mapController?.setCamera(
      MapCameraState(
        center: MapCoordinate(sample.latitude, sample.longitude),
        zoom: 14.8,
      ),
    );
  }

  Future<void> _loadMapStyle() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_mapStylePreferenceKey);
    final style = _FriendsMapStyle.values.firstWhere(
      (candidate) => candidate.name == saved,
      orElse: () => _FriendsMapStyle.dark,
    );
    if (!mounted) return;
    setState(() => _mapStyle = style);
    await _mapController?.setStyle(style.uri);
  }

  Future<void> _selectMapStyle(_FriendsMapStyle style) async {
    if (_mapStyle == style) return;
    HapticFeedback.selectionClick();
    setState(() => _mapStyle = style);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_mapStylePreferenceKey, style.name);
    await _mapController?.setStyle(style.uri);
  }

  Future<void> _openMapStyleSheet() async {
    HapticFeedback.selectionClick();
    final selected = await showModalBottomSheet<_FriendsMapStyle>(
      context: context,
      backgroundColor: Colors.transparent,
      showDragHandle: false,
      builder: (_) => _MapStyleSheet(selected: _mapStyle),
    );
    if (selected != null && mounted) await _selectMapStyle(selected);
  }

  Future<void> _centerOnFriend(_FriendLivePin friend) async {
    HapticFeedback.selectionClick();

    // Collapse the friends sheet so the map underneath is actually visible —
    // otherwise "centering" on a friend happens behind a sheet covering most
    // of the screen.
    if (_sheetController.isAttached) {
      _sheetController.animateTo(
        0.16,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }

    final ownSample = ref.read(socialLocationProvider).valueOrNull?.sample;
    if (ownSample != null) {
      // Fit both the friend and your own position in view. This is what
      // makes it distance-aware for free: cameraForCoordinateBounds zooms
      // in tight when the friend is nearby and zooms out automatically when
      // they're across town or in another city — no separate threshold
      // logic needed.
      await _mapController?.fitRoute(
        [
          MapCoordinate(ownSample.latitude, ownSample.longitude),
          friend.coordinate,
        ],
        padding: 90,
      );
    } else {
      await _mapController?.setCamera(
        MapCameraState(center: friend.coordinate, zoom: 15.2),
      );
    }
    if (!mounted) return;

    final reaction = await showFriendInteractionSheet(
      context,
      friend: FriendTelemetryData(
        id: friend.id,
        name: friend.name,
        tag: friend.tag,
        initial: friend.initial,
        carModel: friend.carModel,
        isDriving: friend.isDriving,
        speedKmh: friend.speedKmh,
        driveDurationMin: friend.driveDurationMin,
        tripScore: friend.tripScore,
        avatarColor: friend.avatarColor,
      ),
    );

    if (reaction != null && mounted) {
      final size = MediaQuery.of(context).size;
      final startOffset = Offset(size.width / 2, size.height * 0.78);
      final targetOffset = Offset(size.width / 2, size.height * 0.38);

      _reactionsController.trigger(
        type: reaction,
        from: startOffset,
        to: targetOffset,
        friendName: friend.name,
      );
    }
  }

  Future<void> _handleInviteShare() async {
    HapticFeedback.mediumImpact();

    final String token;
    try {
      token = await ref.read(friendServiceProvider).createInviteToken();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E2128),
            behavior: SnackBarBehavior.floating,
            content: Text(
              userFriendlyErrorMessage(error),
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ),
        );
      }
      return;
    }

    final inviteLink = 'https://triprank-46696.web.app/c/$token';
    final shareText =
        'Join me on TripRank and see our drives on the live map: $inviteLink';

    // Copy to clipboard
    await Clipboard.setData(ClipboardData(text: inviteLink));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1E2128),
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Invite link copied to clipboard! Opening share options…',
            style: TextStyle(color: Colors.white, fontSize: 13),
          ),
          duration: Duration(seconds: 2),
        ),
      );
    }

    try {
      await Share.share(shareText, subject: 'Join my TripRank Driving Crew');
    } catch (_) {}
  }

  void _showAddFriendDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _AddFriendSheet(
        onAdd: (query) async {
          final service = ref.read(friendServiceProvider);
          final matches = await service.search(query);
          if (matches.isEmpty) {
            throw StateError('No available driver found with that username.');
          }
          final friend = matches.first;
          await service.sendRequest(friend.uid);
          return friend.displayName;
        },
        onRedeemInvite: (token) async {
          await ref.read(friendServiceProvider).redeemInviteToken(token);
        },
        onShareInvite: _handleInviteShare,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ownLocationState = ref.watch(socialLocationProvider);
    final ownLocation = ownLocationState.valueOrNull;
    final ownSample = ownLocation?.sample;
    final ownCoordinate = ownSample == null
        ? null
        : MapCoordinate(ownSample.latitude, ownSample.longitude);
    final friendsState = ref.watch(friendsProvider);
    // Real GPS renders through Mapbox's native location puck — same
    // mechanism as the Active Drive dashboard — so it pans/rotates in
    // lockstep with the map instead of lagging behind a Flutter overlay
    // reprojected after each camera move. The developer mock-location tool
    // can't drive the native puck (it only reflects true device GPS), so
    // mock mode keeps the Flutter overlay marker as a fallback.
    final useNativeOwnPuck = ownSample != null && !ownSample.isMock;
    final ownMarker = useNativeOwnPuck
        ? null
        : buildOwnLocationMarker(
            location: ownLocation,
            avatarId: _avatarId,
            fallbackHeading: _deviceHeading.value,
            headingListenable: _deviceHeading,
          );
    final requestsState = ref.watch(incomingFriendRequestsProvider);
    final presenceState = ref.watch(friendPresenceProvider);
    final friendProfiles = friendsState.valueOrNull ?? const <FriendProfile>[];
    final incomingRequests =
        requestsState.valueOrNull ?? const <FriendProfile>[];
    final presences = presenceState.valueOrNull ?? const <FriendPresence>[];
    final activeGroup = ref.watch(activeDriveTogetherSessionProvider);
    final groupParticipants =
        activeGroup?.session.status == DriveTogetherStatus.active
        ? ref
                  .watch(
                    driveTogetherParticipantsProvider(activeGroup!.session.id),
                  )
                  .valueOrNull ??
              const <DriveTogetherParticipant>[]
        : null;
    final visiblePresences = groupParticipants == null
        ? presences
        : filterDriveTogetherPresence(
            presence: presences,
            participants: groupParticipants,
          );
    final presenceByUid = {
      for (final presence in visiblePresences) presence.uid: presence,
    };
    final activeFriends = friendProfiles
        .where((friend) => presenceByUid.containsKey(friend.uid))
        .map(
          (friend) =>
              _FriendLivePin.fromPresence(friend, presenceByUid[friend.uid]!),
        )
        .toList(growable: false);
    final parkedFriends = friendProfiles
        .where((friend) => !presenceByUid.containsKey(friend.uid))
        .map(
          (friend) => _FriendLivePin.fromProfile(
            friend,
            ownCoordinate ?? const MapCoordinate(0, 0),
          ),
        )
        .toList(growable: false);
    final showEmptyState = friendProfiles.isEmpty;
    final friendsAreLoading = friendsState.isLoading || presenceState.isLoading;
    final friendsError = friendsState.error ?? presenceState.error;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── 1. Fullscreen Automotive Dark Map Canvas ──
          Positioned.fill(
            child: TripMapView(
              initialCenter: ownCoordinate,
              initialZoom: 14.2,
              cameraMode: MapCameraMode.free,
              customMarkers: [
                ?ownMarker,
                for (final friend in activeFriends)
                  MapCustomMarker(
                    id: friend.id,
                    coordinate: friend.coordinate,
                    width: 120,
                    height: 48,
                    child: _MapFriendPin(
                      friend: friend,
                      onTap: () => _centerOnFriend(friend),
                    ),
                  ),
              ],
              // Real GPS uses the native location puck (see useNativeOwnPuck
              // above); mock/dev location falls back to the Flutter overlay
              // avatar marker included in customMarkers.
              theme: TripMapTheme.automotiveDark.copyWith(
                showLocationPuck: useNativeOwnPuck,
              ),
              useNativeLocationPuck: useNativeOwnPuck,
              onMapReady: _handleMapReady,
            ),
          ),

          if (ownLocation != null &&
              ownLocation.status != SocialLocationStatus.ready &&
              ownLocation.status != SocialLocationStatus.locating)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 66, 16, 0),
                child: _LocationStateBanner(state: ownLocation),
              ),
            ),

          // ── 2. Top Floating Overlays ──
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  // Top-Left Pill: [🚗 TripRank]
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF14161B).withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.4),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('🚗', style: TextStyle(fontSize: 14)),
                        SizedBox(width: 8),
                        Text(
                          'TripRank',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const Spacer(),

                  // Top-Right: Open-Source Cardinal Compass (North / South / East / West)
                  ValueListenableBuilder<double>(
                    valueListenable: _deviceHeading,
                    builder: (context, heading, child) => _MapCompassWidget(
                      bearing: heading,
                      onTap: _alignMapToHeading,
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Top-Right: Ghost Mode — privacy-critical, so it lives
                  // here in addition to Profile > Privacy rather than only
                  // being reachable through a settings menu.
                  _GhostModeMapButton(
                    enabled: ref.watch(ghostModeProvider),
                    onTap: _toggleGhostMode,
                  ),

                  const SizedBox(width: 10),

                  // Top-Right: Map Style / Layers Button
                  _CircleFloatingButton(
                    icon: Icons.layers_rounded,
                    onTap: _openMapStyleSheet,
                  ),

                  const SizedBox(width: 10),

                  // Top-Right: Recenter GPS Button
                  _CircleFloatingButton(
                    icon: Icons.navigation_rounded,
                    onTap: _recenterMap,
                  ),
                ],
              ),
            ),
          ),

          // ── 5. Floating Draggable Bottom Sheet (Wheelz Layout) ──
          NotificationListener<DraggableScrollableNotification>(
            onNotification: (notification) => true,
            child: DraggableScrollableSheet(
              controller: _sheetController,
              initialChildSize: 0.54,
              minChildSize: 0.16,
              maxChildSize: 0.88,
              snap: true,
              snapSizes: const [0.16, 0.54, 0.88],
              builder: (context, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF111317), // Deep Wheelz dark sheet
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(32),
                    ),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.7),
                        blurRadius: 25,
                        offset: const Offset(0, -6),
                      ),
                    ],
                  ),
                  child: SingleChildScrollView(
                    controller: scrollController,
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(22, 10, 22, 34),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Drag Handle
                        Center(
                          child: Container(
                            width: 38,
                            height: 4.5,
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),

                        // Header Row: Friends (+)  (Spacer)  🔍  (Avatar)
                        Row(
                          children: [
                            const Text(
                              'Friends',
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.5,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),

                            // Inline Gray (+) Button
                            GestureDetector(
                              onTap: _showAddFriendDialog,
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF242730),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    width: 0.8,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.add_rounded,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                            ),

                            const Spacer(),

                            // Search Button
                            GestureDetector(
                              onTap: _showAddFriendDialog,
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF1A1D24),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.search_rounded,
                                  color: Colors.white70,
                                  size: 19,
                                ),
                              ),
                            ),

                            const SizedBox(width: 10),

                            // User Avatar with Badge (opens Map Identity sheet)
                            GestureDetector(
                              onTap: _openMapIdentitySheet,
                              child: Tooltip(
                                message: 'Customize Pin ($_displayName)',
                                child: Stack(
                                  children: [
                                    _buildUserHeaderAvatar(),
                                    Positioned(
                                      top: 0,
                                      right: 0,
                                      child: Container(
                                        width: 13,
                                        height: 13,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF242730),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: const Color(0xFF111317),
                                            width: 2,
                                          ),
                                        ),
                                        child: const Center(
                                          child: Icon(
                                            Icons.edit_rounded,
                                            size: 7,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),

                        if (requestsState.hasError) ...[
                          _buildFriendsDataState(
                            message: 'Couldn\'t load friend requests.',
                            onRetry: () =>
                                ref.invalidate(incomingFriendRequestsProvider),
                          ),
                          const SizedBox(height: 20),
                        ] else if (requestsState.isLoading) ...[
                          _buildFriendsDataState(
                            message: 'Loading friend requests…',
                            isLoading: true,
                          ),
                          const SizedBox(height: 20),
                        ] else if (incomingRequests.isNotEmpty) ...[
                          _buildIncomingRequests(incomingRequests),
                          const SizedBox(height: 20),
                        ],

                        DriveTogetherPanel(friends: friendProfiles),
                        const SizedBox(height: 20),

                        // ── Content: Empty State vs Friends List ──
                        if (friendsError != null) ...[
                          _buildFriendsDataState(
                            message: 'Couldn\'t load friends. Tap to retry.',
                            onRetry: () {
                              ref.invalidate(friendsProvider);
                              ref.invalidate(friendPresenceProvider);
                            },
                          ),
                        ] else if (friendsAreLoading) ...[
                          _buildFriendsDataState(
                            message: 'Loading friends…',
                            isLoading: true,
                          ),
                        ] else if (showEmptyState) ...[
                          _buildEmptyWheelzState(),
                        ] else ...[
                          _buildActiveFriendsList(activeFriends, parkedFriends),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // ── 6. Live Social Reactions & Throwable Splat Overlay ──
          Positioned.fill(
            child: MapReactionsOverlay(controller: _reactionsController),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendsDataState({
    required String message,
    bool isLoading = false,
    VoidCallback? onRetry,
  }) {
    final content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading) ...[
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: Colors.white70,
            ),
          ),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.62),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
    return Semantics(
      button: onRetry != null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onRetry,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: content,
        ),
      ),
    );
  }

  Widget _buildIncomingRequests(List<FriendProfile> requests) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          requests.length == 1
              ? 'FRIEND REQUEST'
              : '${requests.length} FRIEND REQUESTS',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.6,
          ),
        ),
        const SizedBox(height: 10),
        for (final request in requests) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF181B22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Row(
              children: [
                AvatarImage(avatarId: request.avatarId, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    request.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _respondToRequest(request, accept: false),
                  child: const Text('Decline'),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  onPressed: () => _respondToRequest(request, accept: true),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Accept'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Future<void> _respondToRequest(
    FriendProfile request, {
    required bool accept,
  }) async {
    final requestId = request.requestId;
    if (requestId == null) return;
    try {
      await ref.read(friendServiceProvider).respond(requestId, accept: accept);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF1E2128),
          behavior: SnackBarBehavior.floating,
          content: Text(
            accept
                ? '${request.displayName} is now your friend.'
                : 'Friend request declined.',
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF351B1B),
          behavior: SnackBarBehavior.floating,
          content: Text(
            userFriendlyErrorMessage(error),
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      );
    }
  }

  Widget _buildUserHeaderAvatar() {
    final pinType = _pinIdentity['pinType'] ?? 'avatar';

    if (pinType == 'avatar') {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF333842), width: 1.5),
        ),
        child: AvatarImage(avatarId: _avatarId, size: 38),
      );
    } else if (pinType == 'emoji') {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF1E222B),
          border: Border.all(color: const Color(0xFF333842), width: 1.5),
        ),
        child: Center(
          child: Text(
            _pinIdentity['pinEmoji'] ?? '😎',
            style: const TextStyle(fontSize: 18),
          ),
        ),
      );
    }

    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFF2A2E38), Color(0xFF1E2128)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Center(
        child: Text(
          _initial,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }

  // ── Wheelz Empty State Widget ──────────────────────────────────────────────
  Widget _buildEmptyWheelzState() {
    return Column(
      children: [
        const SizedBox(height: 16),

        // Centered Two-Person Icon
        Center(
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: const Color(0xFF181B22),
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.08),
                width: 1,
              ),
            ),
            child: const Center(
              child: Icon(
                Icons.people_alt_rounded,
                size: 38,
                color: Color(
                  0xFF5A6275,
                ), // Soft muted blue-gray from screenshot
              ),
            ),
          ),
        ),

        const SizedBox(height: 20),

        // Title: Friends will appear here
        const Text(
          'Friends will appear here',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.white,
            letterSpacing: -0.3,
          ),
        ),

        const SizedBox(height: 8),

        // Subtitle: Invite friends to see their drives and stats...
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            'Invite friends to see their drives and stats, and keep up with live activity.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: Colors.white.withValues(alpha: 0.55),
              height: 1.45,
            ),
          ),
        ),

        const SizedBox(height: 26),

        // Primary Sleek Graphite Gray Pill CTA: Invite friends 🔗
        GestureDetector(
          onTap: _handleInviteShare,
          child: Container(
            width: double.infinity,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFF242730), // Sleek graphite/gray app theme
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Invite friends',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                  SizedBox(width: 8),
                  Text('🔗', style: TextStyle(fontSize: 14)),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),
      ],
    );
  }

  // ── Active Friends List Widget ─────────────────────────────────────────────
  Widget _buildActiveFriendsList(
    List<_FriendLivePin> activeFriends,
    List<_FriendLivePin> parkedFriends,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Driving Now Section Header
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF4ADE80),
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'DRIVING NOW',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.8,
                color: Color(0xFF4ADE80),
              ),
            ),
            const Spacer(),
            Text(
              '${activeFriends.length} on road',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        for (final friend in activeFriends) ...[
          _ActiveFriendCard(
            friend: friend,
            // Driving-now friends have a live position, so tapping them
            // shows them on the map (same as tapping their pin) instead of
            // jumping straight to a static profile page. Full profile is
            // still one tap away via "View Profile" in the sheet this opens.
            onTap: () => _centerOnFriend(friend),
          ),
          const SizedBox(height: 10),
        ],

        const SizedBox(height: 18),

        // Parked Friends Section Header
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.3),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'ALL FRIENDS',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.8,
                color: Colors.white.withValues(alpha: 0.5),
              ),
            ),
            const Spacer(),
            Text(
              '${parkedFriends.length} parked',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        for (final friend in parkedFriends) ...[
          _ParkedFriendCard(
            friend: friend,
            onTap: () {
              context.push(
                '${AppRoutes.friendProfile}/${friend.id}',
                extra: friend.profile,
              );
            },
          ),
          const SizedBox(height: 10),
        ],

        const SizedBox(height: 16),

        // Quick Invite Banner
        GestureDetector(
          onTap: _handleInviteShare,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: const Color(0xFF242730),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_add_rounded, size: 16, color: Colors.white70),
                SizedBox(width: 8),
                Text(
                  'Invite a friend',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Active Friend Card
// ─────────────────────────────────────────────────────────────────────────────

class _ActiveFriendCard extends StatelessWidget {
  final _FriendLivePin friend;
  final VoidCallback onTap;
  const _ActiveFriendCard({required this.friend, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF161920),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFF4ADE80).withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            // Avatar with live indicator
            Stack(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF222630),
                    border: Border.all(
                      color: friend.avatarColor.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      friend.initial,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4ADE80),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF161920),
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(width: 14),

            // Friend details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        friend.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        friend.tag,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      // Speed badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF4ADE80,
                          ).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: const Color(
                              0xFF4ADE80,
                            ).withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          '⚡ ${friend.speedKmh} KM/H',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF4ADE80),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${friend.driveDurationMin}m drive · ${friend.carModel}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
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

// ─────────────────────────────────────────────────────────────────────────────
// Parked Friend Card
// ─────────────────────────────────────────────────────────────────────────────

class _ParkedFriendCard extends StatelessWidget {
  final _FriendLivePin friend;
  final VoidCallback? onTap;
  const _ParkedFriendCard({required this.friend, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF161920),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF20232C),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              child: Center(
                child: Text(
                  friend.initial,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        friend.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      if (friend.tag.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          friend.tag,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    friend.carModel.isEmpty
                        ? 'Friend'
                        : 'Parked · ${friend.carModel} · Score ${friend.tripScore}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.45),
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

// ─────────────────────────────────────────────────────────────────────────────
// Map Friend Pin (Speed tag on the map)
// ─────────────────────────────────────────────────────────────────────────────

class _MapFriendPin extends StatelessWidget {
  final _FriendLivePin friend;
  final VoidCallback onTap;

  const _MapFriendPin({required this.friend, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF14161C).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color(0xFF4ADE80).withValues(alpha: 0.7),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4ADE80).withValues(alpha: 0.3),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipOval(
                  child: AvatarImage(
                    avatarId: friend.profile?.avatarId ?? 'img1',
                    size: 16,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  friend.name,
                  style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '· ${friend.speedKmh} km/h',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF4ADE80),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          // Pulsing circle dot
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF4ADE80),
              border: Border.all(color: Colors.black, width: 2),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// User Heading Beacon (Blue pulsing dot + forward flashlight beam)
// ─────────────────────────────────────────────────────────────────────────────
// Floating Circular Action Button
// ─────────────────────────────────────────────────────────────────────────────

class _GhostModeMapButton extends StatelessWidget {
  final bool enabled;
  final VoidCallback onTap;

  const _GhostModeMapButton({required this.enabled, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Unmistakably different when active — this hides your live location
    // from friends, so it shouldn't be possible to leave on by accident.
    const activeColor = Color(0xFFB978FF);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled
              ? activeColor.withValues(alpha: 0.22)
              : const Color(0xFF14161B).withValues(alpha: 0.92),
          border: Border.all(
            color: enabled
                ? activeColor
                : Colors.white.withValues(alpha: 0.12),
            width: enabled ? 1.4 : 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: enabled
                  ? activeColor.withValues(alpha: 0.45)
                  : Colors.black.withValues(alpha: 0.4),
              blurRadius: enabled ? 14 : 10,
              spreadRadius: enabled ? 1 : 0,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Icon(
          enabled ? Icons.gps_off_rounded : Icons.gps_fixed_rounded,
          color: enabled ? activeColor : Colors.white,
          size: 20,
        ),
      ),
    );
  }
}

class _CircleFloatingButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleFloatingButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF14161B).withValues(alpha: 0.92),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Add / Search Friend Modal Sheet
// ─────────────────────────────────────────────────────────────────────────────

class _AddFriendSheet extends StatefulWidget {
  final Future<String> Function(String query) onAdd;
  final Future<void> Function(String token) onRedeemInvite;
  final VoidCallback onShareInvite;

  const _AddFriendSheet({
    required this.onAdd,
    required this.onRedeemInvite,
    required this.onShareInvite,
  });

  @override
  State<_AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<_AddFriendSheet> {
  final _controller = TextEditingController();
  bool _isSending = false;
  String? _error;

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final value = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (tripRankInviteTokenFromText(value) == null) {
      setState(
        () =>
            _error = 'Your clipboard does not contain a TripRank invite link.',
      );
      return;
    }
    _controller.text = value;
    _controller.selection = TextSelection.collapsed(offset: value.length);
    setState(() => _error = null);
  }

  Future<void> _sendRequest() async {
    final query = _controller.text.trim();
    final inviteToken = tripRankInviteTokenFromText(query);
    if (_isSending) return;
    if (inviteToken == null && query.length < 4) {
      setState(() => _error = 'Enter at least 4 username characters.');
      return;
    }
    setState(() {
      _isSending = true;
      _error = null;
    });
    try {
      final String successMessage;
      if (inviteToken != null) {
        await widget.onRedeemInvite(inviteToken);
        successMessage = 'You are now connected on TripRank.';
      } else {
        final name = await widget.onAdd(query);
        successMessage = 'Friend request sent to $name';
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF1E2128),
          behavior: SnackBarBehavior.floating,
          content: Text(
            successMessage,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = userFriendlyErrorMessage(error);
      setState(() {
        _isSending = false;
        _error = message;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        18,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFF14161C),
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        border: Border(top: BorderSide(color: Color(0xFF282C38))),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 38,
              height: 4.5,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Add Friends',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Search by username or paste a TripRank invite link.',
            style: TextStyle(
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: const Color(0xFF1C2028),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: TextField(
              controller: _controller,
              enabled: !_isSending,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _sendRequest(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Username or invite link',
                hintStyle: const TextStyle(
                  color: Color(0xFF5A6275),
                  fontSize: 13,
                ),
                border: InputBorder.none,
                icon: const Icon(
                  Icons.search_rounded,
                  color: Color(0xFF5A6275),
                  size: 20,
                ),
                suffixIcon: IconButton(
                  tooltip: 'Paste invite link',
                  onPressed: _isSending ? null : _pasteFromClipboard,
                  icon: const Icon(
                    Icons.content_paste_rounded,
                    color: Color(0xFFB7BBC6),
                    size: 19,
                  ),
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _isSending ? null : _sendRequest,
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: _isSending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Text(
                              'Connect',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Colors.black,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onShareInvite();
                },
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF242730),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      'Share Link 🔗',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Model
// ─────────────────────────────────────────────────────────────────────────────

class _OwnLocationPin extends StatelessWidget {
  final String avatarId;
  final double heading;
  final ValueListenable<double>? headingListenable;

  const _OwnLocationPin({
    required this.avatarId,
    required this.heading,
    this.headingListenable,
  });

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        // The arrow tracks the live device compass directly via its own
        // listenable so it stays in sync while the phone turns in place —
        // GPS course-over-ground (the `heading` fallback) only updates while
        // actually moving and goes stale on in-place rotation.
        headingListenable == null
            ? _OwnLocationHeadingArrow(heading: heading)
            : ValueListenableBuilder<double>(
                valueListenable: headingListenable!,
                builder: (context, liveHeading, _) =>
                    _OwnLocationHeadingArrow(heading: liveHeading),
              ),
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF14161A),
            border: Border.all(color: Colors.white, width: 1.25),
            boxShadow: const [
              BoxShadow(
                color: Color(0x4D000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(2.5),
          child: AvatarImage(avatarId: avatarId, size: 29),
        ),
      ],
    ),
  );
}

class _OwnLocationHeadingArrow extends StatelessWidget {
  final double heading;

  const _OwnLocationHeadingArrow({required this.heading});

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: heading * math.pi / 180,
    child: const Align(
      alignment: Alignment.topCenter,
      child: Icon(
        Icons.navigation_rounded,
        color: Color(0xFF2F9BFF),
        size: 20,
        shadows: [Shadow(color: Color(0x80000000), blurRadius: 3)],
      ),
    ),
  );
}

class _LocationStateBanner extends ConsumerWidget {
  final SocialLocationState state;

  const _LocationStateBanner({required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Align(
    alignment: Alignment.topCenter,
    child: Material(
      color: const Color(0xEE1B1D22),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          if (state.status == SocialLocationStatus.serviceDisabled) {
            await Geolocator.openLocationSettings();
          } else {
            await Geolocator.openAppSettings();
          }
          // The watch() stream now retries on its own, but don't make the
          // user wait out the retry delay after they've just fixed the
          // setting — force an immediate re-check.
          ref.invalidate(socialLocationProvider);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.location_off_rounded,
                color: Colors.white70,
                size: 17,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  state.message ?? 'Location unavailable. Tap to fix.',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _FriendLivePin {
  final String id;
  final String name;
  final String tag;
  final String initial;
  final String carModel;
  final MapCoordinate coordinate;
  final bool isDriving;
  final int speedKmh;
  final int driveDurationMin;
  final int tripScore;
  final Color avatarColor;
  final FriendProfile? profile;

  const _FriendLivePin({
    required this.id,
    required this.name,
    required this.tag,
    required this.initial,
    required this.carModel,
    required this.coordinate,
    required this.isDriving,
    required this.speedKmh,
    required this.driveDurationMin,
    required this.tripScore,
    required this.avatarColor,
    this.profile,
  });

  factory _FriendLivePin.fromProfile(
    FriendProfile profile,
    MapCoordinate fallbackCoordinate,
  ) {
    final name = profile.displayName.trim().isEmpty
        ? 'Driver'
        : profile.displayName.trim();
    return _FriendLivePin(
      id: profile.uid,
      name: name,
      tag: '',
      initial: name.substring(0, 1).toUpperCase(),
      carModel: '',
      coordinate: fallbackCoordinate,
      isDriving: false,
      speedKmh: 0,
      driveDurationMin: 0,
      tripScore: 0,
      avatarColor: const Color(0xFF242730),
      profile: profile,
    );
  }

  factory _FriendLivePin.fromPresence(
    FriendProfile profile,
    FriendPresence presence,
  ) {
    final name = profile.displayName.trim().isEmpty
        ? 'Driver'
        : profile.displayName.trim();
    return _FriendLivePin(
      id: profile.uid,
      name: name,
      tag: '',
      initial: name.substring(0, 1).toUpperCase(),
      carModel: '',
      coordinate: MapCoordinate(presence.latitude, presence.longitude),
      isDriving: true,
      speedKmh: presence.speedKmh.round(),
      driveDurationMin: 0,
      tripScore: 0,
      avatarColor: const Color(0xFF242730),
      profile: profile,
    );
  }

  _FriendLivePin copyWith({
    String? id,
    String? name,
    String? tag,
    String? initial,
    String? carModel,
    MapCoordinate? coordinate,
    bool? isDriving,
    int? speedKmh,
    int? driveDurationMin,
    int? tripScore,
    Color? avatarColor,
    FriendProfile? profile,
  }) {
    return _FriendLivePin(
      id: id ?? this.id,
      name: name ?? this.name,
      tag: tag ?? this.tag,
      initial: initial ?? this.initial,
      carModel: carModel ?? this.carModel,
      coordinate: coordinate ?? this.coordinate,
      isDriving: isDriving ?? this.isDriving,
      speedKmh: speedKmh ?? this.speedKmh,
      driveDurationMin: driveDurationMin ?? this.driveDurationMin,
      tripScore: tripScore ?? this.tripScore,
      avatarColor: avatarColor ?? this.avatarColor,
      profile: profile ?? this.profile,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Open-Source Cardinal Compass Widget (North / South / East / West Rose)
// ─────────────────────────────────────────────────────────────────────────────

class _MapCompassWidget extends StatelessWidget {
  final double bearing;
  final VoidCallback onTap;

  const _MapCompassWidget({required this.bearing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: const Color(0xFF14161B).withValues(alpha: 0.92),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Center(
          child: Transform.rotate(
            angle: -bearing * (math.pi / 180.0),
            child: const SizedBox(
              width: 32,
              height: 32,
              child: CustomPaint(painter: _CompassRosePainter()),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassRosePainter extends CustomPainter {
  const _CompassRosePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2.0;
    final cy = size.height / 2.0;

    // Draw Cardinal points: N, S, E, W
    _drawText(
      canvas,
      'N',
      Offset(cx, 1.0),
      const Color(0xFFFF3B30),
      7.5,
      FontWeight.w900,
    );
    _drawText(
      canvas,
      'S',
      Offset(cx, size.height - 7.5),
      const Color(0xFF8E8E93),
      6.5,
      FontWeight.w700,
    );
    _drawText(
      canvas,
      'E',
      Offset(size.width - 5.5, cy),
      const Color(0xFF8E8E93),
      6.5,
      FontWeight.w700,
    );
    _drawText(
      canvas,
      'W',
      Offset(5.5, cy),
      const Color(0xFF8E8E93),
      6.5,
      FontWeight.w700,
    );

    // North Needle (Vibrant Red Arrow)
    final northPath = Path()
      ..moveTo(cx - 2.5, cy)
      ..lineTo(cx, cy - 8.0)
      ..lineTo(cx + 2.5, cy)
      ..close();
    final northPaint = Paint()
      ..color = const Color(0xFFFF3B30)
      ..style = PaintingStyle.fill;
    canvas.drawPath(northPath, northPaint);

    // South Needle (Slate White Arrow)
    final southPath = Path()
      ..moveTo(cx - 2.5, cy)
      ..lineTo(cx, cy + 8.0)
      ..lineTo(cx + 2.5, cy)
      ..close();
    final southPaint = Paint()
      ..color = const Color(0xFFA0A5B5)
      ..style = PaintingStyle.fill;
    canvas.drawPath(southPath, southPaint);

    // Center Pivot Dot
    final pivotPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), 1.5, pivotPaint);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset center,
    Color color,
    double fontSize,
    FontWeight fontWeight,
  ) {
    final textSpan = TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: fontWeight,
        height: 1.0,
      ),
    );
    final tp = TextPainter(
      text: textSpan,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(center.dx - (tp.width / 2.0), center.dy - (tp.height / 2.0)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

enum _FriendsMapStyle {
  dark(
    label: 'Dark',
    description: 'Clean streets with less visual noise',
    icon: Icons.dark_mode_rounded,
    uri: 'mapbox://styles/mapbox/dark-v11',
  ),
  tripRank(
    label: 'TripRank 3D',
    description: 'Your custom detailed city style',
    icon: Icons.location_city_rounded,
    uri: 'mapbox://styles/10xeon/cmv30fho5001i01sb98wmbx0s',
  ),
  satellite(
    label: 'Satellite',
    description: 'Aerial imagery with street labels',
    icon: Icons.satellite_alt_rounded,
    uri: 'mapbox://styles/mapbox/satellite-streets-v12',
  );

  final String label;
  final String description;
  final IconData icon;
  final String uri;

  const _FriendsMapStyle({
    required this.label,
    required this.description,
    required this.icon,
    required this.uri,
  });
}

class _MapStyleSheet extends StatelessWidget {
  final _FriendsMapStyle selected;

  const _MapStyleSheet({required this.selected});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.all(10),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: const Color(0xFF171719),
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Map style',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose how your map looks.',
              style: TextStyle(color: Color(0xFF8E8E93), fontSize: 14),
            ),
            const SizedBox(height: 18),
            for (final style in _FriendsMapStyle.values) ...[
              _MapStyleOption(
                style: style,
                isSelected: style == selected,
                onTap: () => Navigator.of(context).pop(style),
              ),
              if (style != _FriendsMapStyle.values.last)
                const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }
}

class _MapStyleOption extends StatelessWidget {
  final _FriendsMapStyle style;
  final bool isSelected;
  final VoidCallback onTap;

  const _MapStyleOption({
    required this.style,
    required this.isSelected,
    required this.onTap,
  });

  String get _previewUrl {
    final stylePath = style.uri.replaceFirst('mapbox://styles/', '');
    final token = MapConfig.defaults.mapboxAccessToken;
    return 'https://api.mapbox.com/styles/v1/$stylePath/static/'
        '-122.4194,37.7749,13.2,0/240x144@2x?access_token=$token';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF222224),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isSelected ? Colors.white : Colors.white10,
          width: isSelected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 104,
                  height: 66,
                  child: Image.network(
                    _previewUrl,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return _MapStylePreviewFallback(style: style);
                    },
                    errorBuilder: (context, error, stackTrace) =>
                        _MapStylePreviewFallback(style: style),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      style.label,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      style.description,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: isSelected ? Colors.white : Colors.white24,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapStylePreviewFallback extends StatelessWidget {
  final _FriendsMapStyle style;

  const _MapStylePreviewFallback({required this.style});

  @override
  Widget build(BuildContext context) {
    final colors = switch (style) {
      _FriendsMapStyle.dark => const [Color(0xFF25282C), Color(0xFF08090A)],
      _FriendsMapStyle.tripRank => const [Color(0xFF233044), Color(0xFF090B10)],
      _FriendsMapStyle.satellite => const [
        Color(0xFF53634C),
        Color(0xFF172119),
      ],
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Center(child: Icon(style.icon, color: Colors.white70, size: 24)),
    );
  }
}

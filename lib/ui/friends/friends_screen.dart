import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_controller.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/friend_interaction_sheet.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/map_identity_sheet.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/map_reactions_overlay.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Friends Screen — Fullscreen Map + Floating Draggable Sheet (Wheelz-style)
// Dark automotive map, heading radar beam, friends live speed pins,
// and high-converting "Invite friends for free pro 🔗" viral loop.
// ─────────────────────────────────────────────────────────────────────────────

class FriendsScreen extends ConsumerStatefulWidget {
  const FriendsScreen({super.key});

  @override
  ConsumerState<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends ConsumerState<FriendsScreen> {
  ITripMapController? _mapController;
  MapCoordinate _userLocation = const MapCoordinate(31.5204, 74.3587); // Lahore default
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

  // Toggle for demonstration: true = empty state (like user screenshot), false = active friends
  bool _showEmptyState = true;

  // Active friend telematics data
  final List<_FriendLivePin> _mockFriends = [
    _FriendLivePin(
      id: 'alex_1',
      name: 'Alex',
      tag: '#7092',
      initial: 'A',
      carModel: 'BMW M340i',
      coordinate: const MapCoordinate(31.5320, 74.3640),
      isDriving: true,
      speedKmh: 74,
      driveDurationMin: 14,
      tripScore: 96,
      avatarColor: const Color(0xFF4ADE80),
    ),
    _FriendLivePin(
      id: 'emma_2',
      name: 'Emma',
      tag: '#3144',
      initial: 'E',
      carModel: 'Audi S4',
      coordinate: const MapCoordinate(31.5080, 74.3410),
      isDriving: true,
      speedKmh: 48,
      driveDurationMin: 8,
      tripScore: 92,
      avatarColor: const Color(0xFF00E5FF),
    ),
    _FriendLivePin(
      id: 'marcus_3',
      name: 'Marcus',
      tag: '#8821',
      initial: 'M',
      carModel: 'Golf R',
      coordinate: const MapCoordinate(31.5150, 74.3720),
      isDriving: false,
      speedKmh: 0,
      driveDurationMin: 0,
      tripScore: 98,
      avatarColor: const Color(0xFFFFB800),
    ),
  ];

  final MapReactionsController _reactionsController = MapReactionsController();

  @override
  void initState() {
    super.initState();
    _fetchUserLocation();
    _loadProfile();
  }

  @override
  void dispose() {
    _reactionsController.dispose();
    super.dispose();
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
        _mapController?.updateLocationPuckIdentity(pinData);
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
      _mapController?.updateLocationPuckIdentity(updated);
      _loadProfile();
    }
  }

  Future<void> _fetchUserLocation() async {
    try {
      final lastPos = await Geolocator.getLastKnownPosition();
      if (lastPos != null && mounted) {
        setState(() {
          _userLocation = MapCoordinate(lastPos.latitude, lastPos.longitude);
          _updateMockFriendsAround(_userLocation);
        });
      }
      final curPos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 4),
        ),
      );
      if (mounted) {
        setState(() {
          _userLocation = MapCoordinate(curPos.latitude, curPos.longitude);
          _updateMockFriendsAround(_userLocation);
        });
        _mapController?.setCamera(MapCameraState(center: _userLocation, zoom: 14.5));
      }
    } catch (_) {}
  }

  void _updateMockFriendsAround(MapCoordinate center) {
    if (_mockFriends.length >= 3) {
      _mockFriends[0] = _mockFriends[0].copyWith(
        coordinate: MapCoordinate(center.latitude + 0.0075, center.longitude + 0.0055),
      );
      _mockFriends[1] = _mockFriends[1].copyWith(
        coordinate: MapCoordinate(center.latitude - 0.0065, center.longitude - 0.0072),
      );
      _mockFriends[2] = _mockFriends[2].copyWith(
        coordinate: MapCoordinate(center.latitude - 0.0105, center.longitude + 0.0088),
      );
    }
  }

  void _recenterMap() {
    HapticFeedback.lightImpact();
    _mapController?.setCamera(MapCameraState(center: _userLocation, zoom: 14.8));
  }

  Future<void> _centerOnFriend(_FriendLivePin friend) async {
    HapticFeedback.selectionClick();
    _mapController?.setCamera(MapCameraState(center: friend.coordinate, zoom: 15.2));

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
    const inviteLink = 'https://triprank.app/c/ahmad';
    final shareText =
        'Join my driving club on TripRank! See when I am on the road, track live speeds, and unlock 1 month of Pro free: $inviteLink';

    // Copy to clipboard
    await Clipboard.setData(const ClipboardData(text: inviteLink));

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
        onAdd: (query) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: const Color(0xFF1E2128),
              behavior: SnackBarBehavior.floating,
              content: Text(
                'Friend request sent to $query',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
        onShareInvite: _handleInviteShare,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeFriends = _mockFriends.where((f) => f.isDriving).toList();
    final parkedFriends = _mockFriends.where((f) => !f.isDriving).toList();

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── 1. Fullscreen Automotive Dark Map Canvas ──
          Positioned.fill(
            child: TripMapView(
              initialCenter: _userLocation,
              initialZoom: 14.2,
              cameraMode: MapCameraMode.free,
              vehicleState: MapVehicleState(
                position: _userLocation,
                bearing: 0,
                speedKmh: 0,
              ),
              customMarkers: [
                if (!_showEmptyState)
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
              theme: TripMapTheme.automotiveDark,
              onMapReady: (controller) {
                _mapController = controller;
                controller.setCamera(MapCameraState(center: _userLocation, zoom: 14.2));
                controller.updateLocationPuckIdentity(_pinIdentity);
              },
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
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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

                  // Top-Right: Map Style / Layers Button
                  _CircleFloatingButton(
                    icon: Icons.layers_rounded,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          backgroundColor: Color(0xFF1E2128),
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            'Automotive Dark Vector Style active',
                            style: TextStyle(color: Colors.white, fontSize: 13),
                          ),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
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
              initialChildSize: 0.54,
              minChildSize: 0.16,
              maxChildSize: 0.88,
              snap: true,
              snapSizes: const [0.16, 0.54, 0.88],
              builder: (context, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF111317), // Deep Wheelz dark sheet
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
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

                        // Header Row: Friends (+)  [Status Chip]  (Spacer)  🔍  (Avatar)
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
                            const SizedBox(width: 8),

                            // Inline Blue (+) Button
                            GestureDetector(
                              onTap: _showAddFriendDialog,
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFF007AFF), // Apple / Wheelz electric blue
                                ),
                                child: const Icon(
                                  Icons.add_rounded,
                                  color: Colors.white,
                                  size: 17,
                                ),
                              ),
                            ),

                            const SizedBox(width: 8),

                            // Live Map Status Mood Chip (Flexible with ellipsis to never overflow)
                            Flexible(
                              child: GestureDetector(
                                onTap: _openMapIdentitySheet,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF181C23),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: const Color(0xFF007AFF).withValues(alpha: 0.35),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _pinIdentity['pinStatus'] ?? 'Cruising 🏎️',
                                          overflow: TextOverflow.ellipsis,
                                          maxLines: 1,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(Icons.edit_rounded, color: Color(0xFF007AFF), size: 10),
                                    ],
                                  ),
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
                                          color: const Color(0xFF007AFF),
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

                        // ── Content: Empty State vs Friends List ──
                        if (_showEmptyState) ...[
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

  Widget _buildUserHeaderAvatar() {
    final pinType = _pinIdentity['pinType'] ?? 'avatar';

    if (pinType == 'avatar') {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: const Color(0xFF007AFF),
            width: 1.5,
          ),
        ),
        child: AvatarImage(
          avatarId: _avatarId,
          size: 38,
        ),
      );
    } else if (pinType == 'emoji') {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF1E222B),
          border: Border.all(
            color: const Color(0xFF007AFF),
            width: 1.5,
          ),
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
          colors: [Color(0xFF007AFF), Color(0xFF0051C6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.15),
        ),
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
                color: Color(0xFF5A6275), // Soft muted blue-gray from screenshot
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

        // Primary Blue Pill CTA: Invite friends for free pro 🔗
        GestureDetector(
          onTap: _handleInviteShare,
          child: Container(
            width: double.infinity,
            height: 52,
            decoration: BoxDecoration(
              color: const Color(0xFF007AFF), // Electric Wheelz blue
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF007AFF).withValues(alpha: 0.35),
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
                    'Invite friends for free pro',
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

        const SizedBox(height: 18),

        // Demo Preview Toggle (lets user test empty vs active friends state)
        Center(
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _showEmptyState = !_showEmptyState);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.swap_horiz_rounded, size: 14, color: Colors.white54),
                  SizedBox(width: 6),
                  Text(
                    'Preview Live Demo Friends',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white60,
                    ),
                  ),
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
            onTap: () => _centerOnFriend(friend),
            onChallenge: () => context.push(AppRoutes.driverBattle),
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
            onChallenge: () => context.push(AppRoutes.driverBattle),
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
              color: const Color(0xFF007AFF).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFF007AFF).withValues(alpha: 0.3),
              ),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_add_rounded, size: 16, color: Color(0xFF007AFF)),
                SizedBox(width: 8),
                Text(
                  'Invite friends for free pro 🔗',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF007AFF),
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 14),

        // Demo Preview Toggle (lets user switch back to empty state test)
        Center(
          child: GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _showEmptyState = !_showEmptyState);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.swap_horiz_rounded, size: 14, color: Colors.white54),
                  SizedBox(width: 6),
                  Text(
                    'Preview Empty Friends State',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.white60,
                    ),
                  ),
                ],
              ),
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
  final VoidCallback onChallenge;

  const _ActiveFriendCard({
    required this.friend,
    required this.onTap,
    required this.onChallenge,
  });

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
                      border: Border.all(color: const Color(0xFF161920), width: 2),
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
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4ADE80).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: const Color(0xFF4ADE80).withValues(alpha: 0.35),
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

            // 1v1 Battle CTA
            GestureDetector(
              onTap: onChallenge,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF222630),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: const Text(
                  '1V1',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                    color: Colors.white,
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

// ─────────────────────────────────────────────────────────────────────────────
// Parked Friend Card
// ─────────────────────────────────────────────────────────────────────────────

class _ParkedFriendCard extends StatelessWidget {
  final _FriendLivePin friend;
  final VoidCallback onChallenge;

  const _ParkedFriendCard({required this.friend, required this.onChallenge});

  @override
  Widget build(BuildContext context) {
    return Container(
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
                const SizedBox(height: 3),
                Text(
                  'Parked · ${friend.carModel} · Score ${friend.tripScore}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.45),
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onChallenge,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF222630),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: const Text(
                '1V1',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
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
                color: friend.avatarColor.withValues(alpha: 0.7),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: friend.avatarColor.withValues(alpha: 0.3),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  friend.name,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    color: friend.avatarColor,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '· ${friend.speedKmh} km/h',
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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
              color: friend.avatarColor,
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
  final ValueChanged<String> onAdd;
  final VoidCallback onShareInvite;

  const _AddFriendSheet({required this.onAdd, required this.onShareInvite});

  @override
  State<_AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<_AddFriendSheet> {
  final _controller = TextEditingController();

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
            'Search by username or share your invite link to unlock free Pro.',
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
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Search @username or driver tag',
                hintStyle: TextStyle(color: Color(0xFF5A6275), fontSize: 13),
                border: InputBorder.none,
                icon: Icon(Icons.search_rounded, color: Color(0xFF5A6275), size: 20),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (_controller.text.trim().isNotEmpty) {
                      widget.onAdd(_controller.text.trim());
                      Navigator.of(context).pop();
                    }
                  },
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Center(
                      child: Text(
                        'Send Request',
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
                    color: const Color(0xFF007AFF),
                    borderRadius: BorderRadius.circular(14),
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
  });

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
    );
  }
}

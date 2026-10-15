import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/driver_battle/viewmodel/driver_battle_viewmodel.dart';
import 'package:trip_pulse_ai/features/driver_battle/viewmodel/live_battle_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/driver_battle/battle_result_screen.dart';
import 'package:trip_pulse_ai/ui/driver_battle/live/live_battle_lobby_screen.dart';
import 'package:trip_pulse_ai/ui/driver_battle/live/matchmaking_cinematic_screen.dart';
import 'package:trip_pulse_ai/ui/driver_battle/widgets/battle_card.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:trip_pulse_ai/ui/widgets/premium_gate.dart';

class DriverBattleScreen extends ConsumerStatefulWidget {
  const DriverBattleScreen({super.key});

  @override
  ConsumerState<DriverBattleScreen> createState() => _DriverBattleScreenState();
}

class _DriverBattleScreenState extends ConsumerState<DriverBattleScreen>
    with SingleTickerProviderStateMixin {
  final _codeController = TextEditingController();
  final _liveCodeController = TextEditingController();
  int _selectedTabIndex = 0; // 0: Async, 1: Live

  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _codeController.dispose();
    _liveCodeController.dispose();
    super.dispose();
  }

  void _showProPaywall() {
    showAppToast(
      context,
      message: 'Unlock Unlimited 1v1 Battles & Challenges with TripRank Pro!',
      icon: Icons.sports_motorsports_rounded,
      iconColor: Colors.white,
    );
    context.push(AppRoutes.premium);
  }

  Future<void> _handleCreateBattle() async {
    final tripRepo = ref.read(tripRepositoryProvider);
    final trips = await tripRepo.getAllTrips(limit: 25);

    if (!mounted) return;

    if (trips.isEmpty) {
      showAppToast(
        context,
        message: 'Record at least 1 trip first to create a battle challenge!',
        icon: Icons.info_outline_rounded,
        iconColor: Colors.white70,
      );
      return;
    }

    _showTripPickerBottomSheet(
      title: 'Select a Trip to Challenge',
      subtitle:
          'Your telemetry from this drive will be matched against your opponent',
      trips: trips,
      onTripSelected: (trip) async {
        Navigator.pop(context);
        final vm = ref.read(driverBattleViewModelProvider.notifier);
        final battle = await vm.createBattle(trip);

        if (!mounted) return;
        final state = ref.read(driverBattleViewModelProvider);

        if (state.requiresProUpgrade) {
          _showProPaywall();
          return;
        }

        if (battle != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => BattleResultScreen(battle: battle),
            ),
          );
        } else if (state.errorMessage != null) {
          showAppToast(
            context,
            message: state.errorMessage!,
            icon: Icons.error_outline_rounded,
            iconColor: Colors.redAccent,
          );
          vm.clearError();
        }
      },
    );
  }

  Future<void> _handleJoinBattle() async {
    final tripRepo = ref.read(tripRepositoryProvider);
    final trips = await tripRepo.getAllTrips(limit: 25);

    if (!mounted) return;

    if (trips.isEmpty) {
      showAppToast(
        context,
        message: 'Record at least 1 trip first before joining a battle!',
        icon: Icons.info_outline_rounded,
        iconColor: Colors.white70,
      );
      return;
    }

    _codeController.clear();

    showDialog(
      context: context,
      builder: (ctx) => _buildCodeInputDialog(
        ctx: ctx,
        title: 'Enter Battle Code',
        subtitle: 'Enter the 6-digit room code shared by your friend:',
        hint: 'TRIP88',
        controller: _codeController,
        icon: Icons.sports_motorsports_rounded,
        onConfirm: (code) {
          Navigator.pop(ctx);
          _showTripPickerBottomSheet(
            title: 'Select Your Trip for Battle',
            subtitle: 'Choose the trip you want to pit against Room Code $code',
            trips: trips,
            onTripSelected: (trip) async {
              Navigator.pop(context);
              final vm = ref.read(driverBattleViewModelProvider.notifier);
              final battle = await vm.joinBattle(code: code, trip: trip);

              if (!mounted) return;
              final state = ref.read(driverBattleViewModelProvider);

              if (battle != null) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => BattleResultScreen(battle: battle),
                  ),
                );
              } else if (state.errorMessage != null) {
                showAppToast(
                  context,
                  message: state.errorMessage!,
                  icon: Icons.error_outline_rounded,
                  iconColor: Colors.redAccent,
                );
                vm.clearError();
              }
            },
          );
        },
      ),
    );
  }

  // ── Live Sprint Handlers ──
  void _handleCreateLiveRoom() {
    bool isPrivateRoom = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0E0E14),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A24),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF2A2A38)),
                    ),
                    child: const Icon(
                      Icons.speed_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select Sprint Target',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Synchronized 3-2-1 countdown on 4G/5G',
                          style: TextStyle(color: Colors.white54, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── Private Room Toggle Switch ──
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF14141E),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isPrivateRoom
                        ? const Color(0xFF00F5D4).withValues(alpha: 0.4)
                        : const Color(0xFF222230),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isPrivateRoom ? Icons.lock_rounded : Icons.public_rounded,
                      color: isPrivateRoom
                          ? const Color(0xFF00F5D4)
                          : Colors.white70,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isPrivateRoom
                                ? 'Private Room (Code Only)'
                                : 'Public Matchmaking',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            isPrivateRoom
                                ? 'No bots, no strangers. Only friends with code can join'
                                : 'Auto-match with online drivers',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch.adaptive(
                      value: isPrivateRoom,
                      activeTrackColor: const Color(0xFF00F5D4),
                      onChanged: (val) {
                        setModalState(() => isPrivateRoom = val);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              _buildDistanceOption(
                title: '400 Meters (1/4 Mile Drag)',
                subtitle: 'Short acceleration sprint • 0 to 400m delta',
                icon: Icons.flash_on_rounded,
                tag: 'DRAG RACE',
                onTap: () => _launchLiveRoom(400, isPrivate: isPrivateRoom),
              ),
              const SizedBox(height: 8),
              _buildDistanceOption(
                title: '1,000 Meters (1 KM Sprint)',
                subtitle: 'Standard track sprint test • Full telemetry match',
                icon: Icons.sports_score_rounded,
                tag: '1 KM SPRINT',
                onTap: () => _launchLiveRoom(1000, isPrivate: isPrivateRoom),
              ),
              const SizedBox(height: 8),
              _buildDistanceOption(
                title: 'Open Convoy Cruise',
                subtitle: 'Real-time delta tracking without a distance limit',
                icon: Icons.alt_route_rounded,
                tag: 'UNLIMITED',
                onTap: () => _launchLiveRoom(0, isPrivate: isPrivateRoom),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _launchLiveRoom(
    double distanceMeters, {
    bool isPrivate = false,
  }) async {
    Navigator.pop(context);

    if (isPrivate) {
      final vm = ref.read(liveBattleViewModelProvider.notifier);
      final session = await vm.createLiveRoom(
        targetDistanceMeters: distanceMeters,
        isPrivate: true,
      );

      if (!mounted) return;
      if (session != null) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LiveBattleLobbyScreen()),
        );
      } else {
        final state = ref.read(liveBattleViewModelProvider);
        if (state.errorMessage != null) {
          showAppToast(
            context,
            message: state.errorMessage!,
            icon: Icons.error_outline_rounded,
            iconColor: Colors.redAccent,
          );
          vm.clearError();
        }
      }
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              MatchmakingCinematicScreen(targetDistanceMeters: distanceMeters),
        ),
      );
    }
  }

  void _handleJoinLiveRoom() {
    _liveCodeController.clear();
    showDialog(
      context: context,
      builder: (ctx) => _buildCodeInputDialog(
        ctx: ctx,
        title: 'Join Live Sprint',
        subtitle: 'Enter the live room code to synchronize in real-time:',
        hint: 'LIVE99',
        controller: _liveCodeController,
        icon: Icons.sensors_rounded,
        onConfirm: (code) async {
          Navigator.pop(ctx);
          final vm = ref.read(liveBattleViewModelProvider.notifier);
          final session = await vm.joinLiveRoom(code);

          if (!mounted) return;
          if (session != null) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LiveBattleLobbyScreen()),
            );
          } else {
            final state = ref.read(liveBattleViewModelProvider);
            if (state.errorMessage != null) {
              showAppToast(
                context,
                message: state.errorMessage!,
                icon: Icons.error_outline_rounded,
                iconColor: Colors.redAccent,
              );
              vm.clearError();
            }
          }
        },
      ),
    );
  }

  Widget _buildCodeInputDialog({
    required BuildContext ctx,
    required String title,
    required String subtitle,
    required String hint,
    required TextEditingController controller,
    required IconData icon,
    required ValueChanged<String> onConfirm,
  }) {
    return Dialog(
      backgroundColor: const Color(0xFF121218),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF242434), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1C1C26),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF2E2E40)),
                  ),
                  child: Icon(icon, color: Colors.white, size: 17),
                ),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              subtitle,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 12,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 16),

            // Code Input Box (compact, clean, sleek)
            Container(
              height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFF08080C),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF242434)),
              ),
              child: Center(
                child: TextField(
                  controller: controller,
                  autofocus: true,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 6,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 4.0,
                  ),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    counterText: '',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    hintText: hint,
                    hintStyle: const TextStyle(
                      color: Colors.white24,
                      fontSize: 16,
                      letterSpacing: 4.0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Paste button
            Center(
              child: InkWell(
                onTap: () async {
                  final data = await Clipboard.getData('text/plain');
                  if (data?.text != null) {
                    controller.text = data!.text!.trim().toUpperCase();
                  }
                },
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.content_paste_rounded,
                        size: 12,
                        color: Colors.white54,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Paste from clipboard',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Actions Row
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white54,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    final code = controller.text.trim().toUpperCase();
                    if (code.length < 4) return;
                    onConfirm(code);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 0,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Continue',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 14),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDistanceOption({
    required String title,
    required String subtitle,
    required IconData icon,
    required String tag,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF14141E),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF222230)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1C1C28),
                    border: Border.all(color: const Color(0xFF2C2C3E)),
                  ),
                  child: Icon(icon, color: Colors.white, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF20202E),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: const Color(0xFF303044),
                              ),
                            ),
                            child: Text(
                              tag,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Colors.white24,
                  size: 12,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTripPickerBottomSheet({
    required String title,
    required String subtitle,
    required List<Trip> trips,
    required ValueChanged<Trip> onTripSelected,
  }) {
    final unit = ref.read(unitProvider);
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF0E0E14),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(color: Colors.white54, fontSize: 11.5),
            ),
            const SizedBox(height: 14),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: trips.length,
                itemBuilder: (c, idx) {
                  final t = trips[idx];
                  final a = t.analytics;
                  final score = a?.overallScore ?? 75.0;
                  final smoothness = a?.smoothnessScore ?? 80.0;
                  final dist = a?.totalDistanceKm ?? 0.0;
                  final dateStr = DateFormat(
                    'MMM d, h:mm a',
                  ).format(t.startTime);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF14141E),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF222230)),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => onTripSelected(t),
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF1E1E2C),
                                  border: Border.all(
                                    color: const Color(0xFF303044),
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    score.toStringAsFixed(0),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      t.name ?? 'Drive on $dateStr',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 3),
                                    Row(
                                      children: [
                                        Text(
                                          unit.formatDistance(dist),
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Text(
                                          '•',
                                          style: TextStyle(
                                            color: Colors.white24,
                                            fontSize: 10,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Smoothness ${smoothness.toStringAsFixed(0)}%',
                                          style: const TextStyle(
                                            color: Colors.white54,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.arrow_forward_ios_rounded,
                                color: Colors.white24,
                                size: 12,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final battleState = ref.watch(driverBattleViewModelProvider);
    final liveState = ref.watch(liveBattleViewModelProvider);
    final userProfile = ref.watch(userProfileServiceProvider);
    final premium = ref.watch(premiumServiceProvider);
    final currentUid = userProfile.currentUserId ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFF08080C),
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                // ── Top Header ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go(AppRoutes.dashboard);
                          }
                        },
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF101016),
                            border: Border.all(color: const Color(0xFF22222E)),
                          ),
                          child: const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white70,
                            size: 19,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '1V1 MULTIPLAYER',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2.5,
                                color: Colors.white.withValues(alpha: 0.4),
                                height: 1,
                              ),
                            ),
                            const SizedBox(height: 3),
                            const Text(
                              'DRIVER BATTLES',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (premium.isPremium)
                        GestureDetector(
                          onTap: () => context.push(AppRoutes.premium),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1A1A24),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Colors.white24,
                                width: 0.8,
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.star_rounded,
                                  color: Colors.white,
                                  size: 12,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'PRO',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        GestureDetector(
                          onTap: () => context.push(AppRoutes.premium),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF14141E),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFF242436),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  color: Colors.white70,
                                  size: 12,
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'UPGRADE',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // ── Scrollable Body ──
                Expanded(
                  child: PremiumGate(
                    feature: PremiumFeature.driverBattles,
                    child: RefreshIndicator(
                      color: Colors.white,
                      backgroundColor: const Color(0xFF14141E),
                      onRefresh: () async {},
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ── Mode Tab Switcher (Sleek Black & White) ──
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: const Color(0xFF101016),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFF1E1E28),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _selectedTabIndex = 0),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 9,
                                          horizontal: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _selectedTabIndex == 0
                                              ? Colors.white
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                        ),
                                        child: Center(
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.offline_bolt_rounded,
                                                size: 13,
                                                color: _selectedTabIndex == 0
                                                    ? Colors.black
                                                    : Colors.white54,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                'ASYNC MATCH',
                                                style: TextStyle(
                                                  color: _selectedTabIndex == 0
                                                      ? Colors.black
                                                      : Colors.white54,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.3,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _selectedTabIndex = 1),
                                      child: AnimatedContainer(
                                        duration: const Duration(
                                          milliseconds: 200,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 9,
                                          horizontal: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _selectedTabIndex == 1
                                              ? Colors.white
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                        ),
                                        child: Center(
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.sensors_rounded,
                                                size: 13,
                                                color: _selectedTabIndex == 1
                                                    ? Colors.black
                                                    : Colors.white54,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                'LIVE SPRINT',
                                                style: TextStyle(
                                                  color: _selectedTabIndex == 1
                                                      ? Colors.black
                                                      : Colors.white54,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 0.3,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // ── Action Grid ──
                            if (_selectedTabIndex == 0) ...[
                              // Async Actions
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildActionHeroCard(
                                      title: 'CREATE BATTLE',
                                      subtitle: 'Challenge ghost telemetry',
                                      badgeText: 'HOST',
                                      icon: Icons.add_circle_outline_rounded,
                                      isLoading: battleState.isCreating,
                                      onTap: _handleCreateBattle,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _buildActionHeroCard(
                                      title: 'ENTER CODE',
                                      subtitle: 'Pair 6-digit room code',
                                      badgeText: 'JOIN',
                                      icon: Icons.vpn_key_rounded,
                                      isLoading: battleState.isJoining,
                                      onTap: _handleJoinBattle,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 22),

                              // ── Section Title ──
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Row(
                                    children: [
                                      Text(
                                        'RECENT CHALLENGES',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 1.0,
                                        ),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF12121A),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: const Color(0xFF222230),
                                      ),
                                    ),
                                    child: Text(
                                      '${battleState.userBattles.length} matches',
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),

                              // ── Battles List ──
                              if (battleState.userBattles.isEmpty)
                                _buildEmptyBattleState()
                              else
                                ...battleState.userBattles.map((battle) {
                                  return BattleCard(
                                    battle: battle,
                                    currentUid: currentUid,
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => BattleResultScreen(
                                            battle: battle,
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                }),
                            ] else ...[
                              // Live Sprint Actions
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildActionHeroCard(
                                      title: 'START LIVE ROOM',
                                      subtitle: 'Host 3-2-1 sprint lobby',
                                      badgeText: 'HOST',
                                      icon: Icons.sports_score_rounded,
                                      isLoading: liveState.isLoading,
                                      onTap: _handleCreateLiveRoom,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: _buildActionHeroCard(
                                      title: 'JOIN LIVE SPRINT',
                                      subtitle: 'Sync room on 4G/5G data',
                                      badgeText: 'SYNC',
                                      icon: Icons.sensors_rounded,
                                      isLoading: liveState.isLoading,
                                      onTap: _handleJoinLiveRoom,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),

                              // Live Sprint Roadmap Card
                              _buildLiveSprintRoadmapCard(),
                            ],
                            const SizedBox(height: 32),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned.fill(
            child: Container(
              color: Colors.black.withValues(alpha: 0.85),
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F1218),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF1E222D)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFFF5252).withValues(alpha: 0.12),
                          border: Border.all(
                            color: const Color(0xFFFF5252).withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Icon(
                          Icons.sports_motorsports_rounded,
                          color: Color(0xFFFF5252),
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        '1V1 DRIVER BATTLE',
                        style: TextStyle(
                          color: Colors.white38,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.0,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'COMING SOON',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Head-to-head score challenges and real-time sprints are coming in an upcoming TripRank update.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white60,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 22),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go(AppRoutes.dashboard);
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E222D),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          child: const Text(
                            'BACK TO DASHBOARD',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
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
        ],
      ),
    );
  }

  Widget _buildActionHeroCard({
    required String title,
    required String subtitle,
    required String badgeText,
    required IconData icon,
    required bool isLoading,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E1E2A)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isLoading ? null : onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: Colors.white.withValues(alpha: 0.08),
          highlightColor: Colors.white.withValues(alpha: 0.03),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181824),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF28283A)),
                      ),
                      child: isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(icon, color: Colors.white, size: 17),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181822),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: const Color(0xFF282838)),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 8,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 10.5,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyBattleState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1E1E2A)),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF181824),
              border: Border.all(color: const Color(0xFF2C2C3E)),
            ),
            child: const Icon(
              Icons.sports_motorsports_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'No 1v1 Battles Yet',
            style: TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Challenge your friends or car crew to a driving battle! Compare driver score, smoothness %, top speed, and braking in a split-screen match.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 11, height: 1.35),
          ),
          const SizedBox(height: 14),

          // Feature Badges
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              _buildMiniFeaturePill('⚡ Ghost Drive'),
              _buildMiniFeaturePill('🏁 1v1 Delta'),
              _buildMiniFeaturePill('🏆 Trophy Card'),
            ],
          ),

          const SizedBox(height: 18),
          ElevatedButton(
            onPressed: _handleCreateBattle,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
              elevation: 0,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Start First Battle',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                ),
                SizedBox(width: 5),
                Icon(Icons.arrow_forward_rounded, size: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniFeaturePill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: const Color(0xFF161622),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFF262638), width: 0.8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white70,
          fontSize: 9,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildLiveSprintRoadmapCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1E1E2A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.electric_bolt_rounded,
                    color: Colors.white,
                    size: 15,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'HOW LIVE SPRINT WORKS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF181822),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFF282838)),
                ),
                child: const Text(
                  'REAL-TIME GPS',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          _buildRoadmapStep(
            stepNumber: '1',
            title: 'Host Creates Room Code',
            description:
                'Choose target distance (400m drag, 1KM sprint, or unlimited convoy).',
          ),
          const SizedBox(height: 10),
          _buildRoadmapStep(
            stepNumber: '2',
            title: 'Opponent Enters Code in Car',
            description:
                'Synchronizes instantly across 4G/5G mobile connection.',
          ),
          const SizedBox(height: 10),
          _buildRoadmapStep(
            stepNumber: '3',
            title: 'Synchronized 3-2-1 Countdown',
            description:
                'Both drivers tap READY for a simultaneous race start timer.',
          ),
          const SizedBox(height: 10),
          _buildRoadmapStep(
            stepNumber: '4',
            title: 'Live Heads-Up Cockpit HUD',
            description:
                'Real-time distance lead/lag meters, relative speed delta & finish line tracker!',
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildRoadmapStep({
    required String stepNumber,
    required String title,
    required String description,
    bool isLast = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1A1A26),
                border: Border.all(color: const Color(0xFF2C2C3E)),
              ),
              child: Center(
                child: Text(
                  stepNumber,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            if (!isLast)
              Container(
                width: 1.5,
                height: 18,
                margin: const EdgeInsets.symmetric(vertical: 2),
                color: const Color(0xFF20202E),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 1.5),
              Text(
                description,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 10.5,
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

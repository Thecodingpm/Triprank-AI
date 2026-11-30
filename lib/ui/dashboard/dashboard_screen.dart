import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as perm;

import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/live_drive/domain/solo_destination_provider.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/destination_search_sheet.dart';
import 'package:trip_pulse_ai/ui/widgets/prominent_disclosure_dialog.dart';
import 'package:trip_pulse_ai/ui/widgets/ranked_avatar.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'package:trip_pulse_ai/ui/dashboard/first_drive_hero.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Dashboard Screen — TripRank V2 Performance Edition
// Pure black, precise typography, thin arcs, seamless active drive transition
// ─────────────────────────────────────────────────────────────────────────────

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen>
    with WidgetsBindingObserver {
  final GlobalKey _keyStartTrip = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final isPro = ref.read(premiumServiceProvider).isPremium;
      // Hard paywall: re-shown on every cold start until the user actually
      // subscribes/starts a trial — a flag can't mark this "already offered"
      // since dying mid-offer (no purchase made) must not grant free access.
      if (!isPro && mounted) {
        context.push(AppRoutes.premium, extra: {'fromOnboarding': true});
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(accountTripSyncProvider);
      ref.invalidate(dashboardTripsProvider);
      ref.invalidate(driverScoreProvider);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _promptStartTrip() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111318),
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _StartTripChoiceSheet(),
    );
    if (!mounted || choice == null) return;

    if (choice == 'destination') {
      final destination = await DestinationSearchSheet.show(context);
      if (!mounted) return;
      if (destination != null) {
        ref.read(soloDestinationProvider.notifier).state = destination;
      }
    }

    await _handleStartTrip();
  }

  Future<void> _handleStartTrip() async {
    // ── 1. Check location SERVICE is on ──
    final serviceOn = await Geolocator.isLocationServiceEnabled();
    if (!serviceOn) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1A1A1A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Color(0xFF333333)),
            ),
            content: const Row(
              children: [
                Icon(Icons.location_off_rounded, color: Colors.amber, size: 18),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Please turn on your location',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            action: SnackBarAction(
              label: 'ENABLE',
              textColor: Colors.amber,
              onPressed: () async {
                await Geolocator.openLocationSettings();
              },
            ),
          ),
        );
      }
      return;
    }

    // ── 2. Check location PERMISSION ──
    var locPerm = await perm.Permission.location.status;
    if (!locPerm.isGranted) {
      final req = await perm.Permission.locationWhenInUse.request();
      if (req.isGranted) {
        locPerm = perm.PermissionStatus.granted;
      }
    }

    if (!locPerm.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1A1A1A),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Color(0xFF333333)),
            ),
            content: const Row(
              children: [
                Icon(
                  Icons.location_disabled_rounded,
                  color: Colors.amber,
                  size: 18,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Location permission required',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            action: SnackBarAction(
              label: 'SETTINGS',
              textColor: Colors.amber,
              onPressed: () async {
                await perm.openAppSettings();
              },
            ),
          ),
        );
      }
      return;
    }

    // ── 3. All good — show disclosure & start ──
    if (!mounted) return;
    final agreed = await showBackgroundLocationDisclosure(context);
    if (agreed && mounted) {
      ref.read(tripRecordingProvider.notifier).startTrip();
    }
  }

  @override
  Widget build(BuildContext context) {
    final recording = ref.watch(tripRecordingProvider);
    final isDriving = recording.status != RecordingState.idle;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (Widget? currentChild, List<Widget> previousChildren) {
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[...previousChildren, ?currentChild],
        );
      },
      child: isDriving
          ? const SizedBox.expand(
              key: ValueKey('active_drive_view'),
              child: ActiveDriveView(),
            )
          : _DashboardHomeView(
              key: const ValueKey('idle_dashboard_view'),
              keyStartTrip: _keyStartTrip,
              onStartTrip: _promptStartTrip,
              onStartFirstDrive: _handleStartTrip,
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Idle Dashboard View (Normal Home State Before Drive Starts)
// ─────────────────────────────────────────────────────────────────────────────

class _DashboardHomeView extends ConsumerWidget {
  final GlobalKey keyStartTrip;
  final VoidCallback onStartTrip;
  final Future<void> Function() onStartFirstDrive;
  const _DashboardHomeView({
    super.key,
    required this.keyStartTrip,
    required this.onStartTrip,
    required this.onStartFirstDrive,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(tripRepositoryProvider).userId;
    // The stats dashboard is only for accounts that have at least one trip;
    // it must never flash its zeroed-out state. A refresh (app resume,
    // post-sync) keeps its previous value, so whichever screen is showing
    // stays put until the new answer lands instead of flickering.
    final tripsState = ref.watch(dashboardTripsProvider);
    final knownTrips = tripsState.valueOrNull;
    final firstDriveHeader = _Header(
      key: ValueKey(owner),
      onOpenSettings: () => context.push(AppRoutes.profile),
    );
    // First load, or a refresh that has no previous answer yet. While a
    // refresh is in flight we keep showing a spinner rather than briefly
    // claiming "no trips" for an account that does have history.
    if (knownTrips == null || (knownTrips.isEmpty && tripsState.isLoading)) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Column(
          children: [
            SafeArea(bottom: false, child: firstDriveHeader),
            const Expanded(
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white24,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    // Loading failed and we have nothing to show: say so and offer a retry.
    // Falling through to the first-drive hero here would tell a user with
    // history that they have never driven.
    if (tripsState.hasError && knownTrips.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              firstDriveHeader,
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wifi_off_rounded,
                        size: 30,
                        color: Colors.white.withValues(alpha: 0.3),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'COULD NOT LOAD YOUR TRIPS',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2.5,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),
                      const SizedBox(height: 18),
                      GestureDetector(
                        onTap: () => ref.invalidate(dashboardTripsProvider),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'RETRY',
                            style: TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                              letterSpacing: 2,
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
        ),
      );
    }
    // Genuinely no trips: the first-drive screen still lets them start driving.
    if (knownTrips.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: FirstDriveHero(
          header: firstDriveHeader,
          startKey: keyStartTrip,
          // Sliding is the commitment, so it starts the drive directly
          // rather than opening the drive/destination sheet.
          onStartTrip: onStartFirstDrive,
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          child: Column(
            children: [
              _Header(
                key: ValueKey(owner),
                onOpenSettings: () => context.push(AppRoutes.profile),
              ),
              DashboardOverview(
                startKey: keyStartTrip,
                onStartTrip: onStartTrip,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerStatefulWidget {
  final Future<void> Function() onOpenSettings;
  const _Header({super.key, required this.onOpenSettings});

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  String _displayName = '';
  String? _avatarId;
  int _xp = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  // didChangeDependencies intentionally omitted — _loadProfile() runs once
  // in initState. Calling it again here would fire twice on first build and
  // on every inherited-widget change (theme, locale, MediaQuery), causing
  // redundant DB reads and a potential race condition.

  Future<void> _loadProfile() async {
    try {
      final service = ref.read(userProfileServiceProvider);
      final name = await service.getDisplayName();
      final avatarId = await service.getAvatarId();
      final repo = ref.read(tripRepositoryProvider);
      final stats = await repo.getUserStats();
      final xp = stats['xp'] as int? ?? 0;
      if (mounted) {
        setState(() {
          _displayName = name.toUpperCase();
          _avatarId = avatarId;
          _xp = xp;
        });
      }
    } catch (_) {
      // Fallback for test runner or uninitialized Firebase
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(
        children: [
          // The avatar is the way into Settings (Delete Account, Privacy
          // Policy and Sign Out must stay reachable for app store review);
          // the avatar picker lives inside Settings.
          Semantics(
            button: true,
            label: 'Settings',
            child: GestureDetector(
              onTap: () async {
                await widget.onOpenSettings();
                _loadProfile(); // refresh after returning
              },
              child: RankedAvatar(
                avatarId: _avatarId,
                size: 38,
                xp: _xp,
                isPro: ref.watch(premiumServiceProvider).isPremium,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
                color: Colors.white70,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Start Trip choice — drive now, or pick a destination first (like a map app)
// ─────────────────────────────────────────────────────────────────────────────

class _StartTripChoiceSheet extends StatelessWidget {
  const _StartTripChoiceSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Start a trip',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            _StartTripChoiceRow(
              icon: Icons.radio_button_checked_rounded,
              title: 'Just drive',
              subtitle: 'Start now, no destination needed.',
              onTap: () => Navigator.of(context).pop('drive'),
            ),
            const SizedBox(height: 10),
            _StartTripChoiceRow(
              icon: Icons.location_on_rounded,
              title: 'Set a destination',
              subtitle: 'Pick where you\'re headed, like a map app.',
              onTap: () => Navigator.of(context).pop('destination'),
            ),
          ],
        ),
      ),
    );
  }
}

class _StartTripChoiceRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _StartTripChoiceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1C21),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF2A2D33), width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF111318),
                  border: Border.all(color: const Color(0xFF2A2D33), width: 1),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: Colors.white38,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

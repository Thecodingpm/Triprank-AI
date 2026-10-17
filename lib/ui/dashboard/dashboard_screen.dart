import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/ui/demo_trip/demo_trip_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as perm;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/features/live_drive/domain/solo_destination_provider.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/friends/widgets/destination_search_sheet.dart';
import 'package:trip_pulse_ai/ui/widgets/prominent_disclosure_dialog.dart';
import 'package:trip_pulse_ai/ui/widgets/ranked_avatar.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';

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
  final GlobalKey _keyHelmet = GlobalKey();
  final GlobalKey _keyStartTrip = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final isPro = ref.read(premiumServiceProvider).isPremium;
      if (!isPro) {
        final prefs = await SharedPreferences.getInstance();
        final hasSeenFirstLaunch =
            prefs.getBool('has_seen_first_launch_paywall') ?? false;
        if (!hasSeenFirstLaunch && mounted) {
          await prefs.setBool('has_seen_first_launch_paywall', true);
          if (mounted) {
            context.push(AppRoutes.premium, extra: {'fromOnboarding': true});
          }
          return;
        }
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
              keyHelmet: _keyHelmet,
              keyStartTrip: _keyStartTrip,
              onStartTrip: _promptStartTrip,
            ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Idle Dashboard View (Normal Home State Before Drive Starts)
// ─────────────────────────────────────────────────────────────────────────────

class _DashboardHomeView extends ConsumerWidget {
  final GlobalKey keyHelmet;
  final GlobalKey keyStartTrip;
  final VoidCallback onStartTrip;
  const _DashboardHomeView({
    super.key,
    required this.keyHelmet,
    required this.keyStartTrip,
    required this.onStartTrip,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(tripRepositoryProvider).userId;
    final demo = developerLocationToolsAvailable() &&
        ref.watch(demoTripEnabledProvider);
    final demoTrips = demo ? createDemoTrips() : null;
    final demoTrip = demoTrips?.firstOrNull;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          child: Column(
            children: [
              _Header(
                key: ValueKey(owner),
                onTune: () => context.push(AppRoutes.profile),
              ),
              DashboardOverview(
                previewScore: demo ? createDemoScore() : null,
                previewTrips: demoTrips,
                onViewTrip: demo
                    ? () => Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DemoTripDetails(
                            trip: demoTrip!,
                            allTrips: demoTrips,
                          ),
                        ),
                      )
                    : null,
                startKey: keyStartTrip,
                battleKey: keyHelmet,
                onStartTrip: () {
                  if (demo) {
                    ref.read(demoTripEnabledProvider.notifier).state = false;
                  }
                  onStartTrip();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerStatefulWidget {
  final VoidCallback onTune;
  const _Header({super.key, required this.onTune});

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  String _displayName = 'DRIVER';
  String? _avatarId;
  int _xp = 0;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadProfile();
  }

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
          // Avatar — tappable → avatar selection
          GestureDetector(
            onTap: () async {
              await context.push(AppRoutes.avatarSelection);
              _loadProfile(); // refresh after returning
            },
            child: RankedAvatar(
              avatarId: _avatarId,
              size: 38,
              xp: _xp,
              isPro: ref.watch(premiumServiceProvider).isPremium,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                    color: Colors.white70,
                    height: 1,
                  ),
                ),
                if (ref.watch(premiumServiceProvider).isPremium) ...[
                  const SizedBox(height: 3),
                  const Text(
                    'PRO ACTIVE',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: Color(0xFFFFB800),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Settings icon button
          GestureDetector(
            onTap: () async {
              await context.push('/profile');
              _loadProfile(); // refresh after returning from settings
            },
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF111111),
                border: Border.all(color: const Color(0xFF222222), width: 1.0),
              ),
              child: const Icon(
                Icons.settings_rounded,
                color: Colors.white70,
                size: 18,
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
                  border: Border.all(
                    color: const Color(0xFF2A2D33),
                    width: 1,
                  ),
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

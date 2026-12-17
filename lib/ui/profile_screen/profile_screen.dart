import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_history/viewmodel/trip_history_viewmodel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:trip_pulse_ai/services/leaderboard/firestore_leaderboard_service.dart';
import 'package:trip_pulse_ai/services/leaderboard/score_submission_helper.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';
import 'package:trip_pulse_ai/core/tracking/auto_tracking_permissions.dart';
import 'package:trip_pulse_ai/core/tracking/drive_detection_coordinator.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/features/friends/ghost_mode_provider.dart';
import 'package:trip_pulse_ai/ui/profile_screen/developer_location_sheet.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/presentation/automotive_location_puck.dart';
import 'package:trip_pulse_ai/features/trip_recording/developer/developer_drive_simulator.dart';
import 'package:trip_pulse_ai/ui/widgets/referral_code_sheet.dart';

// ── Settings Preferences Keys ──
class _PrefKeys {
  static const units = 'settings_units'; // 'metric' | 'imperial'
  static const speedCameraAlerts = 'settings_speed_camera_alerts';
  static const hideFromLeaderboards = 'settings_hide_from_leaderboards';
  static const autoTrack = AutoDriveDetector.prefKeyAutoDetectDrives;
}

class ProfileScreen extends ConsumerStatefulWidget {
  final bool openLinkDialog;
  const ProfileScreen({super.key, this.openLinkDialog = false});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  String _displayName = 'Driver';
  String _units = 'Metric';
  String? _avatarId;
  bool _hideFromLeaderboards = false;
  bool _autoTrack = false;
  List<String> _missingAutoPermissions = const [];
  bool _isLoading = true;
  bool _isDeletingAccount = false;
  String _appVersion = '1.0.3';
  int _versionTapCount = 0;
  DateTime? _lastVersionTap;
  // Account link state
  bool _isLinked = false;
  String? _linkedEmail;
  String _linkedProvider = '';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  bool _recovering = false;

  Future<void> _recoverTrips() async {
    if (_recovering) return;
    final repo = ref.read(tripRepositoryProvider);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid != repo.userId) return;
    setState(() => _recovering = true);
    try {
      final count = await repo.legacyTripCount();
      if (!mounted) return;
      if (count > 0) {
        final confirm = await showAppConfirmDialog(
          context,
          title: 'Recover old trips?',
          message:
              '$count trips were found in this device’s previous app database. Only continue if these trips belong to you. They will be copied into your current account and backed up to it. The original file stays untouched.',
          confirmLabel: 'Recover my trips',
          isDestructive: false,
        );
        if (confirm != true) return;
        if (FirebaseAuth.instance.currentUser?.uid != uid) return;
        await repo.recoverLegacyTrips();
      }
      ref.invalidate(accountTripSyncProvider);
      try {
        await ref.read(accountTripSyncProvider.future);
        if (!mounted || FirebaseAuth.instance.currentUser?.uid != uid) return;
        showAppToast(
          context,
          message: 'Trip history refreshed',
          icon: Icons.check_rounded,
        );
      } catch (_) {
        if (mounted) {
          showAppToast(
            context,
            message:
                'Local trips are safe. Cloud sync failed; try again when connected.',
            icon: Icons.cloud_off_rounded,
          );
        }
      } finally {
        ref.invalidate(dashboardTripsProvider);
        ref.invalidate(driverScoreProvider);
        ref.invalidate(tripHistoryProvider);
      }
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          message: 'Could not recover trips. Original data was kept.',
          icon: Icons.info_outline,
        );
      }
    } finally {
      if (mounted) setState(() => _recovering = false);
    }
  }

  void _refreshLinkStatus() {
    final profileService = ref.read(userProfileServiceProvider);
    setState(() {
      _isLinked = profileService.isLinked;
      _linkedEmail = profileService.linkedEmail;
      _linkedProvider = profileService.isLinkedToGoogle ? 'Google' : 'Email';
    });
  }

  Future<void> _loadSettings() async {
    // Load real app version from package metadata
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _appVersion = info.version);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    final profileService = ref.read(userProfileServiceProvider);
    final name = await profileService.getDisplayName();
    final avatarId = await profileService.getAvatarId();
    if (mounted) {
      setState(() {
        _displayName = name;
        _avatarId = avatarId;
        _units = prefs.getString(_PrefKeys.units) ?? 'Metric';
        _hideFromLeaderboards =
            prefs.getBool(_PrefKeys.hideFromLeaderboards) ?? false;
        _autoTrack = prefs.getBool(_PrefKeys.autoTrack) ?? false;
        _isLoading = false;
        _isLinked = profileService.isLinked;
        _linkedEmail = profileService.linkedEmail;
        _linkedProvider = profileService.isLinkedToGoogle ? 'Google' : 'Email';
      });
      await _refreshAutoPermissionStatus();
      if (widget.openLinkDialog) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _showLinkAccountDialog();
        });
      }
    }
  }

  Future<void> _saveString(String key, String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, value);
  }

  Future<void> _saveBool(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  Future<void> _refreshAutoPermissionStatus() async {
    try {
      final missing = await missingAutomaticTripPermissions();
      if (mounted) {
        setState(() => _missingAutoPermissions = missing);
      }
    } catch (_) {}
  }

  String _autoTrackSubtitle() {
    if (!_autoTrack) {
      return 'Automatically start & stop trips while driving in background';
    }
    if (_missingAutoPermissions.isNotEmpty) {
      return 'Needs ${_missingAutoPermissions.join(', ')} in Settings';
    }
    final coordinator = ref.read(driveDetectionCoordinatorProvider);
    if (coordinator.isNativeActive) {
      return 'Active · Background & closed detection armed';
    }
    return 'Active · Background speed detection armed';
  }

  Future<void> _handleSignOut(BuildContext context, WidgetRef ref) async {
    final confirm = await showAppConfirmDialog(
      context,
      title: 'Sign Out',
      message:
          'This will clear your local data and return to the start screen.',
      confirmLabel: 'Sign Out',
      isDestructive: true,
    );
    if (confirm != true) return;

    final profileService = ref.read(userProfileServiceProvider);
    final recording = ref.read(tripRecordingProvider);
    if (recording.status != RecordingState.idle) {
      await ref.read(tripRecordingProvider.notifier).stopTrip();
    }
    await profileService.signOut();

    ref.read(premiumServiceProvider.notifier).reset();
    await ref.read(revenueCatServiceProvider.notifier).logOut();

    // Also clear settings prefs
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_PrefKeys.units);
    await prefs.remove(_PrefKeys.speedCameraAlerts);
    await prefs.remove(_PrefKeys.hideFromLeaderboards);
    await prefs.remove(_PrefKeys.autoTrack);
    await ref.read(ghostModeProvider.notifier).setEnabled(false);

    if (context.mounted) {
      context.go(AppRoutes.onboarding);
    }
  }

  /// Hidden unlock for developer tools (mock location, simulated drive) in a
  /// standard release build — tap the version row 7 times within 2s of each
  /// other. Lets App Store reviewers generate a populated trip without a
  /// special build; documented in the App Review notes.
  void _handleVersionTap() {
    final now = DateTime.now();
    if (_lastVersionTap == null ||
        now.difference(_lastVersionTap!) > const Duration(seconds: 2)) {
      _versionTapCount = 0;
    }
    _lastVersionTap = now;
    _versionTapCount++;
    if (_versionTapCount < 7) return;
    _versionTapCount = 0;
    if (reviewerToolsUnlocked) return;
    setState(() => reviewerToolsUnlocked = true);
    showAppToast(
      context,
      message: 'Developer tools unlocked',
      icon: Icons.build_rounded,
    );
  }

  Future<void> _handleDeleteAccount() async {
    if (_isDeletingAccount) return;
    final confirm = await showAppConfirmDialog(
      context,
      title: 'Delete Account Permanently?',
      message:
          'This permanently deletes your profile, trips, routes, friends, and leaderboard progress. This cannot be undone.\n\nAn Apple or Google subscription must still be cancelled in your store settings.',
      confirmLabel: 'Delete Account',
      isDestructive: true,
    );
    if (confirm != true || !mounted) return;

    setState(() => _isDeletingAccount = true);
    try {
      final repository = ref.read(tripRepositoryProvider);
      await ref.read(userProfileServiceProvider).deleteAccount();
      await repository.deleteLocalAccountData();

      ref.read(premiumServiceProvider.notifier).reset();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_PrefKeys.units);
      await prefs.remove(_PrefKeys.speedCameraAlerts);
      await prefs.remove(_PrefKeys.hideFromLeaderboards);
      await prefs.remove(_PrefKeys.autoTrack);
      await ref.read(ghostModeProvider.notifier).setEnabled(false);

      if (mounted) context.go(AppRoutes.onboarding);
    } catch (error) {
      if (mounted) {
        showAppToast(
          context,
          message: userFriendlyErrorMessage(error),
          icon: Icons.error_outline_rounded,
        );
      }
    } finally {
      if (mounted) setState(() => _isDeletingAccount = false);
    }
  }

  Future<void> _showLinkAccountDialog() async {
    final profileService = ref.read(userProfileServiceProvider);

    if (profileService.isLinked) {
      // Already linked — show info
      final provider = profileService.isLinkedToGoogle ? 'Google' : 'email';
      showAppSuccessDialog(
        context,
        title: 'Account Linked',
        message:
            'Your account is linked via $provider (${profileService.linkedEmail}).\n\nSign in with this on your new device to restore your profile and premium status.',
      );
      return;
    }

    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (ctx) => const _LinkAccountSheet(),
    );

    if (result != null && mounted) {
      _refreshLinkStatus(); // update persistent badge immediately
      final message = result == 'google'
          ? '✓ Account linked with Google!'
          : '✓ Account linked! Use this email to sign in on another device.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: const Color(0xFF2ECC71),
        ),
      );
    }
  }

  Future<void> _openSubscriptionManager() async {
    final Uri url;
    if (Theme.of(context).platform == TargetPlatform.iOS) {
      url = Uri.parse('https://apps.apple.com/account/subscriptions');
    } else {
      url = Uri.parse('https://play.google.com/store/account/subscriptions');
    }
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _editUsername() async {
    final updatedName = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (ctx) => _EditUsernameSheet(initialName: _displayName),
    );

    if (updatedName != null && mounted && updatedName != _displayName) {
      setState(() => _displayName = updatedName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isPremium = ref.watch(premiumServiceProvider).isPremium;
    // avatar display uses AvatuneAvatar widget

    return Scaffold(
      backgroundColor: Colors.black,
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: Colors.white24,
                strokeWidth: 2,
              ),
            )
          : Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFF151517),
                          Color(0xFF09090A),
                          Colors.black,
                        ],
                        stops: [0, 0.38, 0.82],
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      // ── Header ──
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () => context.pop(),
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF222222),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_back_rounded,
                                  color: Colors.white54,
                                  size: 20,
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),
                            const Expanded(
                              child: Text(
                                'SETTINGS',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 4,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ── Content ──
                      Expanded(
                        child: SingleChildScrollView(
                          physics: const BouncingScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(20, 28, 20, 40),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ═══ PROFILE HEADER (Centered Profile Icon) ═══
                              Center(
                                child: GestureDetector(
                                  onTap: () async {
                                    await context.push(
                                      AppRoutes.avatarSelection,
                                    );
                                    _loadSettings();
                                  },
                                  child: Column(
                                    children: [
                                      Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Container(
                                            width: 78,
                                            height: 78,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: const Color(0xFF131418),
                                              border: Border.all(
                                                color: Colors.white.withValues(
                                                  alpha: 0.16,
                                                ),
                                                width: 1.5,
                                              ),
                                            ),
                                            padding: const EdgeInsets.all(3),
                                            child: Center(
                                              child: AvatarImage.fromId(
                                                _avatarId ?? '',
                                                size: 72,
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            bottom: 0,
                                            right: 0,
                                            child: Container(
                                              width: 24,
                                              height: 24,
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF1D1F26),
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: Colors.black,
                                                  width: 2,
                                                ),
                                              ),
                                              child: const Icon(
                                                Icons.edit_rounded,
                                                size: 12,
                                                color: Colors.white70,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'Change icon',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white.withValues(
                                            alpha: 0.55,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),

                              // Profile rows: Map Car right above Username
                              Consumer(
                                builder: (context, ref, _) {
                                  final selectedCar =
                                      ref
                                          .watch(selectedCarMarkerProvider)
                                          .asData
                                          ?.value ??
                                      CarMarkerOption.defaultOption;
                                  return _SettingsCard(
                                    children: [
                                      _SettingsTile(
                                        icon:
                                            Icons.directions_car_filled_rounded,
                                        title: 'Map Car',
                                        trailing: GestureDetector(
                                          onTap: () =>
                                              context.push(AppRoutes.carMarker),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 28,
                                                height: 28,
                                                padding: const EdgeInsets.all(
                                                  3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFF16181E,
                                                  ),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.12,
                                                        ),
                                                  ),
                                                ),
                                                child: selectedCar.isDefault
                                                    ? const AutomotiveLocationPuck(
                                                        size: 18,
                                                      )
                                                    : Image.asset(
                                                        selectedCar.assetPath!,
                                                        fit: BoxFit.contain,
                                                        errorBuilder:
                                                            (
                                                              _,
                                                              _,
                                                              _,
                                                            ) => const Icon(
                                                              Icons
                                                                  .directions_car_filled_rounded,
                                                              color: Colors
                                                                  .white70,
                                                              size: 14,
                                                            ),
                                                      ),
                                              ),
                                              const SizedBox(width: 8),
                                              ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      maxWidth: 110,
                                                    ),
                                                child: Text(
                                                  selectedCar.displayName,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: Colors.white
                                                        .withValues(
                                                          alpha: 0.55,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Icon(
                                                Icons.arrow_forward_ios_rounded,
                                                size: 13,
                                                color: Colors.white.withValues(
                                                  alpha: 0.28,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        onTap: () =>
                                            context.push(AppRoutes.carMarker),
                                      ),
                                      const _Divider(),
                                      _SettingsTile(
                                        icon: Icons.person_outline_rounded,
                                        title: 'Username',
                                        trailing: _ValueChevron(
                                          value: _displayName,
                                          onTap: _editUsername,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 24),

                              if (developerLocationToolsAvailable()) ...[
                                _SectionHeader(title: 'DEVELOPER'),
                                const SizedBox(height: 8),
                                _SettingsCard(
                                  children: [
                                    Consumer(
                                      builder: (context, ref, _) {
                                        final mock = ref.watch(
                                          developerMockLocationProvider,
                                        );
                                        return _SettingsTile(
                                          icon: Icons.my_location_rounded,
                                          title: 'Developer Location',
                                          subtitle: mock.enabled
                                              ? 'Mock active: ${mock.latitude.toStringAsFixed(4)}, ${mock.longitude.toStringAsFixed(4)}'
                                              : 'Real device location',
                                          trailing: Icon(
                                            mock.enabled
                                                ? Icons.warning_amber_rounded
                                                : Icons
                                                      .arrow_forward_ios_rounded,
                                            size: 16,
                                            color: mock.enabled
                                                ? Colors.orangeAccent
                                                : const Color(0xFF333333),
                                          ),
                                          onTap: () =>
                                              showDeveloperLocationSheet(
                                                context,
                                              ),
                                        );
                                      },
                                    ),
                                    if (developerDriveSimulatorAvailable()) ...[
                                      const _Divider(),
                                      Consumer(
                                        builder: (context, ref, _) {
                                          final simulation = ref.watch(
                                            developerDriveSimulatorProvider,
                                          );
                                          return _SettingsTile(
                                            icon: Icons.play_circle_outline,
                                            title: simulation.isRunning
                                                ? 'Simulated drive running'
                                                : 'Test a simulated drive',
                                            subtitle: simulation.isRunning
                                                ? 'Following the test route · ${(simulation.progress * 100).round()}%'
                                                : 'Starts, moves, draws a route, then saves automatically',
                                            trailing: simulation.isRunning
                                                ? const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: Colors.white70,
                                                        ),
                                                  )
                                                : const Icon(
                                                    Icons
                                                        .arrow_forward_ios_rounded,
                                                    size: 16,
                                                    color: Color(0xFF333333),
                                                  ),
                                            onTap: simulation.isRunning
                                                ? () => context.go(
                                                    AppRoutes.dashboard,
                                                  )
                                                : () async {
                                                    try {
                                                      await ref
                                                          .read(
                                                            developerDriveSimulatorProvider
                                                                .notifier,
                                                          )
                                                          .start();
                                                      if (context.mounted) {
                                                        context.go(
                                                          AppRoutes.dashboard,
                                                        );
                                                      }
                                                    } catch (error) {
                                                      if (!context.mounted) {
                                                        return;
                                                      }
                                                      showAppToast(
                                                        context,
                                                        message: error
                                                            .toString()
                                                            .replaceFirst(
                                                              'Bad state: ',
                                                              '',
                                                            ),
                                                        icon:
                                                            Icons.info_outline,
                                                      );
                                                    }
                                                  },
                                          );
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 24),
                              ],

                              // ═══ SUBSCRIPTION ═══
                              _SectionHeader(title: 'SUBSCRIPTION'),
                              const SizedBox(height: 8),
                              _SettingsCard(
                                children: [
                                  _SettingsTile(
                                    icon: Icons.card_membership_rounded,
                                    title: 'Current Plan',
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: isPremium
                                              ? Colors.white24
                                              : const Color(0xFF222222),
                                        ),
                                      ),
                                      child: Text(
                                        isPremium ? 'PRO' : 'FREE',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 2,
                                          color: isPremium
                                              ? Colors.white
                                              : Colors.white.withValues(
                                                  alpha: 0.4,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (!isPremium) ...[
                                    _Divider(),
                                    _SettingsTile(
                                      icon: Icons.workspace_premium_rounded,
                                      title: 'Upgrade to Pro',
                                      trailing: const Icon(
                                        Icons.arrow_forward_ios_rounded,
                                        size: 14,
                                        color: Color(0xFF333333),
                                      ),
                                      onTap: () =>
                                          context.push(AppRoutes.premium),
                                    ),
                                  ],
                                  if (isPremium) ...[
                                    _Divider(),
                                    _SettingsTile(
                                      icon: Icons.credit_card_rounded,
                                      title: 'Manage Subscription',
                                      subtitle: 'View or manage your plan',
                                      trailing: const Icon(
                                        Icons.arrow_forward_ios_rounded,
                                        size: 14,
                                        color: Color(0xFF333333),
                                      ),
                                      onTap: () => _openSubscriptionManager(),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 24),

                              // ═══ PREFERENCES ═══
                              _SectionHeader(title: 'PREFERENCES'),
                              const SizedBox(height: 8),
                              _SettingsCard(
                                children: [
                                  _SettingsTile(
                                    icon: Icons.straighten_rounded,
                                    title: 'Units',
                                    subtitle: _units == 'Imperial'
                                        ? 'Miles & mph'
                                        : 'Kilometers & km/h',
                                    trailing: _DropdownChip(
                                      value: _units,
                                      items: const ['Metric', 'Imperial'],
                                      labelFor: (v) => v == 'Imperial'
                                          ? 'Miles'
                                          : 'Kilometers',
                                      onChanged: (v) {
                                        setState(() => _units = v);
                                        _saveString(_PrefKeys.units, v);
                                        ref
                                            .read(unitProvider.notifier)
                                            .setUnit(
                                              v.toLowerCase() == 'imperial'
                                                  ? UnitSystem.imperial
                                                  : UnitSystem.metric,
                                            );
                                      },
                                    ),
                                  ),
                                  const _Divider(),
                                  _SettingsTile(
                                    icon: Icons.speed_rounded,
                                    title: 'Auto-Detect Drives',
                                    subtitle: _autoTrackSubtitle(),
                                    trailing: _SettingsSwitch(
                                      value: _autoTrack,
                                      onChanged: (v) async {
                                        var enabled = v;
                                        if (v) {
                                          enabled =
                                              await requestAutomaticTripTrackingPermissions(
                                                context,
                                                requestNotifications: () => ref
                                                    .read(
                                                      notificationServiceProvider,
                                                    )
                                                    .requestPermission(),
                                              );
                                        }
                                        if (!mounted) return;
                                        setState(() => _autoTrack = enabled);
                                        await _saveBool(
                                          _PrefKeys.autoTrack,
                                          enabled,
                                        );
                                        await ref
                                            .read(autoDriveDetectorProvider)
                                            .setEnabled(enabled);
                                        await ref
                                            .read(
                                              driveDetectionCoordinatorProvider,
                                            )
                                            .refresh();
                                        await _refreshAutoPermissionStatus();
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),

                              // ═══ PRIVACY ═══
                              _SectionHeader(title: 'PRIVACY'),
                              const SizedBox(height: 8),
                              _SettingsCard(
                                children: [
                                  Consumer(
                                    builder: (context, ref, _) {
                                      final ghostMode = ref.watch(
                                        ghostModeProvider,
                                      );
                                      return _SettingsTile(
                                        icon: Icons.gps_off_rounded,
                                        title: 'Ghost Mode',
                                        subtitle: ghostMode
                                            ? "Friends can't see you on the map, even while driving"
                                            : 'Hide your live location from all friends',
                                        trailing: _SettingsSwitch(
                                          value: ghostMode,
                                          onChanged: (v) {
                                            ref
                                                .read(
                                                  ghostModeProvider.notifier,
                                                )
                                                .setEnabled(v);
                                            showAppToast(
                                              context,
                                              message: v
                                                  ? 'Ghost Mode on — your location is hidden from friends'
                                                  : 'Ghost Mode off — friends can see you while driving',
                                              icon: v
                                                  ? Icons.gps_off_rounded
                                                  : Icons.gps_fixed_rounded,
                                            );
                                          },
                                        ),
                                      );
                                    },
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.visibility_off_rounded,
                                    title: 'Hide from Leaderboards',
                                    subtitle:
                                        "Your trips won't appear on public leaderboards",
                                    trailing: _SettingsSwitch(
                                      value: _hideFromLeaderboards,
                                      onChanged: (v) {
                                        setState(
                                          () => _hideFromLeaderboards = v,
                                        );
                                        _saveBool(
                                          _PrefKeys.hideFromLeaderboards,
                                          v,
                                        );
                                        if (v) {
                                          ref
                                              .read(
                                                firestoreLeaderboardServiceProvider,
                                              )
                                              .removeEntry();
                                          showAppToast(
                                            context,
                                            message:
                                                'Removed from leaderboards',
                                            icon: Icons.visibility_off_rounded,
                                          );
                                        } else {
                                          // Re-submit score immediately
                                          resubmitScoreToLeaderboard(ref);
                                          showAppToast(
                                            context,
                                            message:
                                                'Added back to leaderboards',
                                            icon: Icons.visibility_rounded,
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),

                              // ═══ ACCOUNT ═══
                              _SectionHeader(title: 'ACCOUNT'),
                              const SizedBox(height: 8),
                              _SettingsCard(
                                children: [
                                  _SettingsTile(
                                    icon: Icons.cloud_sync_rounded,
                                    title: _recovering
                                        ? 'Refreshing trips…'
                                        : 'Sync & recover trips',
                                    subtitle:
                                        'Restore cloud history or recover old device trips',
                                    onTap: _recoverTrips,
                                  ),
                                  const _Divider(),
                                  _SettingsTile(
                                    icon: Icons.card_giftcard_rounded,
                                    title: 'Referral code',
                                    subtitle:
                                        'Have a creator\'s code? Apply it before your first purchase',
                                    trailing: const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: Color(0xFF333333),
                                    ),
                                    onTap: () =>
                                        ReferralCodeSheet.show(context),
                                  ),
                                  const _Divider(),
                                  // ── Link / Linked indicator ──
                                  _SettingsTile(
                                    icon: _isLinked
                                        ? Icons.verified_rounded
                                        : Icons.link_rounded,
                                    title: _isLinked
                                        ? 'Account Linked'
                                        : 'Link Account',
                                    subtitle: _isLinked
                                        ? '$_linkedProvider · ${_linkedEmail ?? ''}'
                                        : 'Transfer profile to another device',
                                    trailing: const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: Color(0xFF333333),
                                    ),
                                    onTap: () => _showLinkAccountDialog(),
                                  ),
                                  // ── Switch Account (only when linked) ──
                                  if (_isLinked) ...[
                                    _Divider(),
                                    _SettingsTile(
                                      icon: Icons.switch_account_rounded,
                                      title: 'Switch Account',
                                      subtitle:
                                          'Sign out and log in with a different account',
                                      trailing: const Icon(
                                        Icons.arrow_forward_ios_rounded,
                                        size: 14,
                                        color: Color(0xFF333333),
                                      ),
                                      onTap: () async {
                                        final confirm = await showAppConfirmDialog(
                                          context,
                                          title: 'Switch Account?',
                                          message:
                                              'You will be signed out from this account. Open the app again to sign in with a different account.',
                                          confirmLabel: 'Switch',
                                          isDestructive: true,
                                        );
                                        if (confirm != true) return;
                                        final profileService = ref.read(
                                          userProfileServiceProvider,
                                        );
                                        final recording = ref.read(
                                          tripRecordingProvider,
                                        );
                                        if (recording.status !=
                                            RecordingState.idle) {
                                          await ref
                                              .read(
                                                tripRecordingProvider.notifier,
                                              )
                                              .stopTrip();
                                        }
                                        await profileService.signOut();
                                        ref
                                            .read(
                                              premiumServiceProvider.notifier,
                                            )
                                            .reset();
                                        await ref
                                            .read(
                                              revenueCatServiceProvider
                                                  .notifier,
                                            )
                                            .logOut();
                                        final prefs =
                                            await SharedPreferences.getInstance();
                                        await prefs.remove(_PrefKeys.units);
                                        await prefs.remove(
                                          _PrefKeys.speedCameraAlerts,
                                        );
                                        await prefs.remove(
                                          _PrefKeys.hideFromLeaderboards,
                                        );
                                        await prefs.remove(_PrefKeys.autoTrack);
                                        await ref
                                            .read(ghostModeProvider.notifier)
                                            .setEnabled(false);
                                        if (context.mounted) {
                                          context.go(AppRoutes.onboarding);
                                        }
                                      },
                                    ),
                                  ],
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.delete_forever_outlined,
                                    title: _isDeletingAccount
                                        ? 'Deleting account…'
                                        : 'Delete Account',
                                    subtitle:
                                        'Permanently erase your account and data',
                                    onTap: _isDeletingAccount
                                        ? null
                                        : _handleDeleteAccount,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),

                              // ═══ ABOUT ═══
                              _SectionHeader(title: 'ABOUT'),
                              const SizedBox(height: 8),
                              _SettingsCard(
                                children: [
                                  _SettingsTile(
                                    icon: Icons.info_outline_rounded,
                                    title: 'TripRank',
                                    onTap: _handleVersionTap,
                                    trailing: Text(
                                      'v$_appVersion',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1,
                                        color: Colors.white.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.privacy_tip_outlined,
                                    title: 'Privacy Policy',
                                    trailing: const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: Color(0xFF333333),
                                    ),
                                    onTap: () => launchUrl(
                                      Uri.parse(
                                        'https://thecodingpm.github.io/privacy-policy/TripRank.html',
                                      ),
                                      mode: LaunchMode.externalApplication,
                                    ),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.description_outlined,
                                    title: 'Terms of Use',
                                    trailing: const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: Color(0xFF333333),
                                    ),
                                    onTap: () => launchUrl(
                                      Uri.parse(
                                        'https://thecodingpm.github.io/privacy-policy/TripRankTerms.html',
                                      ),
                                      mode: LaunchMode.externalApplication,
                                    ),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.feedback_outlined,
                                    title: 'Leave Feedback',
                                    trailing: const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 14,
                                      color: Color(0xFF333333),
                                    ),
                                    onTap: () => launchUrl(
                                      Uri.parse(
                                        'mailto:support@triprankapp.com?subject=TripRank%20Feedback',
                                      ),
                                      mode: LaunchMode.externalApplication,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 32),

                              // Sign-out
                              Center(
                                child: GestureDetector(
                                  onTap: () => _handleSignOut(context, ref),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: const Color(0xFF222222),
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'SIGN OUT',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 3,
                                        color: Colors.white.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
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
              ],
            ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// ── REUSABLE WIDGETS — Tesla black theme
// ═══════════════════════════════════════════════════════════

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 8,
          fontWeight: FontWeight.w900,
          letterSpacing: 2.5,
          color: Colors.white.withValues(alpha: 0.35),
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;
  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        border: Border.all(color: const Color(0xFF222222)),
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [
          BoxShadow(
            color: Color(0xCC000000),
            blurRadius: 20,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: Column(children: children),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.white.withValues(alpha: 0.05),
        highlightColor: Colors.white.withValues(alpha: 0.03),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFF222222)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(icon, color: Colors.white38, size: 16),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: 0.3),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      margin: const EdgeInsets.only(left: 50),
      color: const Color(0xFF222222),
    );
  }
}

class _ValueChevron extends StatelessWidget {
  final String value;
  final VoidCallback onTap;

  const _ValueChevron({required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF333333)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Icon(
              Icons.edit_rounded,
              size: 12,
              color: Colors.white38,
            ),
          ),
        ],
      ),
    );
  }
}

class _DropdownChip extends StatelessWidget {
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  /// Optional display text per item (defaults to the raw value). Lets the
  /// visible label read clearly — e.g. "Kilometers" — while the underlying
  /// value stays whatever the caller's storage/logic expects.
  final String Function(String value)? labelFor;

  const _DropdownChip({
    required this.value,
    required this.items,
    required this.onChanged,
    this.labelFor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        border: Border.all(color: Colors.white24),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          dropdownColor: const Color(0xFF111111),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
          icon: Icon(
            Icons.expand_more_rounded,
            size: 18,
            color: Colors.white.withValues(alpha: 0.6),
          ),
          items: items
              .map(
                (e) => DropdownMenuItem(
                  value: e,
                  child: Text(labelFor?.call(e) ?? e),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

class _SettingsSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    // Custom toggle matching Tesla theme
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 44,
        height: 24,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: value ? Colors.white : Colors.white.withValues(alpha: 0.08),
          border: Border.all(
            color: value ? Colors.white : const Color(0xFF333333),
          ),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: value ? Colors.black : Colors.white.withValues(alpha: 0.3),
            ),
          ),
        ),
      ),
    );
  }
}

class _EditUsernameSheet extends ConsumerStatefulWidget {
  final String initialName;

  const _EditUsernameSheet({required this.initialName});

  @override
  ConsumerState<_EditUsernameSheet> createState() => _EditUsernameSheetState();
}

class _EditUsernameSheetState extends ConsumerState<_EditUsernameSheet> {
  late final TextEditingController _controller;
  String? _nameError;
  bool _isCheckingName = false;
  bool _isSaving = false;
  int _checkRequestId = 0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onNameChanged(String val) {
    final trimmed = val.trim();
    if (UserProfileService.nameValidationError(trimmed) != null) {
      if (mounted) {
        setState(() {
          _nameError = null;
          _isCheckingName = false;
        });
      }
      return;
    }

    final requestId = ++_checkRequestId;
    if (mounted) {
      setState(() => _isCheckingName = true);
    }

    final profileService = ref.read(userProfileServiceProvider);
    profileService
        .isNameAvailable(trimmed)
        .then((available) {
          if (mounted &&
              _checkRequestId == requestId &&
              _controller.text.trim() == trimmed) {
            setState(() {
              _isCheckingName = false;
              _nameError = available ? null : 'Name is taken';
            });
          }
        })
        .catchError((_) {
          if (mounted &&
              _checkRequestId == requestId &&
              _controller.text.trim() == trimmed) {
            setState(() {
              _isCheckingName = false;
              _nameError = 'Could not check name. Try again.';
            });
          }
        });
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;
    final name = _controller.text.trim();
    final validation = UserProfileService.nameValidationError(name);
    if (validation != null) {
      setState(() => _nameError = validation);
      return;
    }
    if (_nameError != null) return;

    if (name == widget.initialName.trim()) {
      Navigator.of(context).pop(name);
      return;
    }

    setState(() => _isSaving = true);
    final profileService = ref.read(userProfileServiceProvider);

    try {
      final available = await profileService.isNameAvailable(name);
      if (!available) {
        if (mounted) {
          setState(() {
            _isSaving = false;
            _nameError = 'Name is taken';
          });
        }
        return;
      }

      await profileService.saveDisplayName(name);

      if (mounted) {
        Navigator.of(context).pop(name);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _nameError = error is StateError
              ? error.message.toString()
              : 'Could not reserve name. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'EDIT USERNAME',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
              color: Colors.white.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            maxLength: 20,
            autofocus: true,
            enabled: !_isSaving,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: 'Enter username',
              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.2)),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.05),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: BorderSide.none,
              ),
              counterStyle: TextStyle(
                color: Colors.white.withValues(alpha: 0.3),
              ),
            ),
            onChanged: _onNameChanged,
          ),
          if (_controller.text.trim().length >= 4) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                if (_isCheckingName)
                  const SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: Color(0xFF4DB8FF),
                    ),
                  )
                else
                  Icon(
                    _nameError == null
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    size: 14,
                    color: _nameError == null
                        ? const Color(0xFF4DB8FF)
                        : const Color(0xFFFF4757),
                  ),
                const SizedBox(width: 6),
                Text(
                  _isCheckingName
                      ? 'Checking...'
                      : _nameError ?? 'Name is available',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _isCheckingName
                        ? Colors.white38
                        : _nameError == null
                        ? const Color(0xFF4DB8FF)
                        : const Color(0xFFFF4757),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: MaterialButton(
              color: Colors.white,
              disabledColor: Colors.white38,
              elevation: 0,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.zero,
              ),
              onPressed: _isSaving ? null : _handleSave,
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Text(
                      'SAVE',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: Colors.black,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkAccountSheet extends ConsumerStatefulWidget {
  const _LinkAccountSheet();

  @override
  ConsumerState<_LinkAccountSheet> createState() => _LinkAccountSheetState();
}

class _LinkAccountSheetState extends ConsumerState<_LinkAccountSheet> {
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  String? _error;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _linkGoogle() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final profileService = ref.read(userProfileServiceProvider);
    try {
      await profileService.linkWithGoogle();
      if (mounted) Navigator.pop(context, 'google');
    } on FirebaseAuthException catch (e) {
      debugPrint('Google link error: ${e.code} - ${e.message}');
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (e.code == 'credential-already-in-use') {
            _error = 'This Google account is already linked to another user';
          } else if (e.code == 'provider-already-linked') {
            _error = 'Google is already linked to this account';
          } else if (e.code == 'not-anonymous-user') {
            _error =
                'This account is already linked. Sign out first if you want to link a different account.';
          } else if (e.code == 'network-request-failed') {
            _error = 'Network error. Check internet and try again.';
          } else {
            _error = e.message ?? 'Failed to link Google account';
          }
        });
      }
    } catch (e) {
      debugPrint('Google link error (generic): $e');
      final msg = e.toString();
      if (msg.contains('cancelled') || msg.contains('canceled')) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (msg.contains('internal error')) {
            _error =
                'Google sign-in not configured. Enable it in Firebase Console → Authentication → Sign-in method.';
          } else {
            _error = msg;
          }
        });
      }
    }
  }

  Future<void> _linkEmail() async {
    if (_isLoading) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email address');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    final profileService = ref.read(userProfileServiceProvider);
    try {
      await profileService.linkEmail(email, password);
      if (mounted) Navigator.pop(context, 'email');
    } on FirebaseAuthException catch (e) {
      debugPrint('Email link error: ${e.code} - ${e.message}');
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (e.code == 'email-already-in-use') {
            _error = 'This email is already in use';
          } else if (e.code == 'credential-already-in-use') {
            _error = 'This email is linked to another account';
          } else if (e.code == 'invalid-email') {
            _error = 'Invalid email address';
          } else if (e.code == 'weak-password') {
            _error = 'Password is too weak';
          } else if (e.code == 'provider-already-linked') {
            _error = 'Email is already linked to this account';
          } else if (e.code == 'not-anonymous-user') {
            _error =
                'This account is already linked. Sign out first if you want to link a different account.';
          } else if (e.code == 'network-request-failed') {
            _error = 'Network error. Check internet and try again.';
          } else {
            _error = e.message ?? 'Failed to link account';
          }
        });
      }
    } catch (e) {
      debugPrint('Email link error (generic): $e');
      final msg = e.toString();
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (msg.contains('internal error')) {
            _error =
                'Email sign-in not enabled. Enable Email/Password in Firebase Console → Authentication → Sign-in method.';
          } else {
            _error = msg;
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'LINK ACCOUNT',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Link your account to transfer your profile and premium to another device.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.35),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),

          // ── Google Link Button ──
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                side: const BorderSide(color: Color(0xFF1A2030)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              icon: const Text(
                'G',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              label: const Text(
                'LINK WITH GOOGLE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              onPressed: _isLoading ? null : _linkGoogle,
            ),
          ),

          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Divider(color: Colors.white.withValues(alpha: 0.1)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'OR',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
              ),
              Expanded(
                child: Divider(color: Colors.white.withValues(alpha: 0.1)),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0D0F14),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF1A2030)),
            ),
            child: TextField(
              controller: _emailController,
              enabled: !_isLoading,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                hintText: 'Email',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                prefixIcon: Icon(
                  Icons.email_outlined,
                  color: Colors.white.withValues(alpha: 0.3),
                  size: 20,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF0D0F14),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF1A2030)),
            ),
            child: TextField(
              controller: _passwordController,
              enabled: !_isLoading,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'Password (min 6 characters)',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                prefixIcon: Icon(
                  Icons.lock_outline_rounded,
                  color: Colors.white.withValues(alpha: 0.3),
                  size: 20,
                ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFFF4757),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: MaterialButton(
              color: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              onPressed: _isLoading ? null : _linkEmail,
              child: _isLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Text(
                      'LINK ACCOUNT',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: Colors.black,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

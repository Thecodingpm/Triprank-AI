import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/ranked_avatar.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:trip_pulse_ai/services/leaderboard/firestore_leaderboard_service.dart';
import 'package:trip_pulse_ai/services/leaderboard/score_submission_helper.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';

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
  int _xp = 0;
  bool _hideFromLeaderboards = false;
  bool _autoTrack = true;
  bool _isLoading = true;
  String _appVersion = '1.0.3';
  // Account link state
  bool _isLinked = false;
  String? _linkedEmail;
  String _linkedProvider = '';

  @override
  void initState() {
    super.initState();
    _loadSettings();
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
    // Load XP for tier display
    int xp = 0;
    try {
      final repo = ref.read(tripRepositoryProvider);
      final stats = await repo.getUserStats();
      xp = stats['xp'] as int? ?? 0;
    } catch (_) {}
    if (mounted) {
      setState(() {
        _displayName = name;
        _avatarId = avatarId;
        _xp = xp;
        _units = prefs.getString(_PrefKeys.units) ?? 'Metric';
        _hideFromLeaderboards =
            prefs.getBool(_PrefKeys.hideFromLeaderboards) ?? false;
        _autoTrack = prefs.getBool(_PrefKeys.autoTrack) ?? true;
        _isLoading = false;
        _isLinked = profileService.isLinked;
        _linkedEmail = profileService.linkedEmail;
        _linkedProvider = profileService.isLinkedToGoogle ? 'Google' : 'Email';
      });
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

    if (context.mounted) {
      context.go(AppRoutes.onboarding);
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

    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    String? error;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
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
                  onPressed: () async {
                    try {
                      await profileService.linkWithGoogle();
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        _refreshLinkStatus(); // update persistent badge immediately
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('✓ Account linked with Google!'),
                            backgroundColor: Color(0xFF2ECC71),
                          ),
                        );
                      }
                    } on FirebaseAuthException catch (e) {
                      debugPrint('Google link error: ${e.code} - ${e.message}');
                      setSheetState(() {
                        if (e.code == 'credential-already-in-use') {
                          error =
                              'This Google account is already linked to another user';
                        } else if (e.code == 'provider-already-linked') {
                          error = 'Google is already linked to this account';
                        } else if (e.code == 'not-anonymous-user') {
                          error =
                              'This account is already linked. Sign out first if you want to link a different account.';
                        } else if (e.code == 'network-request-failed') {
                          error =
                              'Network error. Check internet and try again.';
                        } else {
                          error = e.message ?? 'Failed to link Google account';
                        }
                      });
                    } catch (e) {
                      debugPrint('Google link error (generic): $e');
                      final msg = e.toString();
                      if (msg.contains('cancelled') ||
                          msg.contains('canceled')) {
                        return;
                      }
                      setSheetState(() {
                        if (msg.contains('internal error')) {
                          error =
                              'Google sign-in not configured. Enable it in Firebase Console → Authentication → Sign-in method.';
                        } else {
                          error = msg;
                        }
                      });
                    }
                  },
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
                  controller: emailController,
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
                  controller: passwordController,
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
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(
                  error!,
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
                  onPressed: () async {
                    final email = emailController.text.trim();
                    final password = passwordController.text;
                    if (email.isEmpty || !email.contains('@')) {
                      setSheetState(
                        () => error = 'Enter a valid email address',
                      );
                      return;
                    }
                    if (password.length < 6) {
                      setSheetState(
                        () => error = 'Password must be at least 6 characters',
                      );
                      return;
                    }
                    try {
                      await profileService.linkEmail(email, password);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        _refreshLinkStatus(); // update persistent badge immediately
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              '✓ Account linked! Use this email to sign in on another device.',
                            ),
                            backgroundColor: Color(0xFF2ECC71),
                          ),
                        );
                      }
                    } on FirebaseAuthException catch (e) {
                      debugPrint('Email link error: ${e.code} - ${e.message}');
                      setSheetState(() {
                        if (e.code == 'email-already-in-use') {
                          error = 'This email is already in use';
                        } else if (e.code == 'credential-already-in-use') {
                          error = 'This email is linked to another account';
                        } else if (e.code == 'invalid-email') {
                          error = 'Invalid email address';
                        } else if (e.code == 'weak-password') {
                          error = 'Password is too weak';
                        } else if (e.code == 'provider-already-linked') {
                          error = 'Email is already linked to this account';
                        } else if (e.code == 'not-anonymous-user') {
                          error =
                              'This account is already linked. Sign out first if you want to link a different account.';
                        } else if (e.code == 'network-request-failed') {
                          error =
                              'Network error. Check internet and try again.';
                        } else {
                          error = e.message ?? 'Failed to link account';
                        }
                      });
                    } catch (e) {
                      debugPrint('Email link error (generic): $e');
                      final msg = e.toString();
                      setSheetState(() {
                        if (msg.contains('internal error')) {
                          error =
                              'Email sign-in not enabled. Enable Email/Password in Firebase Console → Authentication → Sign-in method.';
                        } else {
                          error = msg;
                        }
                      });
                    }
                  },
                  child: const Text(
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
        ),
      ),
    );
    emailController.dispose();
    passwordController.dispose();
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
    final controller = TextEditingController(text: _displayName);
    String? nameError;
    bool isCheckingName = false;

    try {
      await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF111111),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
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
                controller: controller,
                maxLength: 20,
                autofocus: true,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
                decoration: InputDecoration(
                  hintText: 'Enter username',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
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
                onChanged: (val) async {
                  final trimmed = val.trim();
                  if (trimmed.length < 2) {
                    setSheetState(() {
                      nameError = null;
                      isCheckingName = false;
                    });
                    return;
                  }
                  setSheetState(() => isCheckingName = true);
                  final profileService = ref.read(userProfileServiceProvider);
                  final available = await profileService.isNameAvailable(
                    trimmed,
                  );
                  if (ctx.mounted && controller.text.trim() == trimmed) {
                    setSheetState(() {
                      isCheckingName = false;
                      nameError = available ? null : 'Name is taken';
                    });
                  }
                },
              ),
              if (controller.text.trim().length >= 2) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (isCheckingName)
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
                        nameError == null
                            ? Icons.check_circle_rounded
                            : Icons.cancel_rounded,
                        size: 14,
                        color: nameError == null
                            ? const Color(0xFF4DB8FF)
                            : const Color(0xFFFF4757),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      isCheckingName
                          ? 'Checking...'
                          : nameError ?? 'Name is available',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isCheckingName
                            ? Colors.white38
                            : nameError == null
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
                  elevation: 0,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  onPressed: () async {
                    final name = controller.text.trim();
                    if (name.isEmpty) return;
                    if (nameError != null) return;
                    final profileService = ref.read(userProfileServiceProvider);
                    final available = await profileService.isNameAvailable(
                      name,
                    );
                    if (!available) {
                      setSheetState(() => nameError = 'Name is taken');
                      return;
                    }
                    await profileService.saveDisplayName(name);
                    if (mounted) setState(() => _displayName = name);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text(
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
        ),
      ),
    );
    } finally {
      controller.dispose();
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
                // ── Grid background ──
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.08,
                    child: CustomPaint(painter: _GridPainter()),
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
                              // ═══ PROFILE SECTION ═══
                              Center(
                                child: GestureDetector(
                                  onTap: () async {
                                    await context.push(
                                      AppRoutes.avatarSelection,
                                    );
                                    _loadSettings(); // refresh avatar
                                  },
                                  child: Column(
                                    children: [
                                      RankedAvatar(
                                        avatarId: _avatarId,
                                        size: 90,
                                        xp: _xp,
                                        isPro: ref
                                            .watch(premiumServiceProvider)
                                            .isPremium,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        _displayName.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 3,
                                          color: Colors.white.withValues(
                                            alpha: 0.6,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.edit_rounded,
                                            size: 11,
                                            color: Color(0xFF4DB8FF),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'CHANGE AVATAR',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 1.5,
                                              color: const Color(
                                                0xFF4DB8FF,
                                              ).withValues(alpha: 0.85),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 28),

                              // Divider
                              Container(
                                height: 1,
                                decoration: const BoxDecoration(
                                  border: Border(
                                    top: BorderSide(color: Color(0xFF222222)),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),

                              // Profile rows
                              _SettingsCard(
                                children: [
                                  _SettingsTile(
                                    icon: Icons.person_outline_rounded,
                                    title: 'Username',
                                    trailing: _ValueChevron(
                                      value: _displayName,
                                      onTap: _editUsername,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),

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
                                      icon: Icons.cancel_rounded,
                                      title: 'Cancel Subscription',
                                      subtitle:
                                          'Manage via App Store / Play Store',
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

                              // ═══ PRO FEATURES ═══
                              _SectionHeader(title: 'PRO FEATURES'),
                              const SizedBox(height: 8),
                              _SettingsCard(
                                children: [
                                  _SettingsTile(
                                    icon: Icons.bar_chart_rounded,
                                    title: 'Weekly & Monthly Reports',
                                    trailing: _ProChevron(isPremium: isPremium),
                                    onTap: () => isPremium
                                        ? context.push(AppRoutes.reports)
                                        : context.push(AppRoutes.premium),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.nightlight_round,
                                    title: 'Night Driving Analytics',
                                    trailing: _ProChevron(isPremium: isPremium),
                                    onTap: () => isPremium
                                        ? context.push(AppRoutes.nightDriving)
                                        : context.push(AppRoutes.premium),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.eco_rounded,
                                    title: 'Eco Driving Score',
                                    trailing: _ProChevron(isPremium: isPremium),
                                    onTap: () => isPremium
                                        ? context.push(AppRoutes.ecoScore)
                                        : context.push(AppRoutes.premium),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.local_gas_station_rounded,
                                    title: 'Fuel Efficiency Analysis',
                                    trailing: _ProChevron(isPremium: isPremium),
                                    onTap: () => isPremium
                                        ? context.push(AppRoutes.fuelEfficiency)
                                        : context.push(AppRoutes.premium),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.psychology_rounded,
                                    title: 'AI Coach Reports',
                                    trailing: _ProChevron(isPremium: isPremium),
                                    onTap: () => isPremium
                                        ? context.push(AppRoutes.aiCoach)
                                        : context.push(AppRoutes.premium),
                                  ),
                                  _Divider(),
                                  _SettingsTile(
                                    icon: Icons.trending_up_rounded,
                                    title: 'Improvement Plan',
                                    trailing: _ProChevron(isPremium: isPremium),
                                    onTap: () => isPremium
                                        ? context.push(
                                            AppRoutes.improvementPlan,
                                          )
                                        : context.push(AppRoutes.premium),
                                  ),
                                ],
                              ),

                              // ═══ PREFERENCES ═══
                              _SectionHeader(title: 'PREFERENCES'),
                              const SizedBox(height: 8),
                              _SettingsCard(
                                children: [
                                  _SettingsTile(
                                    icon: Icons.straighten_rounded,
                                    title: 'Units',
                                    trailing: _DropdownChip(
                                      value: _units,
                                      items: const ['Metric', 'Imperial'],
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
                                    icon: Icons.view_in_ar_rounded,
                                    title: 'Windshield Cockpit HUD',
                                    subtitle:
                                        'Configure display mirroring, G-force & themes',
                                    trailing: const Icon(
                                      Icons.chevron_right_rounded,
                                      color: Color(0xFFFFB800),
                                      size: 20,
                                    ),
                                    onTap: () => context.push(AppRoutes.hud),
                                  ),
                                  const _Divider(),
                                  _SettingsTile(
                                    icon: Icons.speed_rounded,
                                    title: 'Auto-Detect Drives',
                                    subtitle:
                                        'Auto-starts tracking when driving > 20 mph, auto-stops when parked',
                                    trailing: _SettingsSwitch(
                                      value: _autoTrack,
                                      onChanged: (v) {
                                        setState(() => _autoTrack = v);
                                        _saveBool(_PrefKeys.autoTrack, v);
                                        ref
                                            .read(autoDriveDetectorProvider)
                                            .setEnabled(v);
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
                                        if (context.mounted) {
                                          context.go(AppRoutes.onboarding);
                                        }
                                      },
                                    ),
                                  ],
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

class _GridPainter extends CustomPainter {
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

  const _DropdownChip({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        border: Border.all(color: const Color(0xFF222222)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          dropdownColor: const Color(0xFF111111),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
          icon: Icon(
            Icons.expand_more_rounded,
            size: 16,
            color: Colors.white.withValues(alpha: 0.3),
          ),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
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

class _ProChevron extends StatelessWidget {
  final bool isPremium;
  const _ProChevron({required this.isPremium});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!isPremium)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF333333)),
              borderRadius: BorderRadius.circular(3),
            ),
            child: const Text(
              'PRO',
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
                color: Color(0xFF7C6FF7),
              ),
            ),
          ),
        const SizedBox(width: 8),
        const Icon(
          Icons.arrow_forward_ios_rounded,
          size: 14,
          color: Color(0xFF333333),
        ),
      ],
    );
  }
}

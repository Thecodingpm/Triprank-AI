import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/services/location_region/location_region_service.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';
import 'package:trip_pulse_ai/ui/onboarding/sign_in_screen.dart';
import 'package:trip_pulse_ai/ui/onboarding/sample_drive_preview.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';
import 'package:trip_pulse_ai/ui/onboarding/onboarding_countries.dart';
import 'package:trip_pulse_ai/ui/premium_screen/enroad_paywall_view.dart';
import 'package:trip_pulse_ai/ui/vehicle/add_vehicle_screen.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';
import 'package:trip_pulse_ai/core/tracking/auto_tracking_permissions.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.startAtProfileSetup = false});

  /// Skips the step-0 hero/welcome page (with its own "Get Started"/"Sign
  /// In" entry buttons) and the "Save your account" step. Set this when
  /// arriving here already authenticated — e.g. a brand-new Google/Apple
  /// identity from the Sign In screen — so the user isn't shown the same
  /// entry screen they just came from, or asked to connect an account
  /// they already connected to get here.
  final bool startAtProfileSetup;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  String? _ride;
  String _avatar = avatarIds.first;
  int? _focus;
  String? _frequency;
  final _name = TextEditingController();
  String? _countryCode;
  String _country = '';
  bool _busy = false;
  bool _buildingProfile = false;
  int _checklistDoneCount = 0;
  int _checklistActiveIndex = -1;
  Vehicle? _vehicle;
  bool _locationGranted = false;
  bool _automaticTripsEnabled = false;
  String? _error;
  // Which provider's sign-in is currently in flight (null = none) — tracked
  // per-provider rather than one shared flag so tapping Google doesn't also
  // light up the Apple button's spinner, and vice versa.
  String? _linkingProvider;
  String? _linkedEmail;
  Timer? _nameDebounce;
  bool _checkingName = false;
  bool? _nameAvailable;
  String? _nameFeedback;
  int _nameRequest = 0;
  static const _focusTitles = [
    'Track my trips',
    'Improve my driving',
    'Join local rankings',
  ];
  static const _focusDescriptions = [
    'Keep your routes, distance and trip history together.',
    'Explore driving scores and insights from your trips.',
    'See your progress alongside drivers in your country.',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.startAtProfileSetup) _step = 1;
    _restore();
    _checkLocationPermission();
  }

  Future<void> _checkLocationPermission() async {
    try {
      final status = await Permission.locationWhenInUse.status;
      if (mounted) setState(() => _locationGranted = status.isGranted);
    } catch (_) {
      // Permission can be unavailable; keep the explore path accessible.
    }
  }

  Future<void> _restore() async {
    final service = ref.read(userProfileServiceProvider);
    final name = await service.getDisplayName();
    final location = await service.getLocation();
    final avatar = await service.getAvatarId();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      if (_name.text.isEmpty &&
          name.trim().isNotEmpty &&
          name.trim().toLowerCase() != 'driver') {
        _name.text = name;
      }
      if (_avatar == avatarIds.first) _avatar = avatar ?? avatarIds.first;
      if (_country.isEmpty) {
        _country = location['country'] ?? '';
        _countryCode = location['countryCode'];
      }
      // No saved country yet (first time through onboarding) — guess it
      // from the phone's region setting, the same signal iOS/Android use
      // for currency and date formats. No permission prompt needed; the
      // user can still change it on the country step.
      if (_country.isEmpty) {
        final deviceCountryCode =
            WidgetsBinding.instance.platformDispatcher.locale.countryCode;
        final guess = _findCountryByCode(deviceCountryCode);
        if (guess != null) {
          _country = guess['name']!;
          _countryCode = guess['code'];
        }
      }
      _ride ??= prefs.getString('onboarding_vehicle_type');
      _focus ??= prefs.getInt('onboarding_driving_focus');
      _frequency ??= prefs.getString('onboarding_driving_frequency');
      _automaticTripsEnabled =
          prefs.getBool(AutoDriveDetector.prefKeyAutoDetectDrives) ?? false;
      _linkedEmail = service.linkedEmail;
      if (_focus != null && (_focus! < 0 || _focus! > 2)) _focus = null;
    });
  }

  Future<void> _linkWithGoogleOnboarding() async {
    if (_linkingProvider != null || _busy) return;
    setState(() {
      _linkingProvider = 'google';
      _error = null;
    });
    final profileService = ref.read(userProfileServiceProvider);
    try {
      await profileService.linkWithGoogle();
      final email = profileService.linkedEmail;
      final name = await profileService.getDisplayName();
      if (mounted) {
        setState(() {
          _linkingProvider = null;
          _linkedEmail = email;
          if (_name.text.isEmpty &&
              name.isNotEmpty &&
              name.toLowerCase() != 'driver') {
            _name.text = name;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✓ Profile connected with Google${email != null ? ' ($email)' : ''}',
            ),
            backgroundColor: const Color(0xFF2ECC71),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _linkingProvider = null);
        final msg = e.toString();
        if (!msg.contains('cancelled') && !msg.contains('canceled')) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e is FirebaseAuthException
                    ? (e.message ?? 'Failed to connect Google account')
                    : 'Failed to connect Google account',
              ),
              backgroundColor: const Color(0xFFFF4757),
            ),
          );
        }
      }
    }
  }

  Future<void> _linkWithAppleOnboarding() async {
    if (_linkingProvider != null || _busy) return;
    setState(() {
      _linkingProvider = 'apple';
      _error = null;
    });
    final profileService = ref.read(userProfileServiceProvider);
    try {
      await profileService.linkWithApple();
      final email = profileService.linkedEmail;
      final name = await profileService.getDisplayName();
      if (mounted) {
        setState(() {
          _linkingProvider = null;
          _linkedEmail = email;
          if (_name.text.isEmpty &&
              name.isNotEmpty &&
              name.toLowerCase() != 'driver') {
            _name.text = name;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✓ Profile connected with Apple${email != null ? ' ($email)' : ''}',
            ),
            backgroundColor: const Color(0xFF2ECC71),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _linkingProvider = null);
        final msg = e.toString();
        if (!msg.contains('cancelled') && !msg.contains('canceled')) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e is FirebaseAuthException
                    ? (e.message ?? 'Failed to connect Apple account')
                    : 'Failed to connect Apple account',
              ),
              backgroundColor: const Color(0xFFFF4757),
            ),
          );
        }
      }
    }
  }

  Future<void> _openEmailLinkSheet() async {
    final linkedEmail = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => const _OnboardingEmailLinkSheet(),
    );

    if (linkedEmail != null && mounted) {
      setState(() => _linkedEmail = linkedEmail);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✓ Profile connected with email ($linkedEmail)'),
          backgroundColor: const Color(0xFF2ECC71),
        ),
      );
    }
  }

  @override
  void dispose() {
    _nameDebounce?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _next() => setState(() {
    _error = null;
    _step++;
  });

  Future<void> _addVehicleDetails() async {
    final vehicleType = _ride;
    if (vehicleType == null) return;
    final vehicle = await AddVehicleScreen.push(
      context,
      vehicleType: vehicleType,
    );
    if (!mounted || vehicle == null) return;
    _vehicle = vehicle;
    _next();
  }

  String _nameFailure(Object error) {
    if (error is StateError) return error.message.toString();
    if (error is FirebaseException && error.code == 'permission-denied') {
      return 'Name registration is temporarily unavailable. Please try again later.';
    }
    return 'Could not reach name registration. Check your connection and retry.';
  }

  void _nameChanged(String value) {
    _nameDebounce?.cancel();
    final request = ++_nameRequest;
    final validation = UserProfileService.nameValidationError(value);
    setState(() {
      _error = null;
      _nameAvailable = null;
      _checkingName = validation == null;
      _nameFeedback = value.trim().isEmpty ? null : validation;
    });
    if (validation != null) return;
    _nameDebounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final available = await ref
            .read(userProfileServiceProvider)
            .isNameAvailable(value);
        if (!mounted || request != _nameRequest) return;
        setState(() {
          _checkingName = false;
          _nameAvailable = available;
          _nameFeedback = available
              ? 'Name available'
              : 'That name is taken. Try another.';
        });
      } catch (error) {
        if (!mounted || request != _nameRequest) return;
        setState(() {
          _checkingName = false;
          _nameFeedback = _nameFailure(error);
        });
      }
    });
  }

  Future<void> _saveIdentity() async {
    final name = _name.text.trim();
    final validation = UserProfileService.nameValidationError(name);
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = ref.read(userProfileServiceProvider);
      await service.ensureAuthenticated();

      final previous = await service.getLocation();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_vehicle_type', _ride!);
      await prefs.setInt('onboarding_driving_focus', _focus!);
      await prefs.setString('onboarding_driving_frequency', _frequency!);

      // saveDisplayName's own transaction already enforces uniqueness and
      // throws the same "taken" message _nameFailure expects, so there's no
      // need to pay for a separate isNameAvailable round trip here too — the
      // live debounced check while typing already covers that UX. The rest
      // are independent fields on the same doc; run them together instead
      // of four sequential round trips.
      await service.saveDisplayName(name);
      await Future.wait([
        service.saveAvatarId(_avatar),
        service.saveLocation(
          city: previous['countryCode'] == _countryCode
              ? previous['city'] ?? ''
              : '',
          state: previous['countryCode'] == _countryCode
              ? previous['state'] ?? ''
              : '',
          country: _country,
          countryCode: _countryCode ?? '',
          region: previous['countryCode'] == _countryCode
              ? previous['region'] ?? ''
              : '',
        ),
        service.saveVehicleType(_ride!),
        service.saveOnboardingPreferences(
          drivingFocus: _focus!,
          drivingFrequency: _frequency!,
        ),
      ]);
      if (mounted) _next();
    } catch (error) {
      if (mounted) {
        setState(() {
          _nameFeedback = _nameFailure(error);
          _error = null;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _requestLocation() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final status = await Permission.locationWhenInUse.request();
      if (status.isGranted) {
        final location = await LocationRegionService().detectLocation();
        if (location != null) {
          await ref
              .read(userProfileServiceProvider)
              .saveLocation(
                city: location.countryCode == _countryCode ? location.city : '',
                state: location.countryCode == _countryCode
                    ? location.state
                    : '',
                country: _country,
                countryCode: _countryCode ?? '',
                region: location.countryCode == _countryCode
                    ? location.region
                    : '',
              );
        }
      }
      if (mounted) {
        setState(() {
          _locationGranted = status.isGranted;
          if (!status.isGranted) {
            _error =
                'You can explore now and enable location before recording a trip.';
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Location is unavailable. You can enable it later.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enableAutomaticTrips() async {
    setState(() => _busy = true);
    final enabled = await requestAutomaticTripTrackingPermissions(
      context,
      requestNotifications: () =>
          ref.read(notificationServiceProvider).requestPermission(),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(AutoDriveDetector.prefKeyAutoDetectDrives, enabled);
    await ref.read(autoDriveDetectorProvider).setEnabled(enabled);
    if (!mounted) return;
    setState(() {
      _automaticTripsEnabled = enabled;
      _locationGranted = enabled || _locationGranted;
      _busy = false;
      _error = null;
    });
  }

  Future<void> _prepareSummary() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _buildingProfile = true;
      _checklistDoneCount = 0;
      _checklistActiveIndex = -1;
    });
    await _runProfileBuildAnimation(4);
    if (!mounted) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_vehicle_type', _ride!);
      await prefs.setInt('onboarding_driving_focus', _focus!);
      await prefs.setString('onboarding_driving_frequency', _frequency!);
      await ref.read(userProfileServiceProvider).saveVehicleType(_ride!);
      await ref
          .read(userProfileServiceProvider)
          .saveOnboardingPreferences(
            drivingFocus: _focus!,
            drivingFrequency: _frequency!,
          );
      if (!mounted) return;
      // Flip off the checklist screen and advance in the same frame, so
      // the step-7 UI never has a chance to flash back up in between.
      setState(() {
        _busy = false;
        _buildingProfile = false;
        _step = 8;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _buildingProfile = false;
          _error = 'Could not save your preferences. Please try again.';
        });
      }
    }
  }

  /// Ticks checklist items from pending -> spinning -> done, one at a time,
  /// so the "Building your profile" screen reads as real (if lightweight)
  /// work rather than a static message.
  // Deliberately uneven — real work doesn't take the same time for every
  // step, and matching that (instead of a uniform tick-tick-tick) is what
  // makes this read as actually doing something, not just animating.
  static const _checklistSpinDurations = [
    Duration(milliseconds: 1500),
    Duration(milliseconds: 1100),
    Duration(milliseconds: 1900),
    Duration(milliseconds: 1000),
  ];

  Future<void> _runProfileBuildAnimation(int itemCount) async {
    // A brief pause before the first tick, so the screen reads as "about to
    // start working" rather than ticking the instant it appears.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    for (var i = 0; i < itemCount; i++) {
      if (!mounted) return;
      // Spin for this item's own duration, then tick, then a short pause
      // before the next item's turn — a small, simple spinner swapped for
      // a checkmark icon, no custom painting, so there's no risk of a
      // mis-sized render.
      setState(() => _checklistActiveIndex = i);
      await Future<void>.delayed(
        _checklistSpinDurations[i % _checklistSpinDurations.length],
      );
      if (!mounted) return;
      setState(() => _checklistDoneCount = i + 1);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
  }

  /// Each row brightens in once its turn comes up: a small spinner shows
  /// while it's the active item, then swaps to a checkmark once done.
  Widget _checklistItem(
    BuildContext context,
    String title,
    String subtitle, {
    required bool done,
    required bool active,
    required bool isLast,
  }) {
    final reached = done || active;
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    return AnimatedSlide(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOut,
      offset: reached ? Offset.zero : const Offset(0, 0.12),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOut,
        opacity: reached ? 1 : 0.35,
        child: Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: done
                      ? const Icon(
                          Icons.check_circle_rounded,
                          key: ValueKey('done'),
                          color: Colors.white,
                          size: 22,
                        )
                      : active
                      ? (disableAnimations
                            ? const Icon(
                                Icons.more_horiz_rounded,
                                key: ValueKey('active-static'),
                                color: Colors.white,
                                size: 18,
                              )
                            : const Padding(
                                key: ValueKey('active-spinner'),
                                padding: EdgeInsets.all(3),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ))
                      : Icon(
                          Icons.circle_outlined,
                          key: const ValueKey('pending'),
                          color: const Color(0xFF3A3A3A),
                          size: 22,
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: reached
                            ? Colors.white
                            : const Color(0xFF6B6B6B),
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: reached
                            ? const Color(0xFFABABAB)
                            : const Color(0xFF454545),
                        fontSize: 12.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildingProfileScreen(BuildContext context) {
    final items = <(String, String)>[
      (
        'Calibrating driver score',
        'Analyzing recent driving data for your ${_ride ?? 'vehicle'}.',
      ),
      (
        'Setting up leaderboard',
        'Finding your position among drivers'
            '${_country.isNotEmpty ? ' in $_country' : ''}.',
      ),
      (
        'Tuning insights',
        'Personalizing recommendations for your driving style.',
      ),
      ('Finalizing profile', 'Almost there.'),
    ];
    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          SizedBox(
            height: 320,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/images/onboarding_sports_car.jpg',
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.3),
                  excludeFromSemantics: true,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xCC000000),
                        Colors.transparent,
                        Colors.black,
                      ],
                      stops: [0, 0.45, 1],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Text(
                      'Building your profile',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.6,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Analyzing your driving style to unlock\npersonalized insights.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFFABABAB),
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          _checklistItem(
                            context,
                            items[i].$1,
                            items[i].$2,
                            done: i < _checklistDoneCount,
                            active:
                                i == _checklistActiveIndex &&
                                i >= _checklistDoneCount,
                            isLast: i == items.length - 1,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryDetail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: Colors.white60, fontSize: 14),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(color: Colors.white, fontSize: 14),
          ),
        ),
      ],
    ),
  );

  Future<void> _finish() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_vehicle_type', _ride!);
      await prefs.setInt('onboarding_driving_focus', _focus!);
      await prefs.setString('onboarding_driving_frequency', _frequency!);
      await ref.read(userProfileServiceProvider).saveVehicleType(_ride!);
      await ref
          .read(userProfileServiceProvider)
          .saveOnboardingPreferences(
            drivingFocus: _focus!,
            drivingFrequency: _frequency!,
          );
      await ref.read(userProfileServiceProvider).markSetupDone();
      // This flow owns the first offer; avoid a duplicate dashboard paywall.
      await prefs.setBool('has_seen_first_launch_paywall', true);
      if (!mounted) return;
      // Temporarily bypassed for development flow: Onboarding -> Dashboard
      final isPremium =
          kUnlockAllFeaturesForTesting ||
          ref.read(revenueCatServiceProvider).isPremium ||
          ref.read(premiumServiceProvider).isPremium;

      if (!isPremium) {
        // Pre-fetch offerings in the background without blocking screen presentation on error or slow network.
        try {
          await ref
              .read(revenueCatServiceProvider.notifier)
              .prepareOnboardingOffer()
              .timeout(const Duration(milliseconds: 1500));
        } catch (_) {}

        if (!mounted) return;

        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (offerContext) => Consumer(
              builder: (context, offerRef, _) {
                offerRef.listen<RevenueCatState>(revenueCatServiceProvider, (
                  previous,
                  next,
                ) {
                  if (previous?.isPremium == false && next.isPremium) {
                    Navigator.of(offerContext).pop();
                  }
                });
                offerRef.listen<PremiumState>(premiumServiceProvider, (
                  previous,
                  next,
                ) {
                  if (previous?.isPremium == false && next.isPremium) {
                    Navigator.of(offerContext).pop();
                  }
                });
                final access = offerRef.watch(revenueCatServiceProvider);
                final premiumAccess = offerRef.watch(premiumServiceProvider);
                if (access.isPremium || premiumAccess.isPremium) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (offerContext.mounted &&
                        ModalRoute.of(offerContext)?.isCurrent == true) {
                      Navigator.of(offerContext).pop();
                    }
                  });
                }
                return EnroadPaywallView(
                  // Hard paywall: this is the first offer right after
                  // onboarding, with the user's own trial/plan setup —
                  // closing it only happens via a completed purchase
                  // (handled by the listeners above), not a dismiss tap.
                  allowDismiss: false,
                  onClose: () => Navigator.of(offerContext).pop(),
                );
              },
            ),
          ),
        );
      }
      if (mounted) {
        context.go('/');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not finish setup. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Looks up an onboarding country entry by its ISO alpha-2 code.
  Map<String, String>? _findCountryByCode(String? code) {
    if (code == null || code.isEmpty) return null;
    for (final c in onboardingCountries) {
      if (c['code'] == code) return c;
    }
    return null;
  }

  Future<void> _chooseCountry() async {
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121212),
      builder: (context) {
        var query = '';
        return StatefulBuilder(
          builder: (context, update) {
            final trimmedQuery = query.trim().toLowerCase();
            final items = onboardingCountries
                .where(
                  (c) => c['name']!.toLowerCase().contains(trimmedQuery),
                )
                .toList()
              ..sort((a, b) {
                final aName = a['name']!.toLowerCase();
                final bName = b['name']!.toLowerCase();
                final aStarts = aName.startsWith(trimmedQuery);
                final bStarts = bName.startsWith(trimmedQuery);
                if (aStarts != bStarts) return aStarts ? -1 : 1;
                return aName.compareTo(bName);
              });
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .78,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    24,
                    24,
                    24 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Your country',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextSelectionTheme(
                        data: const TextSelectionThemeData(
                          cursorColor: Colors.white,
                          selectionColor: Color(0x55FFFFFF),
                          selectionHandleColor: Colors.white,
                        ),
                        child: TextField(
                          cursorColor: Colors.white,
                          style: const TextStyle(color: Colors.white),
                          decoration: _input('Search countries'),
                          onChanged: (value) => update(() => query = value),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: items.length,
                          itemBuilder: (context, i) => ListTile(
                            title: Text(
                              items[i]['name']!,
                              style: const TextStyle(color: Colors.white),
                            ),
                            onTap: () => Navigator.pop(context, items[i]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    if (result != null && mounted) {
      setState(() {
        _country = result['name']!;
        _countryCode = result['code'];
      });
    }
  }

  InputDecoration _input(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0xFF969696)),
    filled: true,
    fillColor: const Color(0xFF161616),
    contentPadding: const EdgeInsets.all(18),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Color(0xFF333333)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Color(0xFF333333)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Colors.white, width: 2),
    ),
  );

  Widget _vehicleTile(String title, IconData icon) {
    final selected = _ride == title;
    return Semantics(
      selected: selected,
      button: true,
      child: AnimatedScale(
        scale: selected ? 1.02 : 1.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _ride = title);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 12),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF1C1C1C)
                    : const Color(0xFF111111),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? Colors.white : const Color(0xFF2A2A2A),
                  width: selected ? 1.4 : 1,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.08),
                          blurRadius: 24,
                          spreadRadius: -4,
                        ),
                      ]
                    : null,
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Column(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOut,
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected
                              ? Colors.white.withValues(alpha: 0.1)
                              : const Color(0xFF1A1A1A),
                        ),
                        child: Icon(
                          icon,
                          color: selected ? Colors.white : Colors.white54,
                          size: 36,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        style: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    top: -10,
                    right: -4,
                    child: AnimatedScale(
                      scale: selected ? 1.0 : 0.0,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          color: Colors.black,
                          size: 15,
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
    );
  }

  Widget _option(
    String title,
    String description,
    IconData icon,
    bool selected,
    VoidCallback onTap,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? const Color(0xFF222222) : const Color(0xFF111111),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? Colors.white : const Color(0xFF303030),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                Icon(icon, color: Colors.white, size: 28),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        description,
                        style: const TextStyle(
                          color: Color(0xFFAAAAAA),
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected ? Colors.white : const Color(0xFF626262),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Cross-fades between screens (hero -> steps -> building-profile ->
    // summary) instead of hard-cutting, keyed by whichever "mode" is
    // currently showing.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        children: [...previousChildren, ?currentChild],
      ),
      child: KeyedSubtree(
        key: ValueKey(
          _buildingProfile ? 'building-profile' : 'step-$_step',
        ),
        child: _buildStepContent(context),
      ),
    );
  }

  Widget _buildStepContent(BuildContext context) {
    if (_step == 0) {
      return _HeroWelcomePage(
        onGetStarted: _next,
        onSignInTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const SignInScreen())),
      );
    }
    if (_buildingProfile) return _buildingProfileScreen(context);
    final unit = ref.watch(unitProvider);
    final titles = [
      '',
      'What do you drive?',
      'What brings you here?',
      'Your driver profile',
      'Where are you driving?',
      'Save your account',
      'See every drive clearly.',
      'Ready to record.',
      '${_name.text.trim().isEmpty ? 'Driver' : _name.text.trim()}, you’re ready.',
    ];
    final descriptions = [
      '',
      'Choose your usual ride. You can change it later.',
      'Choose what matters most to you. You can explore every feature later.',
      'A name and avatar for your trips and rankings.',
      'For your country leaderboard and regional rankings.',
      'Back up your drives, rankings, and vehicle stats across all devices.',
      'Your route and key stats, together in one view.',
      'Location lets TripRank record your route, speed and distance.',
      'Your preferences are saved. Here’s where to begin.',
    ];
    final enabled =
        !_busy &&
        switch (_step) {
          1 => _ride != null,
          2 => _focus != null && _frequency != null,
          3 =>
            UserProfileService.nameValidationError(_name.text) == null &&
                !_checkingName &&
                _nameAvailable != false,
          4 => _country.isNotEmpty,
          _ => true,
        };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy) setState(() => _step--);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            const Positioned.fill(child: _OnboardingBackdrop()),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        IconButton(
                          onPressed: _busy
                              ? null
                              : () => setState(() => _step--),
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: _step / 8,
                              minHeight: 3,
                              color: Colors.white,
                              backgroundColor: const Color(0xFF292929),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          '0$_step / 08',
                          style: const TextStyle(
                            color: Color(0xFFAAAAAA),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 28),
                            Text(
                              titles[_step],
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -1,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              descriptions[_step],
                              style: const TextStyle(
                                color: Color(0xFFB4B4B4),
                                fontSize: 15,
                                height: 1.5,
                              ),
                            ),
                            const SizedBox(height: 28),
                            if (_step == 1) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: _vehicleTile(
                                      'Car',
                                      Icons.directions_car_rounded,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _vehicleTile(
                                      'Motorbike',
                                      Icons.two_wheeler_rounded,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              const Text(
                                'Your routes and progress, whichever way you travel.',
                                style: TextStyle(
                                  color: Color(0xFF969696),
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            if (_step == 2) ...[
                              for (var i = 0; i < 3; i++)
                                _option(
                                  _focusTitles[i],
                                  _focusDescriptions[i],
                                  [
                                    Icons.route_rounded,
                                    Icons.insights_rounded,
                                    Icons.leaderboard_rounded,
                                  ][i],
                                  _focus == i,
                                  () {
                                    HapticFeedback.selectionClick();
                                    setState(() => _focus = i);
                                  },
                                ),
                              const SizedBox(height: 12),
                              const Padding(
                                padding: EdgeInsets.only(top: 12, bottom: 12),
                                child: Text(
                                  'HOW OFTEN DO YOU DRIVE?',
                                  style: TextStyle(
                                    color: Color(0xFF858585),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.4,
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  for (final frequency in const [
                                    'Daily',
                                    'Weekly',
                                    'Occasionally',
                                  ]) ...[
                                    Expanded(
                                      child: _frequencyChip(
                                        frequency,
                                        _frequency == frequency,
                                      ),
                                    ),
                                    if (frequency != 'Occasionally')
                                      const SizedBox(width: 8),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (_step == 3) ...[
                              Center(
                                child: AvatarImage(avatarId: _avatar, size: 88),
                              ),
                              const SizedBox(height: 20),
                              SizedBox(
                                height: 64,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: avatarIds.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 12),
                                  itemBuilder: (context, i) => Semantics(
                                    label: 'Avatar ${i + 1}',
                                    selected: _avatar == avatarIds[i],
                                    button: true,
                                    child: InkWell(
                                      onTap: () => setState(
                                        () => _avatar = avatarIds[i],
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: _avatar == avatarIds[i]
                                                ? Colors.white
                                                : Colors.transparent,
                                            width: 2,
                                          ),
                                        ),
                                        child: AvatarImage(
                                          avatarId: avatarIds[i],
                                          size: 48,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              TextSelectionTheme(
                                data: const TextSelectionThemeData(
                                  cursorColor: Colors.white,
                                  selectionColor: Color(0x55FFFFFF),
                                  selectionHandleColor: Colors.white,
                                ),
                                child: TextField(
                                  cursorColor: Colors.white,
                                  controller: _name,
                                  maxLength: 20,
                                  textCapitalization: TextCapitalization.words,
                                  style: const TextStyle(color: Colors.white),
                                  decoration: _input('Enter your name')
                                      .copyWith(
                                        suffixIcon: _checkingName
                                            ? const Padding(
                                                padding: EdgeInsets.all(18),
                                                child: SizedBox.square(
                                                  dimension: 18,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: Color(
                                                          0xFF9A9A9A,
                                                        ),
                                                      ),
                                                ),
                                              )
                                            : _nameAvailable == true
                                            ? const Icon(
                                                Icons.check_circle_rounded,
                                                color: Color(0xFF45C777),
                                                size: 22,
                                              )
                                            : _nameFeedback != null
                                            ? const Icon(
                                                Icons.error_rounded,
                                                color: Color(0xFFFF6868),
                                                size: 22,
                                              )
                                            : null,
                                        helperText: _checkingName
                                            ? 'Checking availability…'
                                            : (_nameFeedback ??
                                                  '4–20 characters'),
                                        helperMaxLines: 2,
                                        helperStyle: TextStyle(
                                          color: _checkingName
                                              ? const Color(0xFF9A9A9A)
                                              : _nameAvailable == true
                                              ? const Color(0xFF45C777)
                                              : _nameFeedback != null
                                              ? const Color(0xFFFF6868)
                                              : const Color(0xFFB4B4B4),
                                          fontSize: 12,
                                          fontWeight:
                                              _nameAvailable != null ||
                                                  _nameFeedback != null
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                        ),
                                      ),
                                  onChanged: _nameChanged,
                                ),
                              ),
                            ],
                            if (_step == 4) ...[
                              Semantics(
                                button: true,
                                label: _country.isEmpty
                                    ? 'Choose your country'
                                    : _country,
                                child: Material(
                                  color: const Color(0xFF141414),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: const BorderSide(
                                      color: Color(0xFF2A2A2A),
                                    ),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: _busy ? null : _chooseCountry,
                                    child: Padding(
                                      padding: const EdgeInsets.all(18),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 52,
                                            height: 52,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: const Color(0xFF1D1D1D),
                                              border: Border.all(
                                                color: const Color(0xFF333333),
                                              ),
                                            ),
                                            child: Icon(
                                              _country.isEmpty
                                                  ? Icons.public_rounded
                                                  : Icons.flag_rounded,
                                              color: Colors.white,
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  _country.isEmpty
                                                      ? 'Choose your country'
                                                      : _country,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 17,
                                                    fontWeight:
                                                        FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  _country.isEmpty
                                                      ? 'Tap to search'
                                                      : 'Tap to change',
                                                  style: const TextStyle(
                                                    color: Color(0xFFB4B4B4),
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            color: Color(0xFF777777),
                                            size: 24,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'Used for your country leaderboard, and to show distances in the right default units.',
                                style: TextStyle(
                                  color: Color(0xFF898989),
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            if (_step == 5) ...[
                              if (_linkedEmail != null) ...[
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(22),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF141414),
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: const Color(0xFF2ECC71).withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF2ECC71).withValues(alpha: 0.15),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.check_rounded,
                                              color: Color(0xFF2ECC71),
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Account Connected',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  _linkedEmail!,
                                                  style: const TextStyle(
                                                    color: Color(0xFF2ECC71),
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      const Divider(color: Color(0xFF262626), height: 1),
                                      const SizedBox(height: 16),
                                      const Text(
                                        'Your driver profile, vehicles, and trips are backed up to the cloud. You can restore them anytime.',
                                        style: TextStyle(
                                          color: Color(0xFF969696),
                                          fontSize: 13,
                                          height: 1.45,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else ...[
                                SizedBox(
                                  width: double.infinity,
                                  height: 52,
                                  child: OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      backgroundColor: const Color(0xFF18181A),
                                      side: const BorderSide(color: Color(0xFF333333)),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                    ),
                                    onPressed: _linkingProvider != null
                                        ? null
                                        : _linkWithGoogleOnboarding,
                                    child: _linkingProvider == 'google'
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Row(
                                            mainAxisAlignment: MainAxisAlignment.center,
                                            children: [
                                              SvgPicture.asset(
                                                'assets/icons/google_logo.svg',
                                                width: 18,
                                                height: 18,
                                              ),
                                              const SizedBox(width: 12),
                                              const Text(
                                                'Continue with Google',
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                                if (!kIsWeb &&
                                    defaultTargetPlatform ==
                                        TargetPlatform.iOS) ...[
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    height: 52,
                                    child: OutlinedButton(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: Colors.white,
                                        backgroundColor: const Color(
                                          0xFF18181A,
                                        ),
                                        side: const BorderSide(
                                          color: Color(0xFF333333),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                      ),
                                      onPressed: _linkingProvider != null
                                          ? null
                                          : _linkWithAppleOnboarding,
                                      child: _linkingProvider == 'apple'
                                          ? const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.apple,
                                                  size: 20,
                                                  color: Colors.white,
                                                ),
                                                SizedBox(width: 12),
                                                Text(
                                                  'Continue with Apple',
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    fontWeight:
                                                        FontWeight.w600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 20),
                                Center(
                                  child: TextButton(
                                    onPressed: _linkingProvider != null
                                        ? null
                                        : _openEmailLinkSheet,
                                    style: TextButton.styleFrom(
                                      foregroundColor: Colors.white70,
                                    ),
                                    child: const Text(
                                      'Continue with Email',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Center(
                                  child: TextButton(
                                    onPressed: () => Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => const SignInScreen(),
                                      ),
                                    ),
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFF9E9E9E),
                                    ),
                                    child: const Text(
                                      'Already have an account? Sign in',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                            // Keep the map mounted and loading before the route step.
                            // Back navigation and unit changes reuse its tiles/camera.
                            Visibility(
                              key: const ValueKey('onboarding-route-preview'),
                              visible: _step == 6,
                              maintainState: true,
                              child: Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF141414),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: const Color(0xFF2C2C2C),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    SampleDrivePreview(
                                      active: _step == 6,
                                      height: 218,
                                      showCaption: false,
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        18,
                                        8,
                                        10,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: _stat(
                                              'DISTANCE',
                                              unit.formatDistance(2.744),
                                            ),
                                          ),
                                          Expanded(
                                            child: _stat('TIME', '8 min'),
                                          ),
                                          Expanded(
                                            child: _stat(
                                              'AVG SPEED',
                                              unit.formatSpeed(21),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      child: Divider(
                                        color: Color(0xFF262626),
                                        height: 1,
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        16,
                                        8,
                                        8,
                                      ),
                                      child: _unitSelector(unit.system),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_step == 6) ...[
                              const SizedBox(height: 14),
                              const Center(
                                child: Text(
                                  'You can change units anytime in Settings.',
                                  style: TextStyle(
                                    color: Color(0xFF898989),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                            if (_step == 7) ...[
                              const Center(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: 24),
                                  child: Icon(
                                    Icons.my_location_rounded,
                                    color: Colors.white,
                                    size: 72,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              _option(
                                _locationGranted
                                    ? 'Location enabled'
                                    : 'Enable location',
                                'Used for trip recording. You can explore without it.',
                                Icons.location_on_rounded,
                                _locationGranted,
                                () {
                                  if (!_busy && !_locationGranted) {
                                    _requestLocation();
                                  }
                                },
                              ),
                              const SizedBox(height: 12),
                              _option(
                                _automaticTripsEnabled
                                    ? 'Automatic trips enabled'
                                    : 'Enable automatic trips',
                                _automaticTripsEnabled
                                    ? 'TripRank can detect drives in the background and notify you when recording starts and ends.'
                                    : 'Optional. Requires background location and motion access.',
                                Icons.auto_awesome_motion_rounded,
                                _automaticTripsEnabled,
                                () {
                                  if (!_busy && !_automaticTripsEnabled) {
                                    _enableAutomaticTrips();
                                  }
                                },
                              ),
                              const SizedBox(height: 20),
                              const Text(
                                'Start recording while parked, then keep your attention on the road.',
                                style: TextStyle(
                                  color: Color(0xFFB4B4B4),
                                  fontSize: 14,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            if (_step == 8) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF141414),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: const Color(0xFF292929),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        AvatarImage(
                                          avatarId: _avatar,
                                          size: 52,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                _name.text.trim().isEmpty
                                                    ? 'Driver'
                                                    : _name.text.trim(),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              const Text(
                                                'Profile complete',
                                                style: TextStyle(
                                                  color: Colors.white54,
                                                  fontSize: 12.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Icon(
                                          Icons.check_circle_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 20),
                                    const Divider(color: Color(0xFF292929)),
                                    const SizedBox(height: 20),
                                    const Text(
                                      'YOUR STARTING POINT',
                                      style: TextStyle(
                                        color: Colors.white60,
                                        fontSize: 11,
                                        letterSpacing: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _focusTitles[_focus ?? 0],
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _focusDescriptions[_focus ?? 0],
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 15,
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    const Divider(color: Color(0xFF292929)),
                                    const SizedBox(height: 12),
                                    _summaryDetail(
                                      'Your vehicle',
                                      _vehicle?.shortName ?? _ride ?? 'Car',
                                    ),
                                    if ((_vehicle?.nickname ?? '')
                                        .trim()
                                        .isNotEmpty)
                                      _summaryDetail(
                                        'Nickname',
                                        _vehicle!.nickname!.trim(),
                                      ),
                                    _summaryDetail(
                                      'Driving rhythm',
                                      _frequency ?? 'Not set',
                                    ),
                                    _summaryDetail(
                                      'Distance & speed',
                                      unit.isImperial
                                          ? 'Miles · mph'
                                          : 'Kilometres · km/h',
                                    ),
                                    _summaryDetail('Rankings', _country),
                                    _summaryDetail(
                                      'Trip detection',
                                      _automaticTripsEnabled
                                          ? 'Automatic'
                                          : 'Manual',
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 24),
                              const Text(
                                'Start with your first drive.',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _locationGranted
                                    ? 'Record while parked. Your route and insights will appear after your trip.'
                                    : 'Enable location when you’re ready to record. Your route and insights will appear after your trip.',
                                style: const TextStyle(
                                  color: Color(0xFFB4B4B4),
                                  fontSize: 14,
                                  height: 1.5,
                                ),
                              ),
                            ],
                            if (_error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: Color(0xFFFFB4AB),
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _step == 5 && _linkedEmail == null
                              ? const Color(0xFF222222)
                              : Colors.white,
                          foregroundColor: _step == 5 && _linkedEmail == null
                              ? Colors.white
                              : Colors.black,
                          disabledBackgroundColor: const Color(0xFF292929),
                          disabledForegroundColor: const Color(0xFF969696),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                            side: _step == 5 && _linkedEmail == null
                                ? const BorderSide(color: Color(0xFF333333))
                                : BorderSide.none,
                          ),
                        ),
                        onPressed: enabled
                            ? (_step == 4
                                  ? _saveIdentity
                                  : _step == 8
                                  ? _finish
                                  : _step == 7
                                  ? _prepareSummary
                                  : _step == 1
                                  ? _addVehicleDetails
                                  : _next)
                            : null,
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _step == 8
                                    ? 'Continue'
                                    : _step == 7
                                    ? (_locationGranted
                                          ? 'Continue'
                                          : 'Explore without location')
                                    : _step == 5 && _linkedEmail == null
                                    ? 'Skip for now'
                                    : 'Continue',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _frequencyChip(String label, bool selected) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _frequency = label);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Colors.white : const Color(0xCC151515),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? Colors.white : const Color(0xFF303030),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.fade,
          style: TextStyle(
            color: selected ? Colors.black : const Color(0xFFC5C5C5),
            fontSize: label == 'Occasionally' ? 11 : 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );

  Widget _unitSelector(UnitSystem selected) => Container(
    height: 46,
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xFF151515),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFF303030)),
    ),
    child: Row(
      children: [
        for (final option in UnitSystem.values)
          Expanded(
            child: Semantics(
              selected: selected == option,
              button: true,
              child: InkWell(
                onTap: () => ref.read(unitProvider.notifier).setUnit(option),
                borderRadius: BorderRadius.circular(13),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected == option
                        ? Colors.white
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Text(
                    option == UnitSystem.metric ? 'Kilometres' : 'Miles',
                    style: TextStyle(
                      color: selected == option ? Colors.black : Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _stat(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: Color(0xFF969696),
          fontSize: 10,
          letterSpacing: 1,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

// ─── Hero Welcome Page (Ultra-Clean Minimalist Gray & White) ─────────────────
class _HeroWelcomePage extends StatefulWidget {
  final VoidCallback onGetStarted;
  final VoidCallback onSignInTap;

  const _HeroWelcomePage({
    required this.onGetStarted,
    required this.onSignInTap,
  });

  @override
  State<_HeroWelcomePage> createState() => _HeroWelcomePageState();
}

class _HeroWelcomePageState extends State<_HeroWelcomePage> {
  Future<void> _openLegal(String url) async {
    try {
      final uri = Uri.parse(url);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: Stack(
      fit: StackFit.expand,
      children: [
        const Image(
          image: AssetImage('assets/images/triprank_hero_welcome.jpg'),
          fit: BoxFit.cover,
          alignment: Alignment.center,
          excludeFromSemantics: true,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x33000000),
                Colors.transparent,
                Color(0x22000000),
                Color(0xEE000000),
              ],
              stops: [0, 0.35, 0.68, 1],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Semantics(
                  label: 'TripRank',
                  child: const Image(
                    image: AssetImage('assets/icons/app_icon_glyph.png'),
                    width: 40,
                    height: 40,
                    excludeFromSemantics: true,
                  ),
                ),
                const SizedBox(height: 32),
                const Text(
                  'Make every\ndrive count.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 36,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -1,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      widget.onGetStarted();
                    },
                    child: const Text(
                      'Get Started',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Center(
                  child: TextButton(
                    onPressed: widget.onSignInTap,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      minimumSize: const Size(44, 44),
                    ),
                    child: const Text(
                      'Already have an account? Sign in',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                ),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => _openLegal(
                          'https://thecodingpm.github.io/privacy-policy/TripRankTerms.html',
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white60,
                        ),
                        child: const Text(
                          'Terms',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                      const Text('·', style: TextStyle(color: Colors.white54)),
                      TextButton(
                        onPressed: () => _openLegal(
                          'https://thecodingpm.github.io/privacy-policy/TripRank.html',
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white60,
                        ),
                        child: const Text(
                          'Privacy',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _OnboardingBackdrop extends StatelessWidget {
  const _OnboardingBackdrop();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0.72, -0.58),
              radius: 1.15,
              colors: [Color(0xFF242424), Color(0xFF101010), Colors.black],
              stops: [0, 0.46, 1],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x12000000), Color(0x52000000), Colors.black],
              stops: [0, 0.58, 1],
            ),
          ),
        ),
      ],
    ),
  );
}

class _OnboardingEmailLinkSheet extends ConsumerStatefulWidget {
  const _OnboardingEmailLinkSheet();

  @override
  ConsumerState<_OnboardingEmailLinkSheet> createState() =>
      _OnboardingEmailLinkSheetState();
}

class _OnboardingEmailLinkSheetState
    extends ConsumerState<_OnboardingEmailLinkSheet> {
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  bool _isLoading = false;
  String? _error;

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

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Please enter a valid email address');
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
      if (mounted) {
        Navigator.of(context).pop(email);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          if (e.code == 'email-already-in-use') {
            _error = 'This email is already in use by another account.';
          } else if (e.code == 'invalid-email') {
            _error = 'Invalid email address.';
          } else if (e.code == 'weak-password') {
            _error = 'Password is too weak.';
          } else {
            _error = e.message ?? 'Failed to link email. Try again.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Could not link account. Try again.';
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'LINK EMAIL ADDRESS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                  color: Colors.white70,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white54, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Use this email and password to recover your trips, cars, and rank on any new phone.',
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF969696),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _emailController,
            enabled: !_isLoading,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Enter your email',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0xFF1C1C1E),
              prefixIcon: const Icon(
                Icons.email_outlined,
                color: Colors.white54,
                size: 18,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF333333)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF333333)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            enabled: !_isLoading,
            obscureText: true,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Password (min 6 characters)',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0xFF1C1C1E),
              prefixIcon: const Icon(
                Icons.lock_outline,
                color: Colors.white54,
                size: 18,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF333333)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFF333333)),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFFF6868),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _isLoading ? null : _submit,
              child: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Text(
                      'Save & Connect',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

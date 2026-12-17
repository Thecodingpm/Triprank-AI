import 'dart:async';
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/maps/presentation/automotive_location_puck.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/services/location_region/location_region_service.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';
import 'package:trip_pulse_ai/ui/onboarding/hero_welcome_page.dart';
import 'package:trip_pulse_ai/ui/onboarding/vehicle_card.dart';
import 'package:trip_pulse_ai/ui/onboarding/country_leaderboard_preview.dart';
import 'package:trip_pulse_ai/ui/onboarding/sign_in_screen.dart';
import 'package:trip_pulse_ai/ui/onboarding/trip_card_preview.dart';
import 'package:trip_pulse_ai/ui/onboarding/profile_build_ring.dart';
import 'package:trip_pulse_ai/ui/onboarding/celebration_reveal.dart';
import 'package:trip_pulse_ai/ui/onboarding/score_reveal.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';
import 'package:trip_pulse_ai/ui/onboarding/onboarding_countries.dart';
import 'package:trip_pulse_ai/ui/premium_screen/paywall_v2_view.dart';
import 'package:trip_pulse_ai/ui/vehicle/add_vehicle_screen.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';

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

  /// The step number actually shown in the header. The vehicle-details
  /// screen (pushed separately, outside _step) always displays as step 2,
  /// so everything from Frequency onward is one ahead of its own _step.
  int get _displayStep => _step >= 2 ? _step + 1 : _step;
  String? _ride;
  String _avatar = avatarIds.first;
  String? _customAvatarPath;
  List<CarMarkerOption> _carOptions = const [CarMarkerOption.defaultOption];
  CarMarkerOption _selectedCarMarker = CarMarkerOption.defaultOption;
  String? _frequency;
  int? _goal;
  final _name = TextEditingController();
  String? _countryCode;
  String _country = '';
  bool _countryManuallySet = false;
  bool _busy = false;
  bool _buildingProfile = false;
  int _checklistDoneCount = 0;
  int _checklistActiveIndex = -1;
  Vehicle? _vehicle;
  bool _locationGranted = false;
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
  static const _goalTitles = [
    'Save on insurance',
    'Drive safer',
    'Compete with friends',
    'Just track my trips',
  ];
  static const _goalDescriptions = [
    'Many insurers reward low-risk drivers. Build a score you can point to.',
    'Get feedback after every trip so risky habits don’t stick around.',
    'Climb the leaderboard and challenge drivers near you.',
    'Keep a simple log of your routes, distance and time.',
  ];
  static const _goalIcons = [
    Icons.savings_rounded,
    Icons.shield_rounded,
    // Leaderboard instead of a generic trophy — ties directly to the
    // app's own ranking feature rather than reading as stock clipart.
    Icons.leaderboard_rounded,
    Icons.route_rounded,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.startAtProfileSetup) _step = 1;
    _restore();
    _checkLocationPermission();
    _refineCountryFromGps();
  }

  /// Phone region (locale) is a formatting preference, not a location — on
  /// devices without a matching locale variant (e.g. no "English (Pakistan)"
  /// option) it silently guesses the wrong country. If location permission
  /// is already granted, correct the guess with real GPS data. No permission
  /// prompt is triggered here — this only acts when access already exists.
  Future<void> _refineCountryFromGps({bool requestPermission = false}) async {
    try {
      var permission = await Geolocator.checkPermission();
      if (requestPermission && permission == LocationPermission.denied) {
        // By the time the country step is reached, the screen's own
        // subtitle ("Used for your country leaderboard...") has already
        // told the user why — asking for location right here, instead of
        // only at the later dedicated location step, is what actually
        // fixes a wrong locale-based guess instead of just explaining it.
        permission = await Geolocator.requestPermission();
      }
      final granted =
          permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
      if (!granted) return;
      final location = await LocationRegionService().detectLocation();
      if (location == null || location.countryCode.isEmpty) return;
      if (!mounted || _countryManuallySet) return;
      final match = _findCountryByCode(location.countryCode);
      setState(() {
        _country = match?['name'] ?? location.country;
        _countryCode = match?['code'] ?? location.countryCode;
      });
    } catch (_) {
      // GPS unavailable — keep the locale-based guess
    }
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
    final carResults = await Future.wait([
      CarMarkerCatalog.loadAvailable(),
      CarMarkerCatalog.getSelected(),
    ]);
    final loadedCars = carResults[0] as List<CarMarkerOption>;
    final selectedCar = carResults[1] as CarMarkerOption;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _carOptions = loadedCars;
      _selectedCarMarker = selectedCar;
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
      _frequency ??= prefs.getString('onboarding_driving_frequency');
      _goal ??= prefs.getInt('onboarding_goal');
      _linkedEmail = service.linkedEmail;
      if (_goal != null && (_goal! < 0 || _goal! > 3)) _goal = null;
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
    }
  }

  @override
  void dispose() {
    _nameDebounce?.cancel();
    _name.dispose();
    super.dispose();
  }

  void _next() {
    setState(() {
      _error = null;
      _step++;
    });
    if (_step == 3 && !_countryManuallySet) {
      _refineCountryFromGps(requestPermission: true);
    }
  }

  void _goBackAStep() {
    setState(() => _step--);
  }

  // No Continue button on the score-reveal step — the hold IS the action,
  // so once it's done, finish onboarding on its own after enough of a
  // pause to actually read the revealed score.
  void _onScoreRevealed() {
    Future.delayed(const Duration(milliseconds: 2600), () {
      if (mounted && _step == 10 && !_busy) _finish();
    });
  }

  // Continue button handler for steps with no real async work: a brief
  // held/loading state so the tap reads as acknowledged instead of an
  // instant cut, matching the delay already used for other micro-interactions
  // in this screen. _busy also disables the button for the duration, so this
  // can't double-fire.
  Future<void> _advance() async {
    if (_busy) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (!mounted) return;
    setState(() => _busy = false);
    _next();
  }

  Future<void> _pickCustomAvatar() async {
    HapticFeedback.selectionClick();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: const Color(0xFF171717),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(
                  Icons.photo_library_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  'Choose from library',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_rounded,
                  color: Colors.white,
                ),
                title: const Text(
                  'Take a photo',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    final image = await ImagePicker().pickImage(
      source: source,
      imageQuality: 86,
      maxWidth: 1200,
      maxHeight: 1200,
    );
    if (!mounted || image == null) return;
    setState(() => _customAvatarPath = image.path);
  }

  Future<void> _addVehicleDetails() async {
    final vehicleType = _ride;
    if (vehicleType == null) return;
    // Always step 2: it comes right after "What do you drive most?" and
    // right before whatever _step==2 turns out to be once we return.
    final vehicle = await AddVehicleScreen.push(
      context,
      vehicleType: vehicleType,
      progress: 2 / 10,
      stepLabel: '02 / 11',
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

  Future<String?> _persistProfile() async {
    final service = ref.read(userProfileServiceProvider);
    // Sign in with Apple already supplied the user's identity, so never ask
    // for a name again: use Apple's name if usable, else generate one.
    if (service.isLinkedToApple) {
      final seed = _name.text.trim().isNotEmpty
          ? _name.text.trim()
          : FirebaseAuth.instance.currentUser?.displayName;
      _name.text = await service.resolveAutoDisplayName(seed);
    }
    final name = _name.text.trim();
    final validation = UserProfileService.nameValidationError(name);
    if (validation != null) throw StateError(validation);

    await service.ensureAuthenticated();
    final previous = await service.getLocation();
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString('onboarding_vehicle_type', _ride!),
      // "driving_focus" predates the goal step below replacing it as the
      // single "why are you here" question — kept under its old key/param
      // name so the backend schema and any already-synced profiles don't
      // need a migration.
      prefs.setInt('onboarding_driving_focus', _goal ?? 0),
      prefs.setString('onboarding_driving_frequency', _frequency!),
    ]);

    await service.saveDisplayName(name);
    String? avatarUploadWarning;
    if (_customAvatarPath != null) {
      try {
        _avatar = await service.saveCustomAvatar(File(_customAvatarPath!));
      } catch (_) {
        avatarUploadWarning =
            'Your profile was saved, but the custom image could not be uploaded yet.';
      }
    }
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
        drivingFocus: _goal ?? 0,
        drivingFrequency: _frequency!,
      ),
      CarMarkerCatalog.setSelected(_selectedCarMarker),
      service.saveCarMarkerId(_selectedCarMarker.id),
    ]);
    ref.invalidate(selectedCarMarkerProvider);
    return avatarUploadWarning;
  }

  Future<void> _requestLocation() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var status = await Permission.locationWhenInUse.status;
      // iOS shows its system permission prompt exactly once per install —
      // once denied, calling .request() again just silently returns denied
      // with no dialog at all, which reads as "the button doesn't do
      // anything". Detect that case and send them to Settings instead of
      // retrying a request that can never succeed.
      if (status.isPermanentlyDenied) {
        if (mounted) setState(() => _busy = false);
        if (!mounted) return;
        final openSettings = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: const Color(0xFF141414),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: const BorderSide(color: Color(0xFF303030)),
            ),
            title: const Text(
              'Location is off for TripRank',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: const Text(
              'You turned this off earlier, so iOS won’t ask again here — open Settings to turn it back on.',
              style: TextStyle(color: Color(0xFFC2C2C2), height: 1.5),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text(
                  'Not now',
                  style: TextStyle(color: Color(0xFFAAAAAA)),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Open Settings'),
              ),
            ],
          ),
        );
        if (openSettings == true) await openAppSettings();
        final refreshed = await Permission.locationWhenInUse.status;
        if (mounted) {
          setState(() => _locationGranted = refreshed.isGranted);
        }
        return;
      }
      status = await Permission.locationWhenInUse.request();
      if (status.isGranted) {
        final location = await LocationRegionService().detectLocation();
        if (location != null) {
          // Trust real GPS over the earlier locale-based guess, unless the
          // user already picked their own country on the country step.
          if (!_countryManuallySet && location.countryCode.isNotEmpty) {
            final match = _findCountryByCode(location.countryCode);
            if (mounted) {
              setState(() {
                _country = match?['name'] ?? location.country;
                _countryCode = match?['code'] ?? location.countryCode;
              });
            } else {
              _country = match?['name'] ?? location.country;
              _countryCode = match?['code'] ?? location.countryCode;
            }
          }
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

  Future<void> _prepareSummary() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _buildingProfile = true;
      _checklistDoneCount = 0;
      _checklistActiveIndex = -1;
    });
    try {
      // The dedicated progress screen owns all profile persistence. Earlier
      // onboarding steps now advance immediately and keep their values in
      // memory, so network latency never makes a Continue button look stuck.
      final results = await Future.wait<Object?>([
        _runProfileBuildAnimation(4),
        _persistProfile(),
      ]);
      if (!mounted) return;
      final avatarUploadWarning = results[1] as String?;
      // Flip off the checklist screen and advance in the same frame, so
      // the step-8 UI never has a chance to flash back up in between.
      setState(() {
        _busy = false;
        _buildingProfile = false;
        _step = 9;
      });
      if (avatarUploadWarning != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(avatarUploadWarning)));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _buildingProfile = false;
          _error = _nameFailure(error);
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
  // Lengthened from the original 1.5/1.1/1.9/1.0s — the whole sequence
  // read as too quick to feel like real work was happening.
  static const _checklistSpinDurations = [
    Duration(milliseconds: 2100),
    Duration(milliseconds: 1600),
    Duration(milliseconds: 2700),
    Duration(milliseconds: 1400),
  ];
  static const _profileBuildInitialPause = Duration(milliseconds: 900);
  static const _profileBuildItemPause = Duration(milliseconds: 600);

  // The ring's own fill timer is matched to this exact total — the sum of
  // every delay _runProfileBuildAnimation actually awaits below (the
  // initial pause, each item's spin, and each item's settle pause) — so it
  // reaches 100% in step with the checklist finishing, instead of either
  // one drifting from the other.
  static final Duration _profileBuildTotalDuration = Duration(
    milliseconds:
        _profileBuildInitialPause.inMilliseconds +
        _checklistSpinDurations.fold<int>(
          0,
          (sum, d) =>
              sum + d.inMilliseconds + _profileBuildItemPause.inMilliseconds,
        ),
  );

  Future<void> _runProfileBuildAnimation(int itemCount) async {
    // A brief pause before the first tick, so the screen reads as "about to
    // start working" rather than ticking the instant it appears.
    await Future<void>.delayed(_profileBuildInitialPause);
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
      await Future<void>.delayed(_profileBuildItemPause);
    }
    HapticFeedback.mediumImpact();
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
                        color: reached ? Colors.white : const Color(0xFF6B6B6B),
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
    final done = _checklistDoneCount >= items.length;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          Expanded(
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(height: 24),
                    ProfileBuildRing(
                      done: done,
                      duration: _profileBuildTotalDuration,
                    ),
                    const SizedBox(height: 28),
                    Text(
                      done ? 'Your profile is ready' : 'Building your profile',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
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
      await prefs.setInt('onboarding_driving_focus', _goal ?? 0);
      await prefs.setString('onboarding_driving_frequency', _frequency!);
      if (_goal != null) await prefs.setInt('onboarding_goal', _goal!);
      await ref.read(userProfileServiceProvider).saveVehicleType(_ride!);
      await ref
          .read(userProfileServiceProvider)
          .saveOnboardingPreferences(
            drivingFocus: _goal ?? 0,
            drivingFrequency: _frequency!,
          );
      await ref.read(userProfileServiceProvider).markSetupDone();
      if (!mounted) return;
      // Ask for notification permission here, unconditionally — this is the
      // only onboarding step every user reaches, so it's what actually gets
      // their device registered for push (friend requests, Drive Together
      // invites/ready alerts, etc). A no-op if already granted/denied
      // earlier (e.g. via the Auto-Detect Drives step).
      try {
        await ref.read(notificationServiceProvider).requestPermission();
      } catch (_) {}
      if (!mounted) return;
      // Hard paywall: require an active subscription or free trial after onboarding.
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
                return PaywallV2View(
                  allowDismiss: kPaywallTestDismissBuild,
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
    // The source list also carries broader UN region groupings — "Africa",
    // "Americas", even a literal "world" — alongside real countries, left
    // over from whatever this list was originally built for. None of those
    // are a real answer to "which country do I rank in", and none can ever
    // have a flag, so they're filtered out here rather than shown as
    // confusing, flag-less options.
    final realCountries = onboardingCountries
        .where((c) => flagEmojiForCode(c['code']) != null)
        .toList();
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141414),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        var query = '';
        return StatefulBuilder(
          builder: (context, update) {
            final trimmedQuery = query.trim().toLowerCase();
            final items =
                realCountries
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
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Your country',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: TextField(
                        autofocus: true,
                        cursorColor: Colors.white,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Search countries',
                          hintStyle: const TextStyle(color: Color(0xFF777777)),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            color: Color(0xFF8A8A8A),
                          ),
                          filled: true,
                          fillColor: const Color(0xFF202020),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onChanged: (value) => update(() => query = value),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Divider(color: Color(0xFF262626)),
                    Expanded(
                      child: ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          final flag = flagEmojiForCode(items[i]['code']);
                          final isSel = items[i]['code'] == _countryCode;
                          return ListTile(
                            leading: Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Color(0xFF1D1D1D),
                              ),
                              child: Text(
                                flag!,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontFamilyFallback: flagFontFallback,
                                ),
                              ),
                            ),
                            title: Text(
                              items[i]['name']!,
                              style: TextStyle(
                                color: isSel
                                    ? Colors.white
                                    : const Color(0xFFE8E8E6),
                                fontWeight: isSel
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            trailing: isSel
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                  )
                                : null,
                            onTap: () => Navigator.pop(context, items[i]),
                          );
                        },
                      ),
                    ),
                  ],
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
        _countryManuallySet = true;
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
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFF232323)
                  : const Color(0xFF111111),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? Colors.white : const Color(0xFF303030),
                width: selected ? 1.4 : 1,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.06),
                        blurRadius: 20,
                        spreadRadius: -6,
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.14)
                        : Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Colors.white, size: 22),
                ),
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
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? Colors.white : const Color(0xFF626262),
                      width: 1.6,
                    ),
                  ),
                  child: AnimatedScale(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutBack,
                    scale: selected ? 1 : 0,
                    child: Container(
                      width: 11,
                      height: 11,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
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

  /// A single permission ask, shown as a tappable card — a checkmark once
  /// granted, a chevron until then. Not a selectable list tile: there's
  /// only one thing to do, so a radio-style choice row never fit it.
  Widget _permissionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool done,
    required VoidCallback? onTap,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: done ? const Color(0xFF1B1B1B) : const Color(0xFF111111),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: done
                ? Colors.white.withValues(alpha: 0.3)
                : const Color(0xFF303030),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: done ? 0.14 : 0.06),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 14),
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
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFFAAAAAA),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              done ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
              color: done ? Colors.white : const Color(0xFF666666),
              size: 22,
            ),
          ],
        ),
      ),
    ),
  );

  /// One row of the "What's your goal?" list — full-width, with a
  /// checkmark circle that fills in solid once selected. Matches the
  /// pattern real goal-selection screens use (a row list with a clear
  /// check state), rather than a grid that squeezed title + description
  /// into a cramped half-width card.
  Widget _goalRow(int i) {
    final selected = _goal == i;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _goal = i);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: selected
                    ? const Color(0xFF1E1E1E)
                    : const Color(0xFF111111),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? Colors.white : const Color(0xFF2E2E2E),
                  width: selected ? 1.4 : 1,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.white.withValues(alpha: 0.06),
                          blurRadius: 18,
                          spreadRadius: -6,
                        ),
                      ]
                    : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.16)
                          : Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(_goalIcons[i], color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _goalTitles[i],
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _goalDescriptions[i],
                          style: const TextStyle(
                            color: Color(0xFFAAAAAA),
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 24,
                    height: 24,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? Colors.white : Colors.transparent,
                      border: Border.all(
                        color: selected
                            ? Colors.white
                            : const Color(0xFF555555),
                        width: 1.6,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.black,
                            size: 16,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Cross-fades between screens (hero -> steps -> building-profile ->
    // summary) instead of hard-cutting, keyed by whichever "mode" is
    // currently showing.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 420),
      // Zero on purpose, not just short: any nonzero overlap meant the
      // outgoing screen was still visible, even briefly, underneath the
      // next one fading in. Usually unnoticeable with plain text, but very
      // noticeable when the leaving screen has a bright white checkmark on
      // it (the celebration screen) — a shorter-but-nonzero reverse
      // duration cut it down but didn't remove it. The outgoing screen now
      // disappears instantly the moment the switch happens; only the
      // incoming one animates.
      reverseDuration: Duration.zero,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        children: [...previousChildren, ?currentChild],
      ),
      child: KeyedSubtree(
        key: ValueKey(_buildingProfile ? 'building-profile' : 'step-$_step'),
        child: _buildStepContent(context),
      ),
    );
  }

  Widget _buildStepContent(BuildContext context) {
    if (_step == 0) {
      return HeroWelcomePage(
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
      'What do you drive most?',
      'How often do you drive?',
      'Where are you driving?',
      'Save your account',
      'See every drive clearly.',
      'Ready to record.',
      'What’s your goal?',
      'Your driver profile',
      '${_name.text.trim().isEmpty ? 'Driver' : _name.text.trim()}, you’re ready.',
      'Your projected score',
    ];
    final descriptions = [
      '',
      'We’ll personalize your trips, scores, and dashboard for your vehicle.',
      'We’ll use this to compare your stats with similar drivers.',
      'For your country leaderboard and regional rankings.',
      'Back up your drives, rankings, and vehicle stats across all devices.',
      'Distance, time, and speed — tracked for every drive.',
      'Location lets TripRank record your route, speed and distance.',
      'One more thing, so we can tailor your insights.',
      'Choose a name and image for your trips, rankings, and friends.',
      'Your preferences are saved. Here’s where to begin.',
      'Based on what you just told us.',
    ];
    final appleManagedName = ref
        .read(userProfileServiceProvider)
        .isLinkedToApple;
    final enabled =
        !_busy &&
        switch (_step) {
          1 => _ride != null,
          2 => _frequency != null,
          3 => _country.isNotEmpty,
          7 => _goal != null,
          8 =>
            appleManagedName ||
                (UserProfileService.nameValidationError(_name.text) == null &&
                    !_checkingName &&
                    _nameAvailable != false),
          _ => true,
        };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy) _goBackAStep();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            const Positioned.fill(child: _OnboardingBackdrop()),
            if (_step == 9) const Positioned.fill(child: EmbersLayer()),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        IconButton(
                          onPressed: _busy ? null : _goBackAStep,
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
                              value: _displayStep / 10,
                              minHeight: 3,
                              color: Colors.white,
                              backgroundColor: const Color(0xFF292929),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          '${_displayStep.toString().padLeft(2, '0')} / 11',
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
                            if (_step == 9)
                              CelebrationHeadline(
                                text: titles[_step],
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -1,
                                  height: 1.15,
                                ),
                              )
                            else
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
                            if (_step == 1)
                              Row(
                                children: [
                                  for (final (i, (title, subtitle, isCar))
                                      in const [
                                        (
                                          'Car',
                                          'Personalize your everyday drives',
                                          true,
                                        ),
                                        (
                                          'Motorbike',
                                          'Track every ride on two wheels',
                                          false,
                                        ),
                                      ].indexed) ...[
                                    if (i > 0) const SizedBox(width: 12),
                                    Expanded(
                                      child: VehicleCard(
                                        title: title,
                                        subtitle: subtitle,
                                        isCar: isCar,
                                        selected: _ride == title,
                                        onTap: () =>
                                            setState(() => _ride = title),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            if (_step == 1) ...[
                              const SizedBox(height: 20),
                              const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.tune_rounded,
                                    size: 14,
                                    color: Color(0xFF6E6E6E),
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'You can add more vehicles later',
                                    style: TextStyle(
                                      color: Color(0xFF8A8A8A),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            // How often someone drives, split out onto its
                            // own screen so it reads as a real question
                            // rather than an addendum to "what's your goal"
                            // — and so its payoff (the projected score
                            // range) has a single clear question to point to.
                            if (_step == 2) ...[
                              _option(
                                'Daily',
                                'Most days, like a commute or regular errands.',
                                Icons.today_rounded,
                                _frequency == 'Daily',
                                () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _frequency = 'Daily');
                                },
                              ),
                              _option(
                                'Weekly',
                                'A few times a week.',
                                Icons.date_range_rounded,
                                _frequency == 'Weekly',
                                () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _frequency = 'Weekly');
                                },
                              ),
                              _option(
                                'Occasionally',
                                'Less often — road trips, visits, or as needed.',
                                Icons.event_available_rounded,
                                _frequency == 'Occasionally',
                                () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _frequency = 'Occasionally');
                                },
                              ),
                            ],

                            if (_step == 3) ...[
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
                                            child: () {
                                              final flag = flagEmojiForCode(
                                                _countryCode,
                                              );
                                              return flag != null
                                                  ? Text(
                                                      flag,
                                                      style: const TextStyle(
                                                        fontSize: 24,
                                                        fontFamilyFallback:
                                                            flagFontFallback,
                                                      ),
                                                    )
                                                  : const Icon(
                                                      Icons.public_rounded,
                                                      color: Colors.white,
                                                      size: 24,
                                                    );
                                            }(),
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
                                                    fontWeight: FontWeight.w700,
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
                              const SizedBox(height: 20),
                              CountryLeaderboardPreview(
                                country: _country,
                                countryCode: _countryCode,
                              ),
                            ],
                            if (_step == 4) ...[
                              if (_linkedEmail != null) ...[
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(22),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF141414),
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: const Color(
                                        0xFF2ECC71,
                                      ).withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: const Color(
                                                0xFF2ECC71,
                                              ).withValues(alpha: 0.15),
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
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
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
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 16),
                                      const Divider(
                                        color: Color(0xFF262626),
                                        height: 1,
                                      ),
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
                                      side: const BorderSide(
                                        color: Color(0xFF333333),
                                      ),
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
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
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
                                                    fontWeight: FontWeight.w600,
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
                            // No score here (that's "Your projected score",
                            // a dedicated step later, personalised from the
                            // user's own answers — this screen would only
                            // undercut that moment) and no invented factors
                            // like "smooth braking" that don't correspond
                            // to anything the user has done yet. Just the
                            // one thing onboarding doesn't show anywhere
                            // else: what a finished drive's numbers look
                            // like, with the Miles/Kilometres choice living
                            // inside this same card so picking one visibly
                            // changes the numbers right there, instead of
                            // floating disconnected underneath.
                            if (_step == 5) ...[
                              TripCardPreview(
                                active: _step == 5,
                                countryCode: _countryCode,
                              ),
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
                            if (_step == 6) ...[
                              const SizedBox(height: 20),
                              _permissionCard(
                                icon: Icons.location_on_rounded,
                                title: _locationGranted
                                    ? 'Location enabled'
                                    : 'Enable location',
                                subtitle:
                                    'Used for trip recording. You can explore without it.',
                                done: _locationGranted,
                                onTap: _locationGranted || _busy
                                    ? null
                                    : _requestLocation,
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
                            // A full-width row list, not a grid — cramming
                            // title + description into a half-width card
                            // forced awkward text wrapping. Real goal-select
                            // screens (checked a handful for reference)
                            // consistently use full-width rows with a
                            // checkmark, not a grid of squares.
                            if (_step == 7)
                              for (var i = 0; i < _goalTitles.length; i++)
                                _goalRow(i),
                            if (_step == 8) ...[
                              Center(
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 2,
                                        ),
                                      ),
                                      child: ClipOval(
                                        child: _customAvatarPath != null
                                            ? Image.file(
                                                File(_customAvatarPath!),
                                                width: 88,
                                                height: 88,
                                                fit: BoxFit.cover,
                                              )
                                            : AvatarImage(
                                                avatarId: _avatar,
                                                size: 88,
                                              ),
                                      ),
                                    ),
                                    Positioned(
                                      right: -6,
                                      bottom: -2,
                                      child: Semantics(
                                        button: true,
                                        label: 'Add your own profile image',
                                        child: InkWell(
                                          onTap: _busy
                                              ? null
                                              : _pickCustomAvatar,
                                          customBorder: const CircleBorder(),
                                          child: Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: Colors.white,
                                              border: Border.all(
                                                color: Colors.black,
                                                width: 3,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.add_a_photo_rounded,
                                              color: Colors.black,
                                              size: 16,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Center(
                                child: TextButton(
                                  onPressed: _busy ? null : _pickCustomAvatar,
                                  child: Text(
                                    _customAvatarPath == null
                                        ? 'Add your own image'
                                        : 'Change image',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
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
                                      onTap: () => setState(() {
                                        _customAvatarPath = null;
                                        _avatar = avatarIds[i];
                                      }),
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
                              Row(
                                children: [
                                  Text(
                                    'MAP CAR',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.5,
                                      ),
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _selectedCarMarker.displayName,
                                    style: const TextStyle(
                                      color: Color(0xFFE0B556),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 68,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _carOptions.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 10),
                                  itemBuilder: (context, i) {
                                    final option = _carOptions[i];
                                    final selected =
                                        option.id == _selectedCarMarker.id;
                                    return GestureDetector(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setState(
                                          () => _selectedCarMarker = option,
                                        );
                                      },
                                      child: Container(
                                        width: 68,
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF141519),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: selected
                                                ? const Color(0xFFE0B556)
                                                : const Color(0xFF282828),
                                            width: selected ? 2 : 1,
                                          ),
                                        ),
                                        child: Center(
                                          child: option.isDefault
                                              ? const AutomotiveLocationPuck(
                                                  size: 34,
                                                )
                                              : Image.asset(
                                                  option.assetPath!,
                                                  fit: BoxFit.contain,
                                                  errorBuilder: (_, _, _) =>
                                                      const Icon(
                                                        Icons
                                                            .directions_car_filled_rounded,
                                                        color: Colors.white70,
                                                        size: 26,
                                                      ),
                                                ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 18),
                              if (appleManagedName)
                                const Center(
                                  child: Text(
                                    'Signed in with Apple. We’ll use your Apple details — you can change your display name later in Profile.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: Color(0xFFB4B4B4),
                                      fontSize: 13,
                                      height: 1.5,
                                    ),
                                  ),
                                )
                              else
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
                                    textCapitalization:
                                        TextCapitalization.words,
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
                            if (_step == 9) ...[
                              const Center(
                                child: PopInIcon(icon: Icons.check_rounded),
                              ),
                              const SizedBox(height: 20),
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
                                                overflow: TextOverflow.ellipsis,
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
                                      _goalTitles[_goal ?? 0],
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      _goalDescriptions[_goal ?? 0],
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
                                      'Location',
                                      _locationGranted ? 'Enabled' : 'Not set',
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
                    if (_step == 10)
                      Builder(
                        builder: (context) {
                          final (low, high) = _projectedScoreBounds();
                          return Center(
                            child: ScoreRevealCard(
                              low: low,
                              high: high,
                              description:
                                  '${_vehicle?.shortName ?? _ride ?? 'Drivers'} who drive ${(_frequency ?? 'often').toLowerCase()} typically land in this range within two weeks of tracking.',
                              onRevealed: _onScoreRevealed,
                            ),
                          );
                        },
                      )
                    else
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _step == 4 && _linkedEmail == null
                                ? const Color(0xFF222222)
                                : Colors.white,
                            foregroundColor: _step == 4 && _linkedEmail == null
                                ? Colors.white
                                : Colors.black,
                            disabledBackgroundColor: const Color(0xFF292929),
                            disabledForegroundColor: const Color(0xFF969696),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: _step == 4 && _linkedEmail == null
                                  ? const BorderSide(color: Color(0xFF333333))
                                  : BorderSide.none,
                            ),
                          ),
                          onPressed: enabled
                              ? (_step == 8
                                    ? _prepareSummary
                                    : _step == 1
                                    ? _addVehicleDetails
                                    : _advance)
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
                                  _step == 6
                                      ? (_locationGranted
                                            ? 'Continue'
                                            : 'Explore without location')
                                      : _step == 4 && _linkedEmail == null
                                      ? 'Skip for now'
                                      : _step == 1 && _ride != null
                                      ? 'Continue with $_ride'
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
            // The "you're ready" screen's reveal — the screen appears out
            // of a flash instead of just fading in, on top of everything
            // else, once, as this step first appears.
            if (_step == 9) const Positioned.fill(child: FlashOverlay()),
          ],
        ),
      ),
    );
  }

  // Illustrative only — not a predictive model. Nudges a base range using
  // what the user already told us in steps 1 and 4, so onboarding's payoff
  // screen feels personalized without collecting anything new.
  (int, int) _projectedScoreBounds() {
    final base = _ride == 'Motorbike' ? 70 : 68;
    final bonus = switch (_frequency) {
      'Daily' => 14,
      'Weekly' => 9,
      _ => 5,
    };
    final high = (base + bonus).clamp(0, 100);
    return (base, high);
  }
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
            cursorColor: Colors.white,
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
            cursorColor: Colors.white,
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

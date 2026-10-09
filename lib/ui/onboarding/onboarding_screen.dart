import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/services/location_region/location_region_service.dart';
import 'package:trip_pulse_ai/ui/onboarding/sign_in_screen.dart';
import 'package:trip_pulse_ai/ui/onboarding/sample_drive_preview.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';
import 'package:trip_pulse_ai/ui/onboarding/onboarding_countries.dart';
import 'package:trip_pulse_ai/ui/premium_screen/enroad_paywall_view.dart';
import 'package:trip_pulse_ai/ui/premium_screen/subscription_setup_view.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  int _step = 0;
  String? _ride;
  String _avatar = avatarIds.first;
  int? _focus;
  final _name = TextEditingController();
  String? _countryCode;
  String _country = '';
  bool _busy = false;
  bool _locationGranted = false;
  String? _error;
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
    _restore();
  }

  Future<void> _restore() async {
    final service = ref.read(userProfileServiceProvider);
    final name = await service.getDisplayName();
    final location = await service.getLocation();
    final avatar = await service.getAvatarId();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      if (_name.text.isEmpty) _name.text = name;
      _avatar = avatar ?? avatarIds.first;
      _country = location['country'] ?? '';
      _countryCode = location['countryCode'];
      _ride = prefs.getString('onboarding_vehicle_type');
      _focus = prefs.getInt('onboarding_driving_focus');
      if (_focus != null && (_focus! < 0 || _focus! > 2)) _focus = null;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next() => setState(() {
    _error = null;
    _step++;
  });

  Future<void> _saveIdentity() async {
    final name = _name.text.trim();
    if (name.length < 2 || name.length > 20) {
      setState(() => _error = 'Choose a name with 2–20 characters.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final service = ref.read(userProfileServiceProvider);
      try {
        await service.ensureAuthenticated();
      } catch (_) {
        /* Local setup remains available offline. */
      }
      if (!await service.isNameAvailable(name)) {
        if (mounted) {
          setState(() => _error = 'That name is taken. Try another.');
        }
        return;
      }
      await service.saveDisplayName(name);
      await service.saveAvatarId(_avatar);
      final previous = await service.getLocation();
      await service.saveLocation(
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
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_vehicle_type', _ride!);
      await prefs.setInt('onboarding_driving_focus', _focus!);
      await service.saveVehicleType(_ride!);
      if (mounted) _next();
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not save your setup. Please try again.');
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

  Future<void> _finish() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(userProfileServiceProvider).markSetupDone();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_vehicle_type', _ride!);
      await prefs.setInt('onboarding_driving_focus', _focus!);
      await ref.read(userProfileServiceProvider).saveVehicleType(_ride!);
      // This flow owns the first offer; avoid a duplicate dashboard paywall.
      await prefs.setBool('has_seen_first_launch_paywall', true);
      if (!mounted) return;
      final replay =
          GoRouterState.of(context).uri.queryParameters['replay'] == 'true';
      if (!replay && !ref.read(revenueCatServiceProvider).isPremium) {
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
                final access = offerRef.watch(revenueCatServiceProvider);
                if (access.isPremium) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (offerContext.mounted && ModalRoute.of(offerContext)?.isCurrent == true) {
                      Navigator.of(offerContext).pop();
                    }
                  });
                }
                if (access.status == RCStatus.loading || access.isPremium) {
                  return SubscriptionSetupView(
                    onClose: () => Navigator.of(offerContext).pop(),
                  );
                }
                if (access.status == RCStatus.error) {
                  return SubscriptionSetupView(
                    onRetry: () => offerRef.read(revenueCatServiceProvider.notifier).retryAccessCheck(),
                    onClose: () => Navigator.of(offerContext).pop(),
                  );
                }
                return EnroadPaywallView(
                  allowDismiss: true,
                  onClose: () => Navigator.of(offerContext).pop(),
                );
              },
            ),
          ),
        );
      }
      if (mounted) {
        context.go(switch (_focus) {
          1 => '/analytics',
          2 => '/leaderboard',
          _ => '/',
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not finish setup. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseCountry() async {
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF121216),
      builder: (context) {
        var query = '';
        return StatefulBuilder(
          builder: (context, update) {
            final items = onboardingCountries
                .where(
                  (c) => c['name']!.toLowerCase().contains(query.toLowerCase()),
                )
                .toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * .78,
                child: Padding(
                  padding: const EdgeInsets.all(24),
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
    hintStyle: const TextStyle(color: Color(0xFF9696A2)),
    filled: true,
    fillColor: const Color(0xFF17171C),
    contentPadding: const EdgeInsets.all(18),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Color(0xFF383840)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Color(0xFF383840)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: const BorderSide(color: Colors.white, width: 2),
    ),
  );

  Widget _card() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF242430), Color(0xFF111115)],
      ),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: const Color(0xFF41414B)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.route_rounded, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Text(
              'TRIPRANK / DRIVER CARD',
              style: TextStyle(
                color: Color(0xFFB4B4C0),
                fontSize: 10,
                letterSpacing: 1.4,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          _name.text.trim().isEmpty ? 'Your next chapter' : _name.text.trim(),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${_ride ?? 'Choose your ride'} · ${_country.isEmpty ? 'Your country' : _country}',
          style: const TextStyle(color: Color(0xFFB4B4C0), fontSize: 14),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            const Icon(Icons.north_east_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _focus == null
                    ? 'Made for your journey'
                    : _focusTitles[_focus!],
                style: const TextStyle(color: Colors.white, fontSize: 14),
              ),
            ),
          ],
        ),
      ],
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
        color: selected ? const Color(0xFF23232B) : const Color(0xFF111115),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: selected ? Colors.white : const Color(0xFF303038),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(onTap),
          child: Padding(
            padding: const EdgeInsets.all(20),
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
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        description,
                        style: const TextStyle(
                          color: Color(0xFFAAAAB8),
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
                  color: selected ? Colors.white : const Color(0xFF62626C),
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
    if (_step == 0) {
      return _HeroWelcomePage(
        onGetStarted: _next,
        onSignInTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const SignInScreen())),
      );
    }
    final unit = ref.watch(unitProvider);
    final titles = [
      '',
      'Your ride. Your story.',
      'What brings you here?',
      'Make it yours.',
      'Every drive tells a story.',
      'Your first drive starts here.',
    ];
    final descriptions = [
      '',
      'Start with a vehicle type. Add the exact model later in your garage.',
      'Choose where you want to begin. Your first destination will follow your focus.',
      'Choose how you appear on leaderboards. No email or password needed to get started.',
      'A sample of what you can see after recording a trip.',
      'Location lets TripRank record your route, speed and distance.',
    ];
    final enabled =
        !_busy &&
        switch (_step) {
          1 => _ride != null,
          2 => _focus != null,
          3 => _name.text.trim().length >= 2 && _country.isNotEmpty,
          _ => true,
        };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_busy) setState(() => _step--);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                const SizedBox(height: 8),
                Row(
                  children: [
                    IconButton(
                      onPressed: _busy ? null : () => setState(() => _step--),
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
                          value: _step / 5,
                          minHeight: 3,
                          color: Colors.white,
                          backgroundColor: const Color(0xFF292930),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      '0$_step / 05',
                      style: const TextStyle(
                        color: Color(0xFFAAAAB8),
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
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          descriptions[_step],
                          style: const TextStyle(
                            color: Color(0xFFB4B4C0),
                            fontSize: 15,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 28),
                        if (_step == 1) ...[
                          _option(
                            'Car',
                            'Daily journeys, road trips and everything between.',
                            Icons.directions_car_rounded,
                            _ride == 'Car',
                            () => _ride = 'Car',
                          ),
                          _option(
                            'Motorbike',
                            'Your rides, routes and progress in one place.',
                            Icons.two_wheeler_rounded,
                            _ride == 'Motorbike',
                            () => _ride = 'Motorbike',
                          ),
                          const SizedBox(height: 16),
                          _card(),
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
                              () => _focus = i,
                            ),
                          const SizedBox(height: 12),
                          _card(),
                        ],
                        if (_step == 3) ...[
                          _card(),
                          const SizedBox(height: 24),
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
                                  onTap: () =>
                                      setState(() => _avatar = avatarIds[i]),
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
                              decoration: _input('Driver name'),
                              onChanged: (_) => setState(() => _error = null),
                            ),
                          ),
                          const SizedBox(height: 12),
                          ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: const BorderSide(color: Color(0xFF383840)),
                            ),
                            tileColor: const Color(0xFF17171C),
                            title: Text(
                              _country.isEmpty
                                  ? 'Choose your country'
                                  : _country,
                              style: const TextStyle(color: Colors.white),
                            ),
                            subtitle: const Text(
                              'For your country leaderboard',
                              style: TextStyle(color: Color(0xFFB4B4C0)),
                            ),
                            trailing: const Icon(
                              Icons.expand_more,
                              color: Colors.white,
                            ),
                            onTap: _busy ? null : _chooseCountry,
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'You can connect an account from your profile later to keep access across devices.',
                            style: TextStyle(
                              color: Color(0xFF9696A2),
                              fontSize: 13,
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (_step == 4) ...[
                          SampleDrivePreview(motorbike: _ride == 'Motorbike'),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: _stat(
                                  'DISTANCE',
                                  unit.formatDistance(12.4),
                                ),
                              ),
                              Expanded(child: _stat('DURATION', '24 min')),
                              Expanded(
                                child: _stat('AVG SPEED', unit.formatSpeed(31)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          SegmentedButton<UnitSystem>(
                            segments: const [
                              ButtonSegment(
                                value: UnitSystem.metric,
                                label: Text('km / km/h'),
                              ),
                              ButtonSegment(
                                value: UnitSystem.imperial,
                                label: Text('mi / mph'),
                              ),
                            ],
                            selected: {unit.system},
                            onSelectionChanged: (s) => ref
                                .read(unitProvider.notifier)
                                .setUnit(s.first),
                            style: ButtonStyle(
                              foregroundColor: WidgetStateProperty.all(
                                Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            _focus == 1
                                ? 'Your real driving insights appear after you record trips.'
                                : _focus == 2
                                ? 'Your real ranking grows from recorded journeys.'
                                : 'Your real trip history starts with your first recording.',
                            style: const TextStyle(
                              color: Color(0xFFB4B4C0),
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (_step == 5) ...[
                          _card(),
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
                          if (!_locationGranted)
                            OutlinedButton(
                              onPressed: _busy ? null : _requestLocation,
                              child: const Text(
                                'Allow location',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          const SizedBox(height: 20),
                          const Text(
                            'Start recording while parked, then keep your attention on the road.',
                            style: TextStyle(
                              color: Color(0xFFB4B4C0),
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
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      disabledBackgroundColor: const Color(0xFF292930),
                      disabledForegroundColor: const Color(0xFF9696A2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    onPressed: enabled
                        ? (_step == 3
                              ? _saveIdentity
                              : _step == 5
                              ? _finish
                              : _next)
                        : null,
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            _step == 5 ? 'Finish setup' : 'Continue',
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
      ),
    );
  }

  Widget _stat(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: Color(0xFF9696A2),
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

class _HeroWelcomePageState extends State<_HeroWelcomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _speedController;
  late final Animation<double> _speed;
  late final Animation<double> _brandReveal;
  late final Animation<double> _firstLineReveal;
  late final Animation<double> _secondLineReveal;

  @override
  void initState() {
    super.initState();
    _speedController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _speed = Tween<double>(begin: 0, end: 60).animate(
      CurvedAnimation(parent: _speedController, curve: Curves.easeOutCubic),
    );
    _brandReveal = CurvedAnimation(
      parent: _speedController,
      curve: const Interval(0, 0.28, curve: Curves.easeOutCubic),
    );
    _firstLineReveal = CurvedAnimation(
      parent: _speedController,
      curve: const Interval(0.22, 0.64, curve: Curves.easeOutCubic),
    );
    _secondLineReveal = CurvedAnimation(
      parent: _speedController,
      curve: const Interval(0.36, 0.78, curve: Curves.easeOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _speedController.value = 1;
    } else if (_speedController.status == AnimationStatus.dismissed) {
      _speedController.forward();
    }
  }

  @override
  void dispose() {
    _speedController.dispose();
    super.dispose();
  }

  // Clip each line at its final position so it emerges from above without
  // moving the surrounding layout or delaying the actions below it.
  Widget _revealingTagline(String text, Animation<double> reveal) {
    return ClipRect(
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, -1),
          end: Offset.zero,
        ).animate(reveal),
        child: FadeTransition(
          opacity: reveal,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              height: 1.5,
              color: Color(0xFFB4B4BC),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openLegal(String url) async {
    try {
      final uri = Uri.parse(url);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final bottomInset = mq.padding.bottom;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedBuilder(
                          animation: _speed,
                          builder: (context, _) => Semantics(
                            label:
                                'Speedometer preview, 60 kilometres per hour',
                            excludeSemantics: true,
                            child: SizedBox(
                              width: 260,
                              height: 260,
                              child: CustomPaint(
                                painter: _HeroArcGaugePainter(
                                  speed: _speed.value,
                                ),
                                child: Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _speed.value.round().toString(),
                                        style: const TextStyle(
                                          fontSize: 76,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: -3,
                                          color: Colors.white,
                                          height: 1,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      const Text(
                                        'km/h',
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: Color(0xFFA1A1AA),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const Text(
                          'LIVE SPEED PREVIEW',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2,
                            color: Color(0xFFA1A1AA),
                          ),
                        ),
                        const SizedBox(height: 32),
                        FadeTransition(
                          opacity: _brandReveal,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.96,
                              end: 1,
                            ).animate(_brandReveal),
                            child: const Text(
                              'TripRank',
                              style: TextStyle(
                                fontSize: 42,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                letterSpacing: -1.2,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _revealingTagline(
                          'Track every drive.',
                          _firstLineReveal,
                        ),
                        _revealingTagline(
                          'Climb the leaderboard.',
                          _secondLineReveal,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Solid Pure White Pill Button
              GestureDetector(
                onTap: () {
                  HapticFeedback.heavyImpact();
                  widget.onGetStarted();
                },
                child: Container(
                  width: double.infinity,
                  height: 54,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(27),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Get Started',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.3,
                            color: Colors.black,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 17,
                          color: Colors.black,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Secondary "I already have an account"
              GestureDetector(
                onTap: () {
                  HapticFeedback.selectionClick();
                  widget.onSignInTap();
                },
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Already have an account? Sign in',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.75),
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Minimal Legal Disclaimer
              Padding(
                padding: EdgeInsets.only(
                  bottom: math.max(8, bottomInset * 0.3),
                ),
                child: RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.white.withValues(alpha: 0.35),
                      height: 1.4,
                    ),
                    children: [
                      const TextSpan(text: 'By continuing, you accept our '),
                      TextSpan(
                        text: 'Terms',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        recognizer: TapGestureRecognizer()
                          ..onTap = () => _openLegal(
                            'https://thecodingpm.github.io/privacy-policy/TripRankTerms.html',
                          ),
                      ),
                      const TextSpan(text: ' and '),
                      TextSpan(
                        text: 'Privacy Notice',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                        recognizer: TapGestureRecognizer()
                          ..onTap = () => _openLegal(
                            'https://thecodingpm.github.io/privacy-policy/TripRank.html',
                          ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A demonstration speedometer; no location or sensor data is requested here.
class _HeroArcGaugePainter extends CustomPainter {
  final double speed;

  const _HeroArcGaugePainter({required this.speed});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide * 0.43;
    const start = math.pi * 0.75;
    const sweep = math.pi * 1.5;
    final progress = (speed / 120).clamp(0.0, 1.0);
    final bounds = Rect.fromCircle(center: center, radius: radius);
    final track = Paint()
      ..color = const Color(0xFF26262B)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(bounds, start, sweep, false, track);

    for (var i = 0; i <= 24; i++) {
      final angle = start + sweep * i / 24;
      final major = i % 4 == 0;
      final outer = radius - 11;
      final inner = outer - (major ? 9 : 4);
      canvas.drawLine(
        center + Offset(math.cos(angle), math.sin(angle)) * inner,
        center + Offset(math.cos(angle), math.sin(angle)) * outer,
        Paint()
          ..color = major ? const Color(0xFF73737C) : const Color(0xFF393940)
          ..strokeWidth = major ? 1.5 : 1,
      );
    }

    if (progress > 0) {
      canvas.drawArc(
        bounds,
        start,
        sweep * progress,
        false,
        track..color = Colors.white,
      );
    }
    final angle = start + sweep * progress;
    final tip = center + Offset(math.cos(angle), math.sin(angle)) * radius;
    canvas.drawCircle(
      tip,
      7,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawCircle(tip, 3.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _HeroArcGaugePainter oldDelegate) =>
      oldDelegate.speed != speed;
}

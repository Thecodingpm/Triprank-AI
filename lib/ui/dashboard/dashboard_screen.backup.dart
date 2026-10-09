import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as perm;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/widgets/product_tour/product_tour_overlay.dart';
import 'package:trip_pulse_ai/ui/widgets/product_tour/tour_step.dart';
import 'package:trip_pulse_ai/ui/widgets/prominent_disclosure_dialog.dart';
import 'package:trip_pulse_ai/ui/widgets/ranked_avatar.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Dashboard Screen — TripRank V2 Performance Edition
// Pure black, precise typography, thin arcs, seamless active drive transition
// ─────────────────────────────────────────────────────────────────────────────

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  final GlobalKey _keyHelmet = GlobalKey();
  final GlobalKey _keyStartTrip = GlobalKey();
  final GlobalKey _keyRank = MainNavigationShell.rankTabKey;

  @override
  void initState() {
    super.initState();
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
      _initProductTour();
    });
  }

  void _initProductTour() {
    try {
      ProductTour.start(
        context,
        steps: [
          TourStep(
            id: 'helmet',
            targetKey: _keyHelmet,
            title: '1v1 Driver Battle',
            badgeText: 'NEW',
            badgeColor: const Color(0xFFF59E0B),
            description:
                'Challenge friends or race AI Rivals in real-time driving battles.',
            ctaText: 'Next',
            isCircle: false,
            spotlightPadding: const EdgeInsets.all(4),
          ),
          TourStep(
            id: 'rank',
            targetKey: _keyRank,
            title: 'Global Rankings',
            badgeText: 'HOT',
            badgeColor: const Color(0xFFF59E0B),
            description:
                'Climb ranks and compete with drivers worldwide by miles driven.',
            ctaText: 'Got it',
            isCircle: true,
            spotlightPadding: const EdgeInsets.all(6),
          ),
        ],
      );
    } catch (_) {}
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
              keyRank: _keyRank,
              onStartTrip: _handleStartTrip,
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
  final GlobalKey keyRank;
  final VoidCallback onStartTrip;

  const _DashboardHomeView({
    super.key,
    required this.keyHelmet,
    required this.keyStartTrip,
    required this.keyRank,
    required this.onStartTrip,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ds = ref.watch(driverScoreProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Grid background overlay ──
          const _GridBackground(),

          SafeArea(
            child: Column(
              children: [
                // ── Header ──
                _Header(onTune: () => context.push(AppRoutes.profile)),

                // ── Main content ──
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: Column(
                      children: [
                        // ── Main carousel (Rank / Distance Goal) ──
                        _DashboardCarousel(
                          score: ds.overallScore,
                          distanceKm: ds.totalDistanceKm,
                        ),

                        const SizedBox(height: 24),

                        // ── Stats Grid ──
                        _StatsGrid(
                          totalTrips: ds.totalTrips,
                          avgScore: ds.overallScore,
                          streak: ds.streak,
                        ),

                        // ── Optional Small Insight (Requirement 17) ──
                        if (ds.totalTrips > 0) ...[
                          const SizedBox(height: 10),
                          Text(
                            ds.streak > 1
                                ? '🔥 ${ds.streak}-day driving streak active'
                                : '${ds.totalTrips} drives analyzed • Score ${ds.overallScore.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.white38,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),

                        // ── 1v1 Battle Card (Elevated from header) ──
                        _BattleCard(key: keyHelmet),

                        const SizedBox(height: 12),

                        // ── Telematics Action Card (History) ──
                        _HistoryCard(
                          totalTrips: ds.totalTrips,
                          onTap: () => context.push(AppRoutes.tripHistory),
                        ),

                        const SizedBox(height: 16),

                        // ── Trip Controls (Start Trip Button) ──
                        KeyedSubtree(
                          key: keyStartTrip,
                          child: _StartTripButton(onTap: onStartTrip),
                        ),
                        const SizedBox(height: 16),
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

// ─────────────────────────────────────────────────────────────────────────────
// Grid Background
// ─────────────────────────────────────────────────────────────────────────────

class _GridBackground extends StatelessWidget {
  const _GridBackground();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: Opacity(
        opacity: 0.05,
        child: CustomPaint(painter: _GridPainter()),
      ),
    );
  }
}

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

class _Header extends ConsumerStatefulWidget {
  final VoidCallback onTune;
  const _Header({required this.onTune});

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
// Speedometer — massive score + thin arc meter
// ─────────────────────────────────────────────────────────────────────────────

class _Speedometer extends StatelessWidget {
  final double score;
  const _Speedometer({required this.score});

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context).size;
    final size = math.min(mq.width * 0.82, mq.height * 0.38);
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Arc rings
            SizedBox.expand(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: score / 100),
                duration: const Duration(milliseconds: 1200),
                curve: Curves.easeOutCubic,
                builder: (context, progress, _) {
                  return CustomPaint(
                    painter: _ArcMeterPainter(progress: progress),
                  );
                },
              ),
            ),

            // Center score
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Score number
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: score),
                  duration: const Duration(milliseconds: 1200),
                  curve: Curves.easeOutCubic,
                  builder: (context, val, _) {
                    return ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.white, Color(0xFFA1A1AA)],
                      ).createShader(bounds),
                      child: Text(
                        val.toInt().toString(),
                        style: TextStyle(
                          fontSize: size * 0.40,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          height: 1,
                          letterSpacing: -2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'DRIVER ',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.5,
                        color: Colors.white.withValues(alpha: 0.45),
                        height: 1,
                      ),
                    ),
                    Text(
                      'SCORE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.5,
                        color: Colors.white.withValues(alpha: 0.45),
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Dashboard Carousel — Swipe between Score and Distance Goals
// ─────────────────────────────────────────────────────────────────────────────

class _DashboardCarousel extends StatefulWidget {
  final double score;
  final double distanceKm;

  const _DashboardCarousel({required this.score, required this.distanceKm});

  @override
  State<_DashboardCarousel> createState() => _DashboardCarouselState();
}

class _DashboardCarouselState extends State<_DashboardCarousel> {
  final PageController _controller = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context).size;
    final size = math.min(mq.width * 0.82, mq.height * 0.38);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: size, // height needed for PageView
          child: PageView(
            controller: _controller,
            onPageChanged: (index) {
              setState(() => _currentPage = index);
            },
            physics: const BouncingScrollPhysics(),
            children: [
              _Speedometer(score: widget.score),
              _DistanceGoalMeter(distanceKm: widget.distanceKm),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Swipe indicators
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(2, (index) {
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              height: 4,
              width: _currentPage == index ? 16 : 4,
              decoration: BoxDecoration(
                color: _currentPage == index
                    ? Colors.white
                    : Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Distance Goal Meter — Gamified distance tracking
// ─────────────────────────────────────────────────────────────────────────────

class _DistanceGoalMeter extends StatefulWidget {
  final double distanceKm;
  const _DistanceGoalMeter({required this.distanceKm});

  @override
  State<_DistanceGoalMeter> createState() => _DistanceGoalMeterState();
}

class _DistanceGoalMeterState extends State<_DistanceGoalMeter> {
  double? _customMilestone;

  @override
  void initState() {
    super.initState();
    _loadCustomMilestone();
  }

  Future<void> _loadCustomMilestone() async {
    final prefs = await SharedPreferences.getInstance();
    final custom = prefs.getDouble('customDistanceGoal');
    if (mounted) {
      setState(() {
        _customMilestone = custom;
      });
    }
  }

  Future<void> _setCustomMilestone() async {
    final controller = TextEditingController(
      text: _customMilestone?.toInt().toString() ?? '',
    );

    // We use a local variable to capture which button was tapped
    bool wasCleared = false;

    String? val;
    try {
      val = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF161616),
          title: const Text(
            'Set Distance Goal',
            style: TextStyle(color: Colors.white),
          ),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'e.g. 500',
              hintStyle: TextStyle(color: Colors.white30),
              enabledBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white24),
              ),
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                wasCleared = true;
                Navigator.pop(ctx);
              },
              child: const Text(
                'Clear',
                style: TextStyle(color: Colors.redAccent),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, controller.text),
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }

    if (wasCleared) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('customDistanceGoal');
      if (mounted) {
        setState(() {
          _customMilestone = null;
        });
      }
    } else if (val != null && val.isNotEmpty) {
      final parsed = double.tryParse(val);
      if (parsed != null && parsed > 0) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble('customDistanceGoal', parsed);
        if (mounted) {
          setState(() {
            _customMilestone = parsed;
          });
        }
      }
    }
  }

  double _getNextMilestone(double distance) {
    if (_customMilestone != null) return _customMilestone!;
    const milestones = [
      1.0,
      5.0,
      10.0,
      50.0,
      100.0,
      250.0,
      500.0,
      1000.0,
      2500.0,
      5000.0,
      10000.0,
      50000.0,
      100000.0,
    ];
    for (final m in milestones) {
      if (distance < m) return m;
    }
    return distance + 1000.0; // Fallback
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context).size;
    final size = math.min(mq.width * 0.82, mq.height * 0.38);
    final nextMilestone = _getNextMilestone(widget.distanceKm);
    final progress = (widget.distanceKm / nextMilestone).clamp(0.0, 1.0);

    return Center(
      child: GestureDetector(
        onTap: _setCustomMilestone,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Arc rings
              SizedBox.expand(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress),
                  duration: const Duration(milliseconds: 1200),
                  curve: Curves.easeOutCubic,
                  builder: (context, val, _) {
                    return CustomPaint(
                      painter: _ArcMeterPainter(progress: val),
                    );
                  },
                ),
              ),

              // Center value
              Consumer(
                builder: (context, ref, _) {
                  final unit = ref.watch(unitProvider);
                  final dispDist = unit.distance(widget.distanceKm);
                  final dispMilestone = unit.distance(nextMilestone);
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Current distance
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: dispDist),
                        duration: const Duration(milliseconds: 1200),
                        curve: Curves.easeOutCubic,
                        builder: (context, val, _) {
                          return ShaderMask(
                            shaderCallback: (bounds) => const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.white, Color(0xFFA1A1AA)],
                            ).createShader(bounds),
                            child: Text(
                              val < 10
                                  ? val.toStringAsFixed(1)
                                  : val.toInt().toString(),
                              style: TextStyle(
                                fontSize: size * 0.40,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                height: 1,
                                letterSpacing: -4,
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 4),
                      // Goal Subtitle
                      Text(
                        'OF ${dispMilestone < 10 && dispMilestone != dispMilestone.truncate() ? dispMilestone.toStringAsFixed(1) : dispMilestone.toInt()} ${unit.distanceLabel}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 4,
                          color: Colors.white.withValues(alpha: 0.3),
                          height: 1,
                        ),
                      ),
                      const SizedBox(height: 12),
                      // Tap to edit prompt string
                      Opacity(
                        opacity: 0.3,
                        child: Text(
                          'TAP TO SET GOAL',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Arc painter — background track + active filled arc
class _ArcMeterPainter extends CustomPainter {
  final double progress;
  _ArcMeterPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 6;

    // Start from 150° (bottom-left), sweep 240° (bottom-right)
    // In Flutter: 0° = 3 o'clock. We want start at ~7 o'clock = 150°
    const startAngle = math.pi * (150 / 180);
    const sweepFull = math.pi * (240 / 180);

    // ── Background track ──
    final bgPaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepFull,
      false,
      bgPaint,
    );

    // ── Inactive fill (dim white) ──
    final dimPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.05)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepFull,
      false,
      dimPaint,
    );

    // ── Active arc ──
    if (progress >= 0.001) {
      // 1. Soft outer glow (reduced ~60% from original: alpha 0.10, soft 4.0 blur)
      final glowPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepFull * progress,
        false,
        glowPaint,
      );

      // 2. Clean crisp automotive gauge white arc
      final activePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepFull * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ArcMeterPainter old) =>
      old.progress != progress;
}

// ─────────────────────────────────────────────────────────────────────────────
// Stats Grid — Strava-style horizontal 3-column strip
// ─────────────────────────────────────────────────────────────────────────────

class _StatsGrid extends StatelessWidget {
  final int totalTrips;
  final double avgScore;
  final int streak;

  const _StatsGrid({
    required this.totalTrips,
    required this.avgScore,
    required this.streak,
  });

  @override
  Widget build(BuildContext context) {
    // ── Empty state ──
    if (totalTrips == 0) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF222222), width: 1),
        ),
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.directions_car_outlined,
                color: Colors.white.withValues(alpha: 0.2),
                size: 26,
              ),
              const SizedBox(height: 8),
              Text(
                'START YOUR FIRST TRIP',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                  color: Colors.white.withValues(alpha: 0.4),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Your stats will appear here',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.22),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF222222), width: 1),
      ),
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        children: [
          _StatCell(
            label: 'TRIPS',
            value: totalTrips.toString(),
            borderRight: true,
          ),
          _StatCell(
            label: 'AVG SCORE',
            value: avgScore.toStringAsFixed(0),
            borderRight: true,
          ),
          _StatCell(label: 'STREAK', value: '${streak}d'),
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final String value;
  final bool borderRight;

  const _StatCell({
    required this.label,
    required this.value,
    this.borderRight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        decoration: BoxDecoration(
          border: borderRight
              ? const Border(
                  right: BorderSide(color: Color(0xFF222222), width: 0.8),
                )
              : null,
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.8,
                color: Color(0xFF666666),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  final int totalTrips;
  final VoidCallback onTap;

  const _HistoryCard({required this.totalTrips, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isEmpty = totalTrips == 0;
    return GestureDetector(
      onTap: isEmpty ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          border: Border.all(
            color: isEmpty ? const Color(0xFF1A1A1A) : const Color(0xFF222222),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFF161616),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF222222), width: 0.8),
              ),
              child: Icon(
                isEmpty ? Icons.add_road_rounded : Icons.history_rounded,
                color: isEmpty ? Colors.white30 : Colors.white70,
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEmpty ? 'TRIP HISTORY' : 'HISTORY',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                      color: isEmpty ? Colors.white38 : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isEmpty
                        ? 'Record your first drive to get started'
                        : '$totalTrips trips recorded',
                    style: const TextStyle(fontSize: 11, color: Colors.white38),
                  ),
                ],
              ),
            ),
            if (!isEmpty)
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF444444),
                size: 18,
              ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 1v1 Battle Action Card
// ─────────────────────────────────────────────────────────────────────────────

class _BattleCard extends ConsumerWidget {
  const _BattleCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPro = ref.watch(premiumServiceProvider).isPremium;
    return GestureDetector(
      onTap: () {
        if (!isPro) {
          context.push(AppRoutes.premium, extra: {'feature': 'helmet'});
        } else {
          context.push(AppRoutes.driverBattle);
        }
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          border: Border.all(
            color: isPro
                ? const Color(0xFFFFB800).withValues(alpha: 0.35)
                : const Color(0xFF222222),
            width: 1,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isPro
                    ? const Color(0xFFFFB800).withValues(alpha: 0.12)
                    : const Color(0xFF161616),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isPro
                      ? const Color(0xFFFFB800).withValues(alpha: 0.4)
                      : const Color(0xFF222222),
                  width: 0.8,
                ),
              ),
              child: Icon(
                Icons.sports_motorsports_rounded,
                color: isPro ? const Color(0xFFFFB800) : Colors.white70,
                size: 18,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        '1v1 DRIVER BATTLE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          color: Colors.white,
                        ),
                      ),
                      if (!isPro) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFFFB800,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: const Color(
                                0xFFFFB800,
                              ).withValues(alpha: 0.4),
                            ),
                          ),
                          child: const Text(
                            'PRO',
                            style: TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: Color(0xFFFFB800),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Challenge friends or race live ghost lap times',
                    style: TextStyle(fontSize: 11, color: Colors.white38),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF444444),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Start Trip Button
// ─────────────────────────────────────────────────────────────────────────────

class _StartTripButton extends StatelessWidget {
  final VoidCallback onTap;

  const _StartTripButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 52,
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF222222), width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          splashColor: Colors.white.withValues(alpha: 0.06),
          highlightColor: Colors.white.withValues(alpha: 0.03),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.play_arrow_rounded,
                size: 20,
                color: Color(0xFF888888),
              ),
              SizedBox(width: 8),
              Text(
                'START TRIP',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

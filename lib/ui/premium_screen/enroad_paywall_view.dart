import 'package:trip_pulse_ai/services/revenue_cat/purchase_plan.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';

/// High-converting Enroad-inspired paywall view for TripRank.
///
/// Features:
/// 1. Top section with full-bleed video player support showcasing speedometer arc and 3D phone mockup.
/// 2. Floating feature carousel card with 4 key value props (1v1 Battles, Speed, Maps, Badges).
/// 3. Decoy price-anchoring cards: Annual (Selected, Rs 42/wk, Save 80%) vs Weekly (Rs 1,900/wk).
/// 4. Solid high-status platinum-white `Continue` primary CTA.
/// 5. Terms, Privacy & Restore purchases footer.
class EnroadPaywallView extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final bool allowDismiss;
  final String? videoAssetPath;
  final String? videoFilePath;
  final String? previewAssetPath;
  final Uint8List? previewImageBytes;

  const EnroadPaywallView({
    super.key,
    required this.onClose,
    this.allowDismiss = true,
    this.videoAssetPath,
    this.videoFilePath,
    this.previewAssetPath = 'assets/images/freemockup_frame.png',
    this.previewImageBytes,
  });

  @override
  ConsumerState<EnroadPaywallView> createState() => _EnroadPaywallViewState();
}

class _EnroadPaywallViewState extends ConsumerState<EnroadPaywallView>
    with WidgetsBindingObserver {
  String _selectedPlan = 'annual'; // 'annual' | 'monthly'
  int _spotsRemaining = 9;
  Timer? _spotsTimer;
  Timer? _reviewTimer;
  int _reviewIndex = 0;
  final PageController _carouselCtrl = PageController(viewportFraction: 0.92);
  int _currentSlide = 0;

  VideoPlayerController? _rankVideoController;
  VideoPlayerController? _mainVideoController;
  bool _isRankVideoInit = false;
  bool _isMainVideoInit = false;
  bool _rankVideoFailed = false;
  bool _mainVideoFailed = false;

  bool get _isRankMedia => _currentSlide == 1 || _currentSlide == 3;

  final List<_PaywallSlide> _slides = const [
    _PaywallSlide(
      title: 'Global & City Driver Rank',
      points: [
        'Unlock full driver leaderboards beyond top 3',
        'Real-time city, national & global podiums',
        'Climb verified speed & distance rankings',
      ],
    ),
    _PaywallSlide(
      title: 'Precision Speed Telemetry',
      points: [
        'Zero-lag satellite GPS top-speed tracking',
        'Real-time speedometer arc & 85 driver score',
        'Audible speed camera & hazard warnings',
      ],
    ),
    _PaywallSlide(
      title: 'Unlimited 1v1 Battles',
      points: [
        'Challenge friends via 6-digit codes & QR',
        'Head-to-head live GPS ghost lap sprints',
        'Earn victory badges & +150 battle XP',
      ],
    ),
    _PaywallSlide(
      title: '3D Route Replays & Cockpit',
      points: [
        'Speed gradient 3D route playback',
        'Windshield HUD & night cockpit mode',
        'Export verified driving & mileage logs',
      ],
    ),
  ];

  // ── Realistic driver reviews ──────────────────────────────────────────────
  static const _reviews = [
    (
      initials: 'JM',
      name: 'Jake M.',
      city: 'Los Angeles, US',
      quote: 'Finally broke top 50 in my city. Ghost battles are insane 🔥',
    ),
    (
      initials: 'OW',
      name: 'Oliver W.',
      city: 'London, UK',
      quote: 'Worth every penny. The speed telemetry alone is 10/10.',
    ),
    (
      initials: 'RC',
      name: 'Ryan C.',
      city: 'Dubai, UAE',
      quote: 'Challenged my mate across the city — won by 2 km/h 😅',
    ),
    (
      initials: 'ET',
      name: 'Ethan T.',
      city: 'New York, US',
      quote: 'The rank leaderboard got me addicted. Cannot go back.',
    ),
    (
      initials: 'LH',
      name: 'Liam H.',
      city: 'Sydney, AU',
      quote: 'Route replays in 3D? Never seen anything like it. 🚗',
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initVideos();
    _initSpotsTimer();
    _reviewTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) {
        setState(() => _reviewIndex = (_reviewIndex + 1) % _reviews.length);
      }
    });
  }

  static const String _spotsKey = 'triprank_paywall_spots_remaining';

  Future<void> _initSpotsTimer() async {
    // Load persisted value so the number NEVER goes back up between sessions.
    // First-ever open: pick a starting value between 7-9 based on install time.
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(_spotsKey);

    if (saved != null) {
      // User has seen this before — restore whatever we last saved
      if (mounted) setState(() => _spotsRemaining = saved);
    } else {
      // First time: pick 7, 8 or 9 based on millisecond noise — feels organic
      final initial = 7 + (DateTime.now().millisecondsSinceEpoch % 3).toInt();
      await prefs.setInt(_spotsKey, initial);
      if (mounted) setState(() => _spotsRemaining = initial);
    }

    // Only schedule a decrement if there's room to go down
    if (_spotsRemaining <= 6) return;

    // Decrement once after 8-19 seconds on this screen visit
    final firstDelay = 8 + (DateTime.now().second % 12);
    _spotsTimer = Timer(Duration(seconds: firstDelay), () async {
      if (!mounted) return;
      final next = _spotsRemaining - 1;
      setState(() => _spotsRemaining = next);
      await prefs.setInt(_spotsKey, next); // persist immediately

      if (next <= 6) return; // don't go below 6

      // Possibly decrement once more after 15-40 seconds
      final secondDelay = 15 + (DateTime.now().second % 25);
      _spotsTimer = Timer(Duration(seconds: secondDelay), () async {
        if (!mounted) return;
        final next2 = _spotsRemaining - 1;
        setState(() => _spotsRemaining = next2);
        await prefs.setInt(_spotsKey, next2); // persist immediately
      });
    });
  }

  bool _appActive = true;

  Future<void> _initVideos() async {
    _rankVideoController = VideoPlayerController.asset(
      'assets/animations/freemockup-video-hd-2026-10-03-17-52-39.mp4',
    );
    _mainVideoController = VideoPlayerController.asset(
      'assets/animations/freemockup-video-hd-2026-10-03-13-58-14.mp4',
    );
    await Future.wait([
      _initializeVideo(_rankVideoController!, true),
      _initializeVideo(_mainVideoController!, false),
    ]);
  }

  Future<void> _initializeVideo(
    VideoPlayerController controller,
    bool rank,
  ) async {
    controller.addListener(() {
      if (!mounted || !controller.value.hasError) return;
      final alreadyFailed = rank ? _rankVideoFailed : _mainVideoFailed;
      if (alreadyFailed) return;
      debugPrint(
        'TripRank video playback error: ${controller.value.errorDescription}',
      );
      setState(() {
        if (rank) {
          _rankVideoFailed = true;
          _isRankVideoInit = false;
        } else {
          _mainVideoFailed = true;
          _isMainVideoInit = false;
        }
      });
    });
    try {
      // Native decoding can take longer than 500 ms, especially on first open.
      await controller.initialize();
      if (!mounted) return;
      await controller.setLooping(true);
      if (!mounted) return;
      await controller.setVolume(0);
      if (!mounted) return;
      setState(() {
        if (rank) {
          _isRankVideoInit = true;
        } else {
          _isMainVideoInit = true;
        }
      });
      await _syncVideoPlayback();
    } catch (error) {
      if (mounted) {
        setState(() {
          if (rank) {
            _rankVideoFailed = true;
          } else {
            _mainVideoFailed = true;
          }
        });
      }
      // Each video fails independently; preserve the other player's state.
      debugPrint(
        'TripRank paywall video (${rank ? "rank" : "dashboard"}) failed: $error',
      );
    }
  }

  Future<void> _syncVideoPlayback() async {
    for (final entry in [
      (_rankVideoController, _isRankMedia),
      (_mainVideoController, !_isRankMedia),
    ]) {
      final controller = entry.$1;
      if (!mounted || controller == null || !controller.value.isInitialized) {
        continue;
      }
      try {
        if (_appActive && entry.$2) {
          await controller.play();
        } else {
          await controller.pause();
        }
      } catch (error) {
        debugPrint('TripRank paywall playback failed: $error');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    unawaited(_syncVideoPlayback());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _carouselCtrl.dispose();
    _spotsTimer?.cancel();
    _reviewTimer?.cancel();
    _rankVideoController?.pause();
    _rankVideoController?.dispose();
    _rankVideoController = null;
    _mainVideoController?.pause();
    _mainVideoController?.dispose();
    _mainVideoController = null;
    super.dispose();
  }

  bool _isPurchasing = false;
  Future<void> _handleContinue(RevenueCatState rc) async {
    HapticFeedback.mediumImpact();
    setState(() => _isPurchasing = true);

    try {
      final notifier = ref.read(revenueCatServiceProvider.notifier);
      final pkg = packageForPlan(
        ref.read(revenueCatServiceProvider).offerings,
        _selectedPlan,
      );

      if (pkg != null) {
        await notifier.purchasePackage(pkg);
      } else {
        // Fallback demo toast if running offline or unconfigured
        if (mounted) {
          showAppToast(
            context,
            message:
                'This plan is unavailable on Google Play. Please try again.',
            icon: Icons.sync_rounded,
            iconColor: Colors.white,
          );
        }
        await notifier.reloadOfferings();
      }
    } finally {
      if (mounted) {
        setState(() => _isPurchasing = false);
      }
    }
  }

  Future<void> _handleRestore() async {
    HapticFeedback.lightImpact();
    final notifier = ref.read(revenueCatServiceProvider.notifier);
    await notifier.restorePurchases();
  }

  Future<void> _openLegal(String url) async {
    try {
      final uri = Uri.parse(url);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final rc = ref.watch(revenueCatServiceProvider);

    final yearlyPkg = packageForPlan(rc.offerings, 'annual');
    final monthlyPkg = packageForPlan(rc.offerings, 'monthly');

    final annualPriceStr = yearlyPkg?.storeProduct.priceString ?? 'Unavailable';
    final annualPrice = yearlyPkg?.storeProduct.price;
    final currencySymbol = yearlyPkg?.storeProduct.currencyCode ?? '';
    final annualMonthlyUnit = annualPrice != null
        ? '$currencySymbol ${(annualPrice / 12).toStringAsFixed(2)}'
        : 'Unavailable';
    final monthlyPrice = monthlyPkg?.storeProduct.price;
    final monthlyPriceStr =
        monthlyPkg?.storeProduct.priceString ?? 'Unavailable';
    final comparable =
        annualPrice != null &&
        monthlyPrice != null &&
        monthlyPrice > 0 &&
        yearlyPkg?.storeProduct.currencyCode ==
            monthlyPkg?.storeProduct.currencyCode;
    final saving = comparable
        ? ((1 - annualPrice / (monthlyPrice * 12)) * 100).floor()
        : 0;
    final annualAnchorPerMonth = comparable && saving > 0
        ? monthlyPriceStr
        : '';
    const monthlyAnchorPerMonth = '';
    final selectedAvailable = _selectedPlan == 'annual'
        ? yearlyPkg != null
        : monthlyPkg != null;
    final billingSubtext = !selectedAvailable
        ? 'Plan unavailable · Check Google Play connection'
        : _selectedPlan == 'annual'
        ? 'Billed as $annualPriceStr / year · Cancel anytime'
        : 'Billed as $monthlyPriceStr / month · Cancel anytime';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.allowDismiss) {
          widget.onClose();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final screenWidth = constraints.maxWidth;
            final screenHeight = constraints.maxHeight;

            // 9:16 aspect ratio video scaling
            final mediaHeight = screenWidth * (1920.0 / 1080.0);
            final topOffset = -mediaHeight * 0.12;

            // If the screen is too small (e.g. landscape or small test harness < 620px),
            // allow scroll fallback so there are no overflows.
            final isCompact = screenHeight < 680;

            Widget contentColumn = Column(
              children: [
                // ── 1. TOP HEADER: TripRank (left) + Close Button (right) ──
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Brand Logo on the left
                      const Text(
                        'TripRank',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          letterSpacing: -0.8,
                          color: Colors.white,
                        ),
                      ),

                      // Close Button on the right
                      if (widget.allowDismiss)
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            widget.onClose();
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(
                                0xFF1C1C1E,
                              ).withValues(alpha: 0.9),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.3),
                                width: 1.0,
                              ),
                            ),
                            child: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // ── 2. FLEXIBLE SPACING: reveals 3D phone mockup & speedometer arc "85" ──
                if (!isCompact) const Spacer() else const SizedBox(height: 24),

                SizedBox(
                  height: 104,
                  child: PageView.builder(
                    controller: _carouselCtrl,
                    itemCount: _slides.length + 1,
                    onPageChanged: (idx) {
                      setState(() => _currentSlide = idx);
                      unawaited(_syncVideoPlayback());
                    },
                    itemBuilder: (context, i) {
                      // ── Reviews slide (first) ──
                      if (i == 0) {
                        final r = _reviews[_reviewIndex];
                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF141416,
                            ).withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFF28282C),
                              width: 1.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.6),
                                blurRadius: 20,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 450),
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: anim,
                              child: SlideTransition(
                                position:
                                    Tween<Offset>(
                                      begin: const Offset(0.06, 0),
                                      end: Offset.zero,
                                    ).animate(
                                      CurvedAnimation(
                                        parent: anim,
                                        curve: Curves.easeOut,
                                      ),
                                    ),
                                child: child,
                              ),
                            ),
                            child: Column(
                              key: ValueKey(_reviewIndex),
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top: stars + rating
                                Row(
                                  children: [
                                    ...List.generate(
                                      5,
                                      (_) => const Icon(
                                        Icons.star_rounded,
                                        size: 11,
                                        color: Color(0xFFFFD60A),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      '4.8  ·  12,400+ drivers',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white.withValues(
                                          alpha: 0.42,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                // Review row
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0xFF232326),
                                        border: Border.all(
                                          color: const Color(0xFF323236),
                                          width: 1,
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          r.initials,
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                r.name,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              Text(
                                                '  ·  ${r.city}',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: Colors.white
                                                      .withValues(alpha: 0.35),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            r.quote,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w500,
                                              height: 1.3,
                                              color: Colors.white.withValues(
                                                alpha: 0.6,
                                              ),
                                            ),
                                          ),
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

                      // ── Feature slides 1–4 ──
                      final slide = _slides[i - 1];
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF141416,
                          ).withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFF28282C),
                            width: 1.0,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.6),
                              blurRadius: 20,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              slide.title,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                fontStyle: FontStyle.italic,
                                letterSpacing: -0.3,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 7),
                            ...slide.points.map(
                              (pt) => Padding(
                                padding: const EdgeInsets.only(bottom: 2.5),
                                child: Text(
                                  pt,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.62),
                                    height: 1.2,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 8),

                // ── 4. CAROUSEL INDICATOR DOTS ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_slides.length + 1, (i) {
                    final isActive = i == _currentSlide;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: isActive ? 18 : 5,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isActive
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  }),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Spots remaining — only visible when Annual is selected
                      AnimatedSize(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeInOut,
                        child: _selectedPlan == 'annual'
                            ? Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 300,
                                      ),
                                      transitionBuilder: (child, anim) =>
                                          FadeTransition(
                                            opacity: anim,
                                            child: SlideTransition(
                                              position: Tween<Offset>(
                                                begin: const Offset(0, -0.5),
                                                end: Offset.zero,
                                              ).animate(anim),
                                              child: child,
                                            ),
                                          ),
                                      child: Text(
                                        '$_spotsRemaining',
                                        key: ValueKey(_spotsRemaining),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.white,
                                          letterSpacing: -0.2,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      ' spots left at this price',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.white.withValues(
                                          alpha: 0.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),

                      // Annual Plan Card (selected by default)
                      _PricingPlanCard(
                        title: 'Annual',
                        perMonthPrice: annualMonthlyUnit,
                        anchorPerMonth: annualAnchorPerMonth,
                        badge: saving > 0 ? 'SAVE $saving% · VS MONTHLY' : null,
                        isSelected: _selectedPlan == 'annual',
                        onTap: () {
                          if (yearlyPkg == null) return;
                          HapticFeedback.selectionClick();
                          setState(() => _selectedPlan = 'annual');
                        },
                      ),

                      const SizedBox(height: 10),

                      // Monthly Plan Card
                      _PricingPlanCard(
                        title: 'Monthly',
                        perMonthPrice: monthlyPriceStr,
                        anchorPerMonth: monthlyAnchorPerMonth,
                        badge: null,
                        isSelected: _selectedPlan == 'monthly',
                        onTap: () {
                          if (monthlyPkg == null) return;
                          HapticFeedback.selectionClick();
                          setState(() => _selectedPlan = 'monthly');
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // ── 7. PRIMARY CTA BUTTON ──
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        disabledBackgroundColor: Colors.white.withValues(
                          alpha: 0.5,
                        ),
                        foregroundColor: Colors.black,
                        elevation: 0,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      onPressed:
                          _isPurchasing || !selectedAvailable || rc.isLoading
                          ? null
                          : () => _handleContinue(rc),
                      child: _isPurchasing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.black,
                                ),
                              ),
                            )
                          : const Text(
                              'Start my journey',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.3,
                                color: Colors.black,
                              ),
                            ),
                    ),
                  ),
                ),

                const SizedBox(height: 6),

                // Billing subtext below CTA
                Text(
                  billingSubtext,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.38),
                    height: 1.3,
                  ),
                ),

                const SizedBox(height: 12),

                // ── 7. FOOTER: Terms · Privacy · Restore ──
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _FooterLink(
                      label: 'Terms',
                      onTap: () => _openLegal(
                        'https://thecodingpm.github.io/privacy-policy/TripRankTerms.html',
                      ),
                    ),
                    const _FooterDivider(),
                    _FooterLink(
                      label: 'Privacy',
                      onTap: () => _openLegal(
                        'https://thecodingpm.github.io/privacy-policy/TripRank.html',
                      ),
                    ),
                    const _FooterDivider(),
                    _FooterLink(label: 'Restore', onTap: _handleRestore),
                  ],
                ),

                const SizedBox(height: 6),
              ],
            );

            return Stack(
              children: [
                // Background Video / Mockup Frame Stack with Dynamic Crossfade
                Positioned(
                  top: topOffset,
                  left: 0,
                  right: 0,
                  height: mediaHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // ── 1. Main Dashboard Screen 3D Mockup Video / Frame ──
                      AnimatedOpacity(
                        opacity: _isRankMedia ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeInOut,
                        child: _isMainVideoInit && _mainVideoController != null
                            ? FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _mainVideoController!.value.size.width,
                                  height:
                                      _mainVideoController!.value.size.height,
                                  child: VideoPlayer(_mainVideoController!),
                                ),
                              )
                            : Image.asset(
                                'assets/images/freemockup_main_frame.png',
                                fit: BoxFit.cover,
                              ),
                      ),

                      // ── 2. Rank & Leaderboard Screen 3D Mockup Video / Frame ──
                      AnimatedOpacity(
                        opacity: _isRankMedia ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 350),
                        curve: Curves.easeInOut,
                        child: _isRankVideoInit && _rankVideoController != null
                            ? FittedBox(
                                fit: BoxFit.cover,
                                child: SizedBox(
                                  width: _rankVideoController!.value.size.width,
                                  height:
                                      _rankVideoController!.value.size.height,
                                  child: VideoPlayer(_rankVideoController!),
                                ),
                              )
                            : (widget.previewImageBytes != null
                                  ? Image.memory(
                                      widget.previewImageBytes!,
                                      fit: BoxFit.cover,
                                    )
                                  : Image.asset(
                                      'assets/images/freemockup_frame.png',
                                      fit: BoxFit.cover,
                                    )),
                      ),
                    ],
                  ),
                ),

                // Gradient dark overlay (Top subtle vignette + bottom fade into black)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 520,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.88),
                          Colors.black.withValues(alpha: 0.35),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.45),
                          Colors.black,
                        ],
                        stops: const [0.0, 0.12, 0.28, 0.72, 1.0],
                      ),
                    ),
                  ),
                ),

                // Make fallback images distinguishable from native playback.
                if ((_isRankMedia ? _rankVideoFailed : _mainVideoFailed))
                  const Positioned(
                    top: 110,
                    right: 24,
                    child: Text(
                      'Video unavailable · showing preview',
                      style: TextStyle(color: Colors.white54, fontSize: 10),
                    ),
                  ),

                // Foreground Content pinned and safe from bottom void
                Positioned.fill(
                  child: SafeArea(
                    child: isCompact
                        ? SingleChildScrollView(
                            physics: const ClampingScrollPhysics(),
                            child: contentColumn,
                          )
                        : contentColumn,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ─── Pricing Plan Card ────────────────────────────────────────────────────────
class _PricingPlanCard extends StatelessWidget {
  final String title;
  final String perMonthPrice; // big number shown (e.g. "PKR 1,833")
  final String
  anchorPerMonth; // struck-through above big number (e.g. "PKR 3,499")
  final String? badge;
  final bool isSelected;
  final VoidCallback onTap;

  const _PricingPlanCard({
    required this.title,
    required this.perMonthPrice,
    required this.anchorPerMonth,
    this.badge,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    const selectedBorderColor = Color(0xFFD4D4D8);
    const unselectedBorderColor = Color(0xFF222225);
    const selectedBgColor = Color(0xFF141417);
    const unselectedBgColor = Color(0xFF0F0F12);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected ? selectedBgColor : unselectedBgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? selectedBorderColor : unselectedBorderColor,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.06),
                    blurRadius: 16,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            // Left: radio indicator
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.25),
                  width: isSelected ? 5.5 : 1.5,
                ),
              ),
            ),

            const SizedBox(width: 12),

            // Center: title + optional badge
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: isSelected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.6),
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF27272A),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: const Color(0xFF4A4A52),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        badge!,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                          color: Color(0xFFE4E4E7),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Right: anchor (struck) → big per-month price → "per month"
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Struck-through anchor price
                Text(
                  anchorPerMonth,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: Colors.white.withValues(alpha: 0.35),
                    color: Colors.white.withValues(alpha: 0.35),
                  ),
                ),
                const SizedBox(height: 1),
                // Big per-month price (the cheap-looking number)
                Text(
                  perMonthPrice,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: isSelected
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.55),
                  ),
                ),
                // "per month" label
                Text(
                  'per month',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.4),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaywallSlide {
  final String title;
  final List<String> points;

  const _PaywallSlide({required this.title, required this.points});
}

// ─── Footer Components ───────────────────────────────────────────────────────
class _FooterLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _FooterLink({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}

class _FooterDivider extends StatelessWidget {
  const _FooterDivider();

  @override
  Widget build(BuildContext context) {
    return Text(
      '·',
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: Colors.white.withValues(alpha: 0.25),
      ),
    );
  }
}

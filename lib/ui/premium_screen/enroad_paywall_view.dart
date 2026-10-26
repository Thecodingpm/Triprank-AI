import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:trip_pulse_ai/services/revenue_cat/purchase_plan.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:trip_pulse_ai/ui/widgets/referral_code_sheet.dart';

/// High-converting paywall view for TripRank, structured after proven
/// patterns (Superwall / Apphud research + reference apps like Life Reset):
/// headline → fanned screenshot showcase → feature highlights, all
/// scrollable, with pricing + CTA pinned at the
/// bottom so they're never more than a glance away.
enum PaywallHero { dashboard, rank, stats }

class EnroadPaywallView extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final bool allowDismiss;
  final PaywallHero hero;

  const EnroadPaywallView({
    super.key,
    required this.onClose,
    this.allowDismiss = true,
    this.hero = PaywallHero.dashboard,
  });

  @override
  ConsumerState<EnroadPaywallView> createState() => _EnroadPaywallViewState();
}

class _EnroadPaywallViewState extends ConsumerState<EnroadPaywallView> {
  String _selectedPlan = 'annual'; // 'annual' | 'monthly'
  final PageController _carouselCtrl = PageController(viewportFraction: 0.92);
  int _currentSlide = 0;

  // Real in-app screenshots, shown as a fanned-out deck (not one-at-a-time).
  static const List<String> _screenshotAssets = [
    'assets/images/paywall/screenshot_dashboard.png',
    'assets/images/paywall/screenshot_rank.png',
    'assets/images/paywall/screenshot_stats.png',
    'assets/images/paywall/screenshot_live.png',
  ];
  // Matches the live-trip screenshot's own pixel dimensions, status bar AND
  // header row (with its own settings icon) cropped off (923x1700) so only
  // plain stat content ever peeks out — never a stray icon.
  static const double _screenshotAspectRatio = 923 / 1700;
  // Dashboard, rank & stats are user-supplied, pre-cropped shots — each at
  // its own exact pixel size, so each gets its own aspect ratio.
  static const double _dashboardAspectRatio = 983 / 2000;
  static const double _rankAspectRatio = 972 / 2000;
  static const double _statsAspectRatio = 967 / 2000;

  int get _frontScreenshotIndex {
    switch (widget.hero) {
      case PaywallHero.rank:
        return 1;
      case PaywallHero.stats:
        return 2;
      case PaywallHero.dashboard:
        return 0;
    }
  }

  int get _leftScreenshotIndex {
    switch (widget.hero) {
      case PaywallHero.rank:
        return 0;
      case PaywallHero.stats:
      case PaywallHero.dashboard:
        return 1;
    }
  }

  int get _rightScreenshotIndex {
    switch (widget.hero) {
      case PaywallHero.stats:
        return 0;
      case PaywallHero.rank:
      case PaywallHero.dashboard:
        return 2;
    }
  }

  double _aspectRatioForScreenshot(int index) {
    switch (index) {
      case 1:
        return _rankAspectRatio;
      case 2:
        return _statsAspectRatio;
      case 0:
      default:
        return _dashboardAspectRatio;
    }
  }

  final List<_PaywallSlide> _slides = const [
    _PaywallSlide(
      title: 'Global & City Driver Rank',
      points: [
        'Unlock full driver leaderboards beyond top 3',
        'Real-time city, national & global podiums',
        'Compare your recorded driving progress',
      ],
    ),
    _PaywallSlide(
      title: 'Detailed Driving Analytics',
      points: [
        'High-frequency GPS & motion telemetry',
        'Real-time G-force, cornering & braking diagnostics',
        'Detailed driving event timelines and penalties',
      ],
    ),
    _PaywallSlide(
      title: 'Long-Term Trends & Insights',
      points: [
        '30-day and 90-day driving score trends',
        'Driver index insights & safety metrics',
        'Complete driving history & mileage records',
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

  @override
  void dispose() {
    _carouselCtrl.dispose();
    super.dispose();
  }

  bool _isPurchasing = false;
  bool _isRestoring = false;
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
        final purchased = await notifier.purchasePackage(pkg);
        if (mounted && !purchased) {
          final access = ref.read(revenueCatServiceProvider);
          if (access.errorMessage != null) {
            showAppToast(
              context,
              message: access.errorMessage!,
              icon: Icons.info_outline,
              iconColor: Colors.white,
            );
          }
        }
      } else {
        // Fallback demo toast if running offline or unconfigured
        if (mounted) {
          showAppToast(
            context,
            message:
                'This plan is unavailable on ${defaultTargetPlatform == TargetPlatform.iOS ? 'the App Store' : 'Google Play'}. Please try again.',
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
    if (_isRestoring) return;
    setState(() => _isRestoring = true);
    try {
      final restored = await notifier.restorePurchases();
      if (mounted) {
        final access = ref.read(revenueCatServiceProvider);
        showAppToast(
          context,
          message: restored
              ? 'Pro access restored.'
              : access.errorMessage ??
                    'No active purchases found for this account.',
          icon: Icons.info_outline,
          iconColor: Colors.white,
        );
      }
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  void _handleReferralCode() {
    HapticFeedback.lightImpact();
    ReferralCodeSheet.show(
      context,
      onApplied: () {
        if (!mounted) return;
        showAppToast(
          context,
          message: 'Code applied! Your discount is ready at checkout.',
          icon: Icons.check_circle_outline,
          iconColor: const Color(0xFF4ADE80),
        );
      },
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
    final rc = ref.watch(revenueCatServiceProvider);

    final yearlyPkg = packageForPlan(rc.offerings, 'annual');
    final monthlyPkg = packageForPlan(rc.offerings, 'monthly');

    final annualPriceStr = yearlyPkg?.storeProduct.priceString ?? '\$49.99';
    final annualPrice = yearlyPkg?.storeProduct.price ?? 49.99;
    final monthlyPrice = monthlyPkg?.storeProduct.price ?? 9.99;
    final monthlyPriceStr = monthlyPkg?.storeProduct.priceString ?? '\$9.99';
    final comparable =
        monthlyPrice > 0 &&
        (yearlyPkg == null ||
            yearlyPkg.storeProduct.currencyCode ==
                monthlyPkg?.storeProduct.currencyCode);
    final saving = comparable
        ? ((1 - annualPrice / (monthlyPrice * 12)) * 100).floor().clamp(1, 99)
        : 58;
    // Show the annual plan as its per-month equivalent (the actual yearly
    // charge goes in the smaller subtext below) — a lump "$49.99/yr" reads
    // as expensive next to "$9.99/mo"; "$4.17/mo" reads as the cheaper plan
    // it actually is.
    final currencySymbol =
        RegExp(r'^[^0-9]+').firstMatch(annualPriceStr)?.group(0) ?? '\$';
    final annualMonthlyEquivalentStr =
        '$currencySymbol${(annualPrice / 12).toStringAsFixed(2)}';
    // Trial terms come straight from the store product (whatever's actually
    // configured in App Store Connect / Play Console), never guessed —
    // periodNumberOfUnits/periodUnit reflect the real trial length.
    final selectedPkg = _selectedPlan == 'annual' ? yearlyPkg : monthlyPkg;
    final trial = selectedPkg?.storeProduct.introductoryPrice;
    final hasFreeTrial = trial != null && trial.price == 0;
    String? trialDurationPhrase;
    if (hasFreeTrial) {
      final n = trial.periodNumberOfUnits;
      final unitWord = switch (trial.periodUnit) {
        PeriodUnit.day => n == 1 ? 'day' : 'days',
        PeriodUnit.week => n == 1 ? 'week' : 'weeks',
        PeriodUnit.month => n == 1 ? 'month' : 'months',
        PeriodUnit.year => n == 1 ? 'year' : 'years',
        PeriodUnit.unknown => null,
      };
      if (unitWord != null) trialDurationPhrase = '$n $unitWord';
    }
    final billingSubtext = trialDurationPhrase != null
        ? (_selectedPlan == 'annual'
              ? 'Free for $trialDurationPhrase, then $annualPriceStr / year · Cancel anytime'
              : 'Free for $trialDurationPhrase, then $monthlyPriceStr / month · Cancel anytime')
        : (_selectedPlan == 'annual'
              ? 'Billed as $annualPriceStr / year · Cancel anytime'
              : 'Billed as $monthlyPriceStr / month · Cancel anytime');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.allowDismiss) {
          widget.onClose();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.55),
              radius: 1.1,
              colors: [Color(0xFF1C1C20), Colors.black],
              stops: [0.0, 1.0],
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // ── 1. HEADER: Restore (left) · icon (center) · Close (right) ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 60,
                        child: GestureDetector(
                          onTap: _handleRestore,
                          behavior: HitTestBehavior.opaque,
                          child: Text(
                            _isRestoring ? '...' : 'Restore',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Center(
                          child: Image.asset(
                            'assets/icons/app_icon_glyph.png',
                            width: 26,
                            height: 26,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 60,
                        child: widget.allowDismiss
                            ? Align(
                                alignment: Alignment.centerRight,
                                child: GestureDetector(
                                  onTap: () {
                                    HapticFeedback.lightImpact();
                                    widget.onClose();
                                  },
                                  behavior: HitTestBehavior.opaque,
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(
                                        0xFF1C1C1E,
                                      ).withValues(alpha: 0.9),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.3,
                                        ),
                                        width: 1.0,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),

                // ── 2. SCROLLABLE SHOWCASE ──
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      children: [
                        const SizedBox(height: 8),

                        // Headline + subheadline
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            children: [
                              Text(
                                'Drive Smarter.\nRank Higher.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  fontStyle: FontStyle.italic,
                                  letterSpacing: -0.6,
                                  height: 1.08,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(height: 10),
                              Text(
                                'Full telemetry, global leaderboards and deep '
                                'trip analytics built for real drivers.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.35,
                                  color: Color(0x99FFFFFF),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 22),

                        // Fanned screenshot showcase — four shots shown at
                        // once, sized to fill the width edge-to-edge (no dead
                        // space on the sides) with a soft glow behind them.
                        // Height must comfortably fit the tallest card (the
                        // centered dashboard shot, ~358 tall at this width) or
                        // it gets centered-and-clipped top+bottom by its own
                        // box, which read as "cut off at the top".
                        SizedBox(
                          height: 372,
                          child: Stack(
                            alignment: Alignment.center,
                            // Rotated side cards paint slightly outside their
                            // own layout box — never clip that, or they get a
                            // hard flat edge sliced off near the screen sides.
                            clipBehavior: Clip.none,
                            children: [
                              // Soft white glow wash behind the deck.
                              Container(
                                width: 260,
                                height: 260,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      Color(0x1FFFFFFF),
                                      Color(0x00FFFFFF),
                                    ],
                                  ),
                                ),
                              ),
                              // Peeking fourth shot — the live-trip map glow.
                              // Tucked further behind the stats card (its own
                              // header/icon row is cropped off) so it never
                              // pokes out as a stray icon above the deck.
                              Positioned(
                                right: 36,
                                top: 40,
                                child: Transform.rotate(
                                  angle: 0.26,
                                  child: _FramedScreenshot(
                                    asset: _screenshotAssets[3],
                                    width: 92,
                                    aspectRatio: _screenshotAspectRatio,
                                  ),
                                ),
                              ),
                              // Side cards: identical width/aspect/top/angle
                              // magnitude (mirrored) so the two sit at exactly
                              // the same height — only the sign of the angle
                              // and left/right differ.
                              Positioned(
                                left: 11,
                                top: 33,
                                child: Transform.rotate(
                                  angle: -0.07,
                                  child: _FramedScreenshot(
                                    asset:
                                        _screenshotAssets[_leftScreenshotIndex],
                                    width: 148,
                                    aspectRatio: _aspectRatioForScreenshot(
                                      _leftScreenshotIndex,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                right: 11,
                                top: 33,
                                child: Transform.rotate(
                                  angle: 0.07,
                                  child: _FramedScreenshot(
                                    asset:
                                        _screenshotAssets[_rightScreenshotIndex],
                                    width: 148,
                                    aspectRatio: _aspectRatioForScreenshot(
                                      _rightScreenshotIndex,
                                    ),
                                  ),
                                ),
                              ),
                              _FramedScreenshot(
                                asset: _screenshotAssets[_frontScreenshotIndex],
                                width: 176,
                                aspectRatio: _aspectRatioForScreenshot(
                                  _frontScreenshotIndex,
                                ),
                                elevated: true,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 22),

                        SizedBox(
                          height: 104,
                          child: PageView.builder(
                            controller: _carouselCtrl,
                            itemCount: _slides.length,
                            onPageChanged: (idx) {
                              setState(() => _currentSlide = idx);
                            },
                            itemBuilder: (context, i) {
                              final slide = _slides[i];
                              return Container(
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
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
                                      color: Colors.black.withValues(
                                        alpha: 0.6,
                                      ),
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
                                        padding: const EdgeInsets.only(
                                          bottom: 2.5,
                                        ),
                                        child: Text(
                                          pt,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w500,
                                            color: Colors.white.withValues(
                                              alpha: 0.62,
                                            ),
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

                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(_slides.length, (i) {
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

                        const SizedBox(height: 26),

                        // Product assurances that are true for every customer.
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              Expanded(
                                child: _TrustBadge(badge: _kTrustBadges[0]),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _TrustBadge(badge: _kTrustBadges[1]),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ),

                // ── 3. PINNED BOTTOM: urgency + pricing + CTA + footer ──
                // Research on high-converting paywalls is consistent that
                // pricing and the primary CTA should never require scrolling
                // to reach — only the showcase content above should scroll.
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
                  child: Column(
                    children: [
                      // Trust line — becomes a proper badge once a real trial
                      // is available on the store, instead of staying buried
                      // in small gray subtext further down.
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: trialDurationPhrase != null
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.celebration_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '$trialDurationPhrase free, then cancel anytime',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.verified_user_rounded,
                                    size: 13,
                                    color: Colors.white.withValues(alpha: 0.4),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'No commitment, cancel anytime',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white.withValues(alpha: 0.4),
                                    ),
                                  ),
                                ],
                              ),
                      ),

                      // Side-by-side pricing cards
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SideBySidePricingCard(
                            title: 'MONTHLY',
                            price: monthlyPriceStr,
                            period: '/mo',
                            subtext: 'Billed monthly',
                            badge: null,
                            isSelected: _selectedPlan == 'monthly',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedPlan = 'monthly');
                            },
                          ),
                          const SizedBox(width: 10),
                          _SideBySidePricingCard(
                            title: 'ANNUAL',
                            price: annualMonthlyEquivalentStr,
                            period: '/mo',
                            subtext: '$annualPriceStr billed yearly',
                            badge: saving > 0 ? 'SAVE $saving%' : null,
                            isSelected: _selectedPlan == 'annual',
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedPlan = 'annual');
                            },
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      SizedBox(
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
                          onPressed: _isPurchasing || rc.isLoading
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
                              : Text(
                                  trialDurationPhrase != null
                                      ? 'Start my free trial'
                                      : 'Subscribe',
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                    color: Colors.black,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 6),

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

                      const SizedBox(height: 10),

                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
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
                          const _FooterDivider(),
                          _FooterLink(
                            label: 'Have a code?',
                            onTap: _handleReferralCode,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Framed Screenshot ────────────────────────────────────────────────────────
class _FramedScreenshot extends StatelessWidget {
  final String asset;
  final double width;
  final double aspectRatio;
  final bool elevated;

  const _FramedScreenshot({
    required this.asset,
    required this.width,
    required this.aspectRatio,
    this.elevated = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF32323A), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: elevated ? 0.55 : 0.4),
                  blurRadius: elevated ? 28 : 16,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Image.asset(asset, fit: BoxFit.cover),
          ),
        ),
      ),
    );
  }
}

// ─── Trust Badges ─────────────────────────────────────────────────────────────
// These are factual product assurances rather than adoption or rating claims.
class _TrustBadgeData {
  final IconData icon;
  final String stat;
  final String label;

  const _TrustBadgeData({
    required this.icon,
    required this.stat,
    required this.label,
  });
}

const List<_TrustBadgeData> _kTrustBadges = [
  _TrustBadgeData(
    icon: Icons.lock_outline_rounded,
    stat: 'Private',
    label: 'Account protected',
  ),
  _TrustBadgeData(
    icon: Icons.event_available_rounded,
    stat: 'Flexible',
    label: 'Cancel anytime',
  ),
];

class _TrustBadge extends StatelessWidget {
  final _TrustBadgeData badge;

  const _TrustBadge({required this.badge});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF111113),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF26262A), width: 1.0),
      ),
      child: Column(
        children: [
          Icon(
            badge.icon,
            size: 18,
            color: Colors.white.withValues(alpha: 0.75),
          ),
          const SizedBox(height: 6),
          Text(
            badge.stat,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            badge.label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Side-by-side Pricing Card ───────────────────────────────────────────────
class _SideBySidePricingCard extends StatelessWidget {
  final String title;
  final String price;
  final String period;
  final String subtext;
  final String? badge;
  final bool isSelected;
  final VoidCallback onTap;

  const _SideBySidePricingCard({
    required this.title,
    required this.price,
    required this.period,
    required this.subtext,
    this.badge,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : const Color(0xFF131315),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? Colors.white : const Color(0xFF26262A),
              width: 1.0,
            ),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.white.withValues(alpha: 0.08),
                      blurRadius: 18,
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: isSelected
                          ? Colors.black
                          : Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected ? Colors.black : Colors.transparent,
                      border: Border.all(
                        color: isSelected
                            ? Colors.black
                            : Colors.white.withValues(alpha: 0.3),
                        width: 1.5,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Always reserve the badge's space — present or not — so the
              // monthly and annual cards stay the same height either way.
              Opacity(
                opacity: badge != null ? 1 : 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.black.withValues(alpha: 0.08)
                        : const Color(0xFF27272A),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    badge ?? 'SAVE 0%',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.6,
                      color: isSelected
                          ? Colors.black.withValues(alpha: 0.6)
                          : const Color(0xFFE4E4E7),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: Text(
                      price,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.4,
                        color: isSelected ? Colors.black : Colors.white,
                      ),
                    ),
                  ),
                  Text(
                    period,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.black.withValues(alpha: 0.45)
                          : Colors.white.withValues(alpha: 0.4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                subtext,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isSelected
                      ? Colors.black.withValues(alpha: 0.4)
                      : Colors.white.withValues(alpha: 0.35),
                ),
              ),
            ],
          ),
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

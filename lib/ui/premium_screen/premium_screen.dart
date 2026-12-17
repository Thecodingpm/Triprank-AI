import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/premium_screen/paywall_v2_view.dart';
import 'package:trip_pulse_ai/ui/premium_screen/subscription_setup_view.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:url_launcher/url_launcher.dart';

// Lets the first-time/onboarding paywall be closed without subscribing, for
// local testing only. True in debug builds, or in a release/profile build
// explicitly compiled with --dart-define=ALLOW_PAYWALL_TEST_DISMISS=true.
// Always false in the real App Store/Play Store build.
const _kDevAllowDismissOnboardingPaywall =
    kDebugMode || kPaywallTestDismissBuild;

// ─── Amber gold accent ───────────────────────────────────────────────────────
const _kAmber = Color(0xFFFFB800);
const _kAmberDim = Color(0x33FFB800);
const _kBorder = Color(0xFF222222);
const _kCard = Color(0xFF0F0F0F);

class PremiumScreen extends ConsumerStatefulWidget {
  final bool fromOnboarding;
  final String? feature;
  const PremiumScreen({super.key, this.fromOnboarding = false, this.feature});

  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen>
    with TickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnim;
  String _selectedPlan = 'yearly';

  // Feature list shown on the paywall
  static const _features = [
    (
      Icons.picture_as_pdf_rounded,
      'Trip PDF & Mileage Export',
      'Detailed telematics report for driving logs',
    ),
    (
      Icons.replay_rounded,
      'Trip Replay & Telemetry',
      'Relive every drive on a live speed-colored map',
    ),
    (
      Icons.view_in_ar_rounded,
      'Cockpit HUD Mode',
      'Speedometer & G-force projected onto windshield',
    ),
    (
      Icons.psychology_rounded,
      'AI Driving Coach',
      'Personalized driving feedback & score tips',
    ),
    (
      Icons.eco_rounded,
      'Eco Score & Fuel Savings',
      'Track fuel efficiency & reduce brake/tire wear',
    ),
    (
      Icons.leaderboard_rounded,
      'Full Leaderboard',
      'See all rankings — not just the top 3',
    ),
    (
      Icons.trending_up_rounded,
      'Improvement Plans',
      'Custom weekly goals set by AI',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _fadeController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        FirebaseAnalytics.instance.logEvent(
          name: 'paywall_viewed',
          parameters: {
            'from_onboarding': widget.fromOnboarding ? 'true' : 'false',
            'feature': widget.feature ?? 'direct',
          },
        );
      } catch (_) {}

      final rc = ref.read(revenueCatServiceProvider);
      if ((rc.isPremium || ref.read(premiumServiceProvider).isPremium) &&
          mounted) {
        context.go('/');
        return;
      }
      if (rc.offerings == null) {
        ref.read(revenueCatServiceProvider.notifier).reloadOfferings();
      }
    });
  }

  @override
  void dispose() {
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The in-app close button already refuses to hand out dashboard access
    // while hard-gated (see handleClose below) — but without this, the
    // system back gesture/button still pops the route underneath it,
    // bypassing that check entirely and landing the user on the dashboard
    // without ever subscribing or starting the trial.
    final premium = ref.watch(premiumServiceProvider);
    final rc = ref.watch(revenueCatServiceProvider);
    final isHardGated =
        widget.fromOnboarding &&
        !_kDevAllowDismissOnboardingPaywall &&
        !(premium.isPremium || rc.isPremium);

    return PopScope(canPop: !isHardGated, child: _buildContent(context));
  }

  Widget _buildContent(BuildContext context) {
    final premium = ref.watch(premiumServiceProvider);
    final rc = ref.watch(revenueCatServiceProvider);

    ref.listen<PremiumState>(premiumServiceProvider, (prev, next) {
      if (next.isPremium && !(prev?.isPremium ?? false)) context.go('/');
    });

    ref.listen<RevenueCatState>(revenueCatServiceProvider, (prev, next) {
      if (prev == null) return;
      if (!prev.isPremium && next.isPremium) {
        context.go('/');
        return;
      }
      if (prev.isLoading &&
          !next.isLoading &&
          !next.isPremium &&
          next.status == RCStatus.error) {
        showAppToast(
          context,
          message: next.errorMessage ?? 'Purchase could not be completed',
          icon: Icons.error_outline_rounded,
          iconColor: const Color(0xFFFF4757),
        );
      }
      if (next.status == RCStatus.pending && prev.status != RCStatus.pending) {
        showAppToast(
          context,
          message:
              next.errorMessage ??
              'Your payment is processing — Pro unlocks automatically once it clears.',
          icon: Icons.hourglass_top_rounded,
          iconColor: const Color(0xFFFFB800),
        );
      }
    });

    // A hard-gated (fromOnboarding) screen must never let close/back hand
    // out dashboard access on its own — it may only leave once the account
    // is verifiably premium. Closing while status is still loading/errored
    // (e.g. spamming back right after the paywall appears, or forcing an
    // error via airplane mode) must NOT be a free pass.
    final isVerifiedPremium = premium.isPremium || rc.isPremium;
    void handleClose() {
      if (widget.fromOnboarding && !_kDevAllowDismissOnboardingPaywall) {
        if (isVerifiedPremium) context.go('/');
        return;
      }
      if (!context.canPop()) {
        context.go('/');
      } else {
        context.pop();
      }
    }

    final hideCloseWhileFromOnboarding =
        widget.fromOnboarding && !_kDevAllowDismissOnboardingPaywall;

    if (premium.isPremium) return SubscriptionSetupView(onClose: handleClose);
    if (rc.status == RCStatus.loading) {
      return SubscriptionSetupView(
        onClose: hideCloseWhileFromOnboarding ? null : handleClose,
      );
    }
    if (rc.status == RCStatus.error) {
      return SubscriptionSetupView(
        onClose: hideCloseWhileFromOnboarding ? null : handleClose,
        onRetry: () =>
            ref.read(revenueCatServiceProvider.notifier).retryAccessCheck(),
      );
    }
    if (rc.status == RCStatus.pending) {
      // No retry button here on purpose — retrying a pending purchase just
      // creates another pending charge. Access arrives automatically once
      // the payment clears (see RevenueCatService's customer-info listener).
      return SubscriptionSetupView(
        onClose: hideCloseWhileFromOnboarding ? null : handleClose,
        title: 'Payment processing',
        subtitle:
            rc.errorMessage ??
            'Your payment is being verified. Pro unlocks automatically once it clears — usually within a few minutes.',
      );
    }
    if (rc.isPremium) {
      // Keep the handoff frame free of purchase controls while navigation runs.
      return SubscriptionSetupView(onClose: handleClose);
    }
    if (!rc.isPremium) {
      return PaywallV2View(
        // Match the onboarding entry point: the first-time offer is a hard
        // paywall (no dismiss), every other entry (feature upsells, etc.)
        // stays dismissible. Temporarily forced dismissible for dev testing
        // via _kDevAllowDismissOnboardingPaywall above.
        allowDismiss:
            !widget.fromOnboarding || _kDevAllowDismissOnboardingPaywall,
        onClose: handleClose,
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Grid background ──
          Positioned.fill(
            child: Opacity(
              opacity: 0.06,
              child: CustomPaint(painter: _GridPainter()),
            ),
          ),

          FadeTransition(
            opacity: _fadeAnim,
            child: SafeArea(
              child: Column(
                children: [
                  _buildTopBar(premium),
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 48),
                      child: _buildActiveView(rc),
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

  // ── Top bar (Active pro user) ───────────────────────────────────────────────

  Widget _buildTopBar(PremiumState premium) {
    void handleClose() {
      if (widget.fromOnboarding || !context.canPop()) {
        context.go('/');
      } else {
        context.pop();
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: handleClose,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
              child: Icon(
                Icons.close_rounded,
                color: Colors.white.withValues(alpha: 0.35),
                size: 19,
              ),
            ),
          ),
          const Spacer(),
          if (premium.isPremium)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                border: Border.all(color: _kAmber.withValues(alpha: 0.4)),
                borderRadius: BorderRadius.circular(20),
                color: _kAmberDim,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.star_rounded, color: _kAmber, size: 12),
                  SizedBox(width: 5),
                  Text(
                    'PRO ACTIVE',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      color: _kAmber,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ── Top bar (Non-pro: light close + restore) ────────────────────────────────

  Widget _buildTopBarNonPro(RevenueCatState rc) {
    void handleClose() {
      if (widget.fromOnboarding || !context.canPop()) {
        context.go('/');
      } else {
        context.pop();
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Subtle, light cross button so users can dismiss cleanly
          GestureDetector(
            onTap: handleClose,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
              child: Icon(
                Icons.close_rounded,
                color: Colors.white.withValues(alpha: 0.35),
                size: 18,
              ),
            ),
          ),

          // Subtle Restore button
          GestureDetector(
            onTap: rc.isLoading
                ? null
                : () async {
                    final restored = await ref
                        .read(revenueCatServiceProvider.notifier)
                        .restorePurchases();
                    if (!mounted) return;
                    if (restored) {
                      showAppSuccessDialog(
                        context,
                        title: 'Purchases Restored',
                        message: 'Your Pro subscription is active again.',
                      );
                    } else {
                      showAppToast(
                        context,
                        message: 'No active subscription found',
                        icon: Icons.info_outline_rounded,
                        iconColor: Colors.white38,
                      );
                    }
                  },
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Text(
                'RESTORE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.35),
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── CLEAN MINIMAL PAYWALL (Rank / HUD Gate Clone · 100% Non-scrollable) ──

  // ignore: unused_element
  Widget _buildMinimalPaywall(RevenueCatState rc) {
    final isHelmet = widget.feature == 'helmet';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(
        children: [
          // Top bar: subtle X on left, RESTORE on right
          _buildTopBarNonPro(rc),

          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // ── Arc Hero (Clone of Rank / HUD Gate) ──
                _buildArcHero(isHelmet),

                // ── Titles & Description ──
                _buildGateTitleSection(isHelmet),

                // ── Pricing Plan Selector (_GatePlanTile) ──
                _buildPlanSelector(rc),

                // ── CTA Button & Fine Print ──
                _buildCTASection(rc, isHelmet),
              ],
            ),
          ),

          const SizedBox(height: 6),
        ],
      ),
    );
  }

  // ── Arc Hero (Tachometer Arc + Glowing Emblem) ────────────────────────────

  Widget _buildArcHero(bool isHelmet) {
    final accentColor = isHelmet ? _kAmber : Colors.white;

    return SizedBox(
      width: 170,
      height: 120,
      child: CustomPaint(
        painter: _GateArcPainter(arcColor: accentColor, glowColor: accentColor),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
                border: Border.all(color: accentColor.withValues(alpha: 0.2)),
                boxShadow: [
                  BoxShadow(
                    color: accentColor.withValues(alpha: 0.15),
                    blurRadius: 24,
                    spreadRadius: 4,
                  ),
                ],
              ),
              child: Icon(
                isHelmet
                    ? Icons.sports_motorsports_rounded
                    : Icons.workspace_premium_rounded,
                color: accentColor,
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Titles & Description (Cockpit Typography) ─────────────────────────────

  Widget _buildGateTitleSection(bool isHelmet) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Sub-label
        Text(
          isHelmet
              ? 'TRIPRANK PRO · ADVANCED TELEMETRY'
              : 'TRIPRANK PRO · ALL ACCESS',
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w900,
            letterSpacing: 4,
            color: Colors.white.withValues(alpha: 0.32),
          ),
        ),
        const SizedBox(height: 8),

        // Headline
        Text(
          isHelmet ? 'Unlock Detailed Telemetry' : 'Unlock Your Full Potential',
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            height: 1.1,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),

        // Features explanation
        Text(
          isHelmet
              ? 'High-frequency telemetry analysis,\nlong-term score trends & complete driver history.'
              : '3D Route Replay  ·  AI Driving Coach  ·  Long-Term Trends  ·  Global Leaderboard',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            color: Colors.white.withValues(alpha: 0.4),
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ── Pricing Plan Selector (_GatePlanTile) ─────────────────────────────────

  Widget _buildPlanSelector(RevenueCatState rc) {
    final pkgs = ref.read(revenueCatServiceProvider.notifier).packages;
    final monthlyPkg = pkgs?.monthly;
    final yearlyPkg = pkgs?.yearly;
    final lifetimePkg = pkgs?.lifetime;

    final rawMonthly = monthlyPkg?.storeProduct.priceString ?? r'$4.99';
    final rawYearly = yearlyPkg?.storeProduct.priceString ?? r'$39.99';
    final rawLifetime = lifetimePkg?.storeProduct.priceString ?? r'$99.99';

    final monthlyPrice = _cleanPrice(rawMonthly);
    final yearlyPrice = _cleanPrice(rawYearly);
    final lifetimePrice = _cleanPrice(rawLifetime);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _GatePlanTile(
                label: 'MONTHLY',
                price: monthlyPrice,
                sub: 'per month',
                isSelected: _selectedPlan == 'monthly',
                onTap: () => setState(() => _selectedPlan = 'monthly'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _GatePlanTile(
                label: 'YEARLY',
                price: yearlyPrice,
                sub: 'billed annually',
                badge: '🔥 SAVE 58%',
                badgeColor: _kAmber,
                isSelected: _selectedPlan == 'yearly',
                onTap: () => setState(() => _selectedPlan = 'yearly'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _GatePlanTile(
          label: 'LIFETIME ACCESS',
          price: lifetimePrice,
          sub: 'one-time purchase · pay once, keep forever',
          badge: '👑 VIP PASS',
          badgeColor: _kAmber,
          isFullWidth: true,
          isSelected: _selectedPlan == 'lifetime',
          onTap: () => setState(() => _selectedPlan = 'lifetime'),
        ),
      ],
    );
  }

  // ── CTA Button & Fine Print ───────────────────────────────────────────────

  Widget _buildCTASection(RevenueCatState rc, bool isHelmet) {
    final isLifetime = _selectedPlan == 'lifetime';
    final isYearly = _selectedPlan == 'yearly';
    final pkgs = ref.watch(revenueCatServiceProvider.notifier).packages;
    final packagesReady = pkgs != null;
    final isLoadingOrWaiting = rc.isLoading || !packagesReady;

    final ctaText = isLifetime
        ? 'GET LIFETIME ACCESS  →'
        : (isYearly ? 'GET YEARLY PRO  →' : 'GET MONTHLY PRO  →');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: isLoadingOrWaiting
              ? () async {
                  if (!packagesReady) {
                    final isConfigured = await ref
                        .read(revenueCatServiceProvider.notifier)
                        .isConfigured;
                    if (!isConfigured) {
                      if (mounted) {
                        showAppToast(
                          context,
                          message:
                              'Store is currently unavailable on this device.',
                          icon: Icons.info_outline_rounded,
                          iconColor: _kAmber,
                        );
                      }
                      return;
                    }
                    await ref
                        .read(revenueCatServiceProvider.notifier)
                        .reloadOfferings();
                  }
                }
              : () async {
                  final freshPkgs = ref
                      .read(revenueCatServiceProvider.notifier)
                      .packages;
                  final pkg = _selectedPlan == 'monthly'
                      ? freshPkgs?.monthly
                      : (_selectedPlan == 'lifetime'
                            ? freshPkgs?.lifetime
                            : freshPkgs?.yearly);

                  if (pkg != null) {
                    await ref
                        .read(revenueCatServiceProvider.notifier)
                        .purchasePackage(pkg);
                  } else {
                    showAppToast(
                      context,
                      message: 'Loading store... please tap again.',
                      icon: Icons.hourglass_top_rounded,
                      iconColor: const Color(0xFFFFB800),
                    );
                    await ref
                        .read(revenueCatServiceProvider.notifier)
                        .reloadOfferings();
                  }
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: isLifetime || isYearly
                  ? const Color(0xFFFFB800)
                  : Colors.white,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: (isLifetime || isYearly ? _kAmber : Colors.white)
                      .withValues(alpha: 0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Center(
              child: rc.isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : Text(
                      ctaText,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2,
                        color: Colors.black,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Cancel anytime in ${defaultTargetPlatform == TargetPlatform.iOS ? 'the App Store' : 'Google Play'}  ·  Restore purchases',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 9.5,
            color: Colors.white.withValues(alpha: 0.25),
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: () => launchUrl(
                Uri.parse(
                  'https://thecodingpm.github.io/privacy-policy/TripRankTerms.html',
                ),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(
                'Terms',
                style: TextStyle(
                  fontSize: 9,
                  color: Colors.white.withValues(alpha: 0.2),
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white24,
                ),
              ),
            ),
            Text(
              '  ·  ',
              style: TextStyle(
                fontSize: 9,
                color: Colors.white.withValues(alpha: 0.15),
              ),
            ),
            GestureDetector(
              onTap: () => launchUrl(
                Uri.parse(
                  'https://thecodingpm.github.io/privacy-policy/TripRank.html',
                ),
                mode: LaunchMode.externalApplication,
              ),
              child: Text(
                'Privacy',
                style: TextStyle(
                  fontSize: 9,
                  color: Colors.white.withValues(alpha: 0.2),
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white24,
                ),
              ),
            ),
            if (widget.fromOnboarding) ...[
              Text(
                '  ·  ',
                style: TextStyle(
                  fontSize: 9,
                  color: Colors.white.withValues(alpha: 0.15),
                ),
              ),
              GestureDetector(
                onTap: () => context.go('/'),
                child: Text(
                  'Skip',
                  style: TextStyle(
                    fontSize: 9,
                    color: Colors.white.withValues(alpha: 0.35),
                    decoration: TextDecoration.underline,
                    decorationColor: Colors.white24,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  // ── ACTIVE (pro) view ────────────────────────────────────────────────────

  Widget _buildActiveView(RevenueCatState rc) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        _buildActiveHero(rc),
        const SizedBox(height: 32),

        // ── Plan switcher / upgrade ──
        _sectionLabel('CHANGE PLAN OR UPGRADE'),
        const SizedBox(height: 12),
        _buildPlanSelector(rc),
        const SizedBox(height: 16),
        _buildUpgradeCTA(rc),
        const SizedBox(height: 12),
        _buildManageGooglePlayButton(),

        const SizedBox(height: 36),
        _sectionLabel('YOUR PRO FEATURES'),
        const SizedBox(height: 12),
        _buildFeatureList(),
      ],
    );
  }

  // ── Hero (active/pro) ────────────────────────────────────────────────────

  Widget _buildActiveHero(RevenueCatState rc) {
    final activeProd = rc.activeProductId ?? '';
    String planLabel = 'ACTIVE PRO MEMBER';
    if (activeProd.contains('lifetime')) {
      planLabel = '👑 LIFETIME VIP PASS';
    } else if (activeProd.contains('year') || activeProd.contains('annual')) {
      planLabel = 'YEARLY PRO PASS';
    } else if (activeProd.contains('month')) {
      planLabel = 'MONTHLY PRO PASS';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _kAmber.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: _kAmber.withValues(alpha: 0.06),
            blurRadius: 30,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _kAmberDim,
              border: Border.all(color: _kAmber.withValues(alpha: 0.4)),
            ),
            child: const Icon(Icons.star_rounded, color: _kAmber, size: 26),
          ),
          const SizedBox(height: 14),
          const Text(
            'YOU\'RE PRO',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              letterSpacing: 3,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            planLabel,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _kAmber,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'All premium features are unlocked',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.35),
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  String _cleanPrice(String price) {
    return price.replaceAll(RegExp(r'[\.,]00?(?!\d)'), '');
  }

  Widget _buildUpgradeCTA(RevenueCatState rc) {
    final isLifetime = _selectedPlan == 'lifetime';
    final ctaText = isLifetime
        ? 'UPGRADE TO LIFETIME PRO  👑'
        : 'SWITCH TO ${_selectedPlan.toUpperCase()} PLAN  →';

    return GestureDetector(
      onTap: rc.isLoading
          ? null
          : () async {
              final pkgs = ref
                  .read(revenueCatServiceProvider.notifier)
                  .packages;
              final pkg = _selectedPlan == 'monthly'
                  ? pkgs?.monthly
                  : (_selectedPlan == 'lifetime'
                        ? pkgs?.lifetime
                        : pkgs?.yearly);

              if (pkg != null) {
                await ref
                    .read(revenueCatServiceProvider.notifier)
                    .purchasePackage(pkg);
              } else {
                showAppToast(
                  context,
                  message: 'Store connection unavailable. Try again later.',
                  icon: Icons.error_outline_rounded,
                  iconColor: const Color(0xFFFF4757),
                );
              }
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: isLifetime ? const Color(0xFFFFB800) : Colors.white,
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: (isLifetime ? _kAmber : Colors.white).withValues(
                alpha: 0.2,
              ),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: rc.isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.black,
                  ),
                )
              : Text(
                  ctaText,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: Colors.black,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildManageGooglePlayButton() {
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final storeName = isIos ? 'APP STORE' : 'GOOGLE PLAY';
    final storeUrl = isIos
        ? 'https://apps.apple.com/account/subscriptions'
        : 'https://play.google.com/store/account/subscriptions';

    return GestureDetector(
      onTap: () async {
        final uri = Uri.parse(storeUrl);
        try {
          await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {
          if (!mounted) return;
          showAppToast(
            context,
            message: 'Open $storeName > Subscriptions to manage.',
            icon: Icons.info_outline_rounded,
          );
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF14141E),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF242436)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.open_in_new_rounded,
              color: Colors.white60,
              size: 14,
            ),
            const SizedBox(width: 8),
            Text(
              'MANAGE SUBSCRIPTION ON $storeName',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Feature list ─────────────────────────────────────────────────────────

  Widget _buildFeatureList() {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        children: [
          for (int i = 0; i < _features.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: _kAmberDim,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(_features[i].$1, color: _kAmber, size: 17),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _features[i].$2,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _features[i].$3,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.35),
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.check_circle_rounded,
                    color: _kAmber,
                    size: 18,
                  ),
                ],
              ),
            ),
            if (i < _features.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: 0.05),
                indent: 18,
                endIndent: 18,
              ),
          ],
        ],
      ),
    );
  }

  // ── Promo code section ───────────────────────────────────────────────────

  // ── Section label ────────────────────────────────────────────────────────

  Widget _sectionLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 8,
        fontWeight: FontWeight.w900,
        letterSpacing: 2.5,
        color: Colors.white.withValues(alpha: 0.3),
      ),
    );
  }
}

// ── Arc painter (Cockpit Tachometer Arc) ────────────────────────────────────

class _GateArcPainter extends CustomPainter {
  final Color arcColor;
  final Color glowColor;

  const _GateArcPainter({
    this.arcColor = Colors.white,
    this.glowColor = Colors.white,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.62);
    final radius = size.width * 0.43;
    const startAngle = math.pi * 1.15;
    const sweepAngle = math.pi * 0.7;

    // glow
    final glowPaint = Paint()
      ..color = glowColor.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      glowPaint,
    );

    // main arc
    final arcPaint = Paint()
      ..color = arcColor.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngle,
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// ── Plan tile (Cockpit Tech Card) ───────────────────────────────────────────

class _GatePlanTile extends StatelessWidget {
  final String label;
  final String price;
  final String sub;
  final String? badge;
  final Color? badgeColor;
  final bool isFullWidth;
  final bool isSelected;
  final VoidCallback onTap;

  const _GatePlanTile({
    required this.label,
    required this.price,
    required this.sub,
    this.badge,
    this.badgeColor,
    this.isFullWidth = false,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBadgeColor = badgeColor ?? const Color(0xFFFFB800);
    final effectiveTextColor = badgeColor ?? Colors.white70;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: isFullWidth ? double.infinity : null,
        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? (badgeColor != null
                    ? badgeColor!.withValues(alpha: 0.08)
                    : const Color(0xFFFFB800).withValues(alpha: 0.08))
              : const Color(0xFF0D0D0D),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isSelected
                ? (badgeColor ?? const Color(0xFFFFB800))
                : const Color(0xFF282828),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: isSelected
                        ? const Color(0xFFFFB800)
                        : Colors.white38,
                  ),
                ),
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: effectiveBadgeColor),
                      borderRadius: BorderRadius.circular(2),
                      color: effectiveBadgeColor.withValues(alpha: 0.15),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                        fontSize: 7.5,
                        fontWeight: FontWeight.w900,
                        color: effectiveTextColor,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                price,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: isSelected ? Colors.white : Colors.white70,
                  height: 1,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                color: isSelected
                    ? Colors.white.withValues(alpha: 0.5)
                    : Colors.white24,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Grid painter ─────────────────────────────────────────────────────────────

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

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:trip_pulse_ai/services/revenue_cat/purchase_plan.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';

/// TripRank's paywall — deliberately minimal: one line, one short feature
/// list, pricing pinned at the bottom. No screenshots, no carousel, no
/// trust badges — those just competed with the thing that actually matters,
/// the offer.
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

class _EnroadPaywallViewState extends ConsumerState<EnroadPaywallView>
    with TickerProviderStateMixin {
  // 'annual', or 'secondary' (weekly, or monthly where weekly isn't live).
  // Defaults to annual — the higher-revenue plan is what's pre-selected.
  String _selectedPlan = 'annual';

  // The close button is replaced by a countdown ring for the first few
  // seconds, so the paywall can't be bounced off instantly — it has to be
  // looked at first.
  late final AnimationController _closeCooldown = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );

  @override
  void initState() {
    super.initState();
    if (widget.allowDismiss) _closeCooldown.forward();
  }

  @override
  void dispose() {
    _closeCooldown.dispose();
    super.dispose();
  }

  bool _isPurchasing = false;
  bool _isRestoring = false;
  Future<void> _handleContinue(RevenueCatState rc) async {
    HapticFeedback.mediumImpact();
    setState(() => _isPurchasing = true);

    try {
      final notifier = ref.read(revenueCatServiceProvider.notifier);
      final offerings = ref.read(revenueCatServiceProvider).offerings;
      final pkg = packageForPlan(
        offerings,
        _selectedPlan == 'annual' ? 'annual' : secondaryPlanFor(offerings),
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
    final isWeekly = secondaryPlanFor(rc.offerings) == 'weekly';
    final secondaryPkg = packageForPlan(
      rc.offerings,
      isWeekly ? 'weekly' : 'monthly',
    );

    final annualPriceStr = yearlyPkg?.storeProduct.priceString ?? '\$49.99';
    final annualPrice = yearlyPkg?.storeProduct.price ?? 49.99;
    final secondaryPrice = secondaryPkg?.storeProduct.price ?? 9.99;
    final secondaryPriceStr =
        secondaryPkg?.storeProduct.priceString ?? '\$9.99';
    final secondaryPeriod = isWeekly ? 'week' : 'month';
    // What a year on the secondary plan would cost: the "full price" the
    // yearly plan is compared against.
    final secondaryPerYear = secondaryPrice * (isWeekly ? 52 : 12);
    final comparable =
        secondaryPrice > 0 &&
        (yearlyPkg == null ||
            yearlyPkg.storeProduct.currencyCode ==
                secondaryPkg?.storeProduct.currencyCode);
    final saving = comparable
        ? ((1 - annualPrice / secondaryPerYear) * 100).round().clamp(1, 99)
        : 58;
    final annualPerWeekStr = yearlyPkg?.storeProduct.pricePerWeekString;
    // Trial terms come straight from the store product (whatever's actually
    // configured in App Store Connect / Play Console), never guessed —
    // periodNumberOfUnits/periodUnit reflect the real trial length.
    final selectedPkg = _selectedPlan == 'annual' ? yearlyPkg : secondaryPkg;
    final secondaryTrial = secondaryPkg?.storeProduct.introductoryPrice;
    final secondaryTrialDays =
        secondaryTrial != null &&
            secondaryTrial.price == 0 &&
            secondaryTrial.periodUnit == PeriodUnit.day
        ? secondaryTrial.periodNumberOfUnits
        : null;
    final annualTrial = yearlyPkg?.storeProduct.introductoryPrice;
    final annualTrialDays =
        annualTrial != null &&
            annualTrial.price == 0 &&
            annualTrial.periodUnit == PeriodUnit.day
        ? annualTrial.periodNumberOfUnits
        : null;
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
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && widget.allowDismiss && _closeCooldown.isCompleted) {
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
                      // No center icon here — the glyph gets its one
                      // appearance as the hero below, not a second time here.
                      const Expanded(child: SizedBox.shrink()),
                      SizedBox(
                        width: 60,
                        child: widget.allowDismiss
                            ? Align(
                                alignment: Alignment.centerRight,
                                child: AnimatedBuilder(
                                  animation: _closeCooldown,
                                  builder: (context, _) {
                                    if (!_closeCooldown.isCompleted) {
                                      return SizedBox(
                                        width: 32,
                                        height: 32,
                                        child: CircularProgressIndicator(
                                          value: _closeCooldown.value,
                                          strokeWidth: 2,
                                          backgroundColor: Colors.white
                                              .withValues(alpha: 0.12),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                Colors.white.withValues(
                                                  alpha: 0.5,
                                                ),
                                              ),
                                        ),
                                      );
                                    }
                                    return GestureDetector(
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
                                    );
                                  },
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),

                // ── 2. MINIMAL CONTENT: one line + a plain feature list ──
                // Centered in the available space rather than pinned to the
                // top, so a short block like this doesn't leave a dead gap
                // above the pricing cards; still scrollable as a safety net
                // for small screens or large accessibility text sizes.
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 32,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // The glyph's one appearance on this whole
                                  // screen — plain white, no glow.
                                  ColorFiltered(
                                    colorFilter: const ColorFilter.mode(
                                      Colors.white,
                                      BlendMode.srcIn,
                                    ),
                                    child: Image.asset(
                                      'assets/icons/app_icon_glyph.png',
                                      width: 64,
                                      height: 64,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  const Text(
                                    'Unlock TripRank Pro',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.4,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Get more from every drive.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 32),
                                  for (final feature in _kFeatures)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 18,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.star_border_rounded,
                                            size: 20,
                                            color: Colors.white.withValues(
                                              alpha: 0.85,
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Text(
                                              feature,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                            ),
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
                    },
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
                      _PricingChoiceCard(
                        title: annualTrialDays != null
                            ? '$annualTrialDays-Day Free Trial'
                            : 'Yearly Plan',
                        detail: annualTrialDays != null
                            ? 'then $annualPriceStr per year'
                            : annualPerWeekStr != null
                            ? '$annualPriceStr per year · $annualPerWeekStr/week'
                            : '$annualPriceStr per year',
                        badge: saving > 0 ? 'SAVE $saving%' : null,
                        isSelected: _selectedPlan == 'annual',
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedPlan = 'annual');
                        },
                      ),
                      const SizedBox(height: 10),
                      _PricingChoiceCard(
                        title: secondaryTrialDays != null
                            ? '$secondaryTrialDays-Day Free Trial'
                            : (isWeekly ? 'Weekly Plan' : 'Monthly Plan'),
                        detail: secondaryTrialDays != null
                            ? 'then $secondaryPriceStr per $secondaryPeriod'
                            : '$secondaryPriceStr per $secondaryPeriod',
                        isSelected: _selectedPlan == 'secondary',
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _selectedPlan = 'secondary');
                        },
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
                                      ? 'Start Free Trial'
                                      : 'Unlock Now',
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.3,
                                    color: Colors.black,
                                  ),
                                ),
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Billing terms for the selected plan, read from the
                      // store product so they always match what's charged.
                      Text(
                        trialDurationPhrase != null
                            ? '$trialDurationPhrase free, then '
                                  '${selectedPkg?.storeProduct.priceString ?? secondaryPriceStr}'
                                  ' per ${_selectedPlan == 'annual' ? 'year' : secondaryPeriod}. Cancel anytime.'
                            : _selectedPlan == 'annual'
                            ? 'Billed $annualPriceStr per year. Cancel anytime.'
                            : 'Billed $secondaryPriceStr per $secondaryPeriod. Cancel anytime.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: Colors.white.withValues(alpha: 0.5),
                        ),
                      ),

                      const SizedBox(height: 6),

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

// ─── Feature List ─────────────────────────────────────────────────────────────
// One consistent icon (a plain outline star) for every row instead of a
// different icon per feature — reads as one calm list, not five tiny
// mismatched glyphs competing for attention.
const List<String> _kFeatures = [
  'Global & city leaderboards',
  'Full driving analytics',
  'Long-term trends & history',
  '3D route replays & cockpit',
  'Advanced trip insights',
];

// ─── Side-by-side Pricing Card ───────────────────────────────────────────────
class _PricingChoiceCard extends StatelessWidget {
  final String title;
  final String detail;
  final String? badge;
  final bool isSelected;
  final VoidCallback onTap;

  const _PricingChoiceCard({
    required this.title,
    required this.detail,
    this.badge,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF18181B) : const Color(0xFF131315),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? Colors.white : const Color(0xFF26262A),
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.16),
                    blurRadius: 24,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge!,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.3,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    detail,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.white.withValues(
                        alpha: isSelected ? 0.75 : 0.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? Colors.white : Colors.transparent,
                border: Border.all(
                  color: isSelected
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.32),
                  width: 1.8,
                ),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: Colors.black,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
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

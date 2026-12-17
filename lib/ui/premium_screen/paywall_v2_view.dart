import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:trip_pulse_ai/services/revenue_cat/purchase_plan.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';
import 'package:url_launcher/url_launcher.dart';

/// Three candidate looks for the replacement paywall (see
/// docs/paywall-research.md section 5). All share the same purchase logic and
/// compliance copy and follow one rule set: flat surfaces (no glows or
/// gradients), a single accent, a fixed corner scale and tabular price digits.
enum PaywallVariant { mono, teal, light }

enum _PlanLayout { sideBySide, stacked, list }

enum _FeatureLayout { columns, grouped, plain }

/// Corner scale: actions are pills, cards 16, chips and icon tiles 8.
const _rCard = 16.0;
const _rChip = 8.0;

class _Palette {
  final Color bg;
  final Color surface;
  final Color surfaceSelected;
  final Color text;
  final Color sub;
  final Color line;
  final Color accent;
  final Color onAccent;
  final bool centered;
  final _PlanLayout plans;
  final _FeatureLayout features;
  final Brightness brightness;

  const _Palette({
    required this.bg,
    required this.surface,
    required this.surfaceSelected,
    required this.text,
    required this.sub,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.centered,
    required this.plans,
    required this.features,
    required this.brightness,
  });

  static const mono = _Palette(
    bg: Color(0xFF000000),
    surface: Color(0xFF111113),
    surfaceSelected: Color(0xFF111113),
    text: Color(0xFFFFFFFF),
    sub: Color(0xFF8E8E93),
    line: Color(0xFF2C2C2E),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF000000),
    centered: true,
    plans: _PlanLayout.sideBySide,
    features: _FeatureLayout.columns,
    brightness: Brightness.dark,
  );

  static const teal = _Palette(
    bg: Color(0xFF000000),
    surface: Color(0xFF111113),
    surfaceSelected: Color(0xFF1A1A1D),
    text: Color(0xFFFFFFFF),
    sub: Color(0xFF8E8E93),
    line: Color(0xFF2C2C2E),
    accent: Color(0xFF2DD4BF),
    onAccent: Color(0xFF04201C),
    centered: true,
    plans: _PlanLayout.stacked,
    features: _FeatureLayout.grouped,
    brightness: Brightness.dark,
  );

  static const light = _Palette(
    bg: Color(0xFF000000),
    surface: Color(0xFF111113),
    surfaceSelected: Color(0xFF111113),
    text: Color(0xFFFFFFFF),
    sub: Color(0xFF8E8E93),
    line: Color(0xFF2C2C2E),
    accent: Color(0xFF0A84FF),
    onAccent: Color(0xFFFFFFFF),
    centered: true,
    plans: _PlanLayout.list,
    features: _FeatureLayout.plain,
    brightness: Brightness.dark,
  );

  static _Palette of(PaywallVariant v) => switch (v) {
    PaywallVariant.mono => mono,
    PaywallVariant.teal => teal,
    PaywallVariant.light => light,
  };
}

const _tabular = [FontFeature.tabularFigures()];

class PaywallV2View extends ConsumerStatefulWidget {
  final VoidCallback onClose;
  final bool allowDismiss;
  final PaywallVariant variant;

  const PaywallV2View({
    super.key,
    required this.onClose,
    this.allowDismiss = true,
    this.variant = PaywallVariant.light,
  });

  @override
  ConsumerState<PaywallV2View> createState() => _PaywallV2ViewState();
}

class _PaywallV2ViewState extends ConsumerState<PaywallV2View> {
  static const _termsUrl =
      'https://thecodingpm.github.io/privacy-policy/TripRankTerms.html';
  static const _privacyUrl =
      'https://thecodingpm.github.io/privacy-policy/TripRank.html';

  /// 'annual' (what the toggle resolves to) or 'secondary' (weekly/monthly,
  /// only reachable through "View all plans").
  String _selected = 'annual';

  /// Free-trial toggle, off by default: off = yearly without a trial (low
  /// price), on = yearly with a 3-day trial (higher price).
  bool _trialOn = false;

  /// "View all plans" reveals the weekly (or monthly) plan.
  bool _showAll = false;
  bool _isPurchasing = false;
  bool _isRestoring = false;

  _Palette get _p => _Palette.of(widget.variant);

  static String? _freeTrialPhrase(Package? pkg) {
    final trial = pkg?.storeProduct.introductoryPrice;
    if (trial == null || trial.price != 0) return null;
    final n = trial.periodNumberOfUnits;
    final unit = switch (trial.periodUnit) {
      PeriodUnit.day => n == 1 ? 'day' : 'days',
      PeriodUnit.week => n == 1 ? 'week' : 'weeks',
      PeriodUnit.month => n == 1 ? 'month' : 'months',
      PeriodUnit.year => n == 1 ? 'year' : 'years',
      PeriodUnit.unknown => null,
    };
    return unit == null ? null : '$n $unit';
  }

  void _select(String plan) {
    if (_selected == plan) return;
    HapticFeedback.selectionClick();
    setState(() => _selected = plan);
  }

  void _setTrial(bool on) {
    HapticFeedback.selectionClick();
    setState(() {
      _trialOn = on;
      _selected = 'annual';
    });
  }

  /// Every annual package across all offerings, current offering first.
  static List<Package> _annualPackages(Offerings? o) {
    if (o == null) return const [];
    final offerings = [
      if (o.current != null) o.current!,
      ...o.all.values.where((x) => x.identifier != o.current?.identifier),
    ];
    return [
      for (final off in offerings)
        for (final pkg in off.availablePackages)
          if (pkg.packageType == PackageType.annual) pkg,
    ];
  }

  static _Offer _offerOf(Package pkg) => _Offer(
    pkg: pkg,
    type: pkg.packageType,
    price: pkg.storeProduct.priceString,
    perMonth: pkg.packageType == PackageType.annual
        ? pkg.storeProduct.pricePerMonthString
        : null,
    trial: _freeTrialPhrase(pkg),
  );

  Future<void> _purchase(_Offer? offer) async {
    final notifier = ref.read(revenueCatServiceProvider.notifier);
    final pkg = offer?.pkg;
    if (offer == null) {
      await notifier.reloadOfferings();
      return;
    }
    if (pkg == null) {
      showAppToast(
        context,
        message:
            'Design preview only: the yearly trial product is not set up in '
            'the store yet.',
        icon: Icons.info_outline,
        iconColor: Colors.white,
      );
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _isPurchasing = true);
    try {
      final ok = await notifier.purchasePackage(pkg);
      if (mounted && !ok) {
        final msg = ref.read(revenueCatServiceProvider).errorMessage;
        if (msg != null) {
          showAppToast(
            context,
            message: msg,
            icon: Icons.info_outline,
            iconColor: Colors.white,
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isPurchasing = false);
    }
  }

  Future<void> _restore() async {
    if (_isRestoring) return;
    HapticFeedback.lightImpact();
    setState(() => _isRestoring = true);
    try {
      final restored = await ref
          .read(revenueCatServiceProvider.notifier)
          .restorePurchases();
      if (!mounted) return;
      showAppToast(
        context,
        message: restored
            ? 'Purchases restored.'
            : 'No active subscription found for this Apple account.',
        icon: Icons.info_outline,
        iconColor: Colors.white,
      );
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final rc = ref.watch(revenueCatServiceProvider);
    final annuals = _annualPackages(rc.offerings);
    final plainPkg =
        annuals.where((x) => _freeTrialPhrase(x) == null).firstOrNull ??
        packageForPlan(rc.offerings, 'annual');
    final trialPkg = annuals
        .where((x) => _freeTrialPhrase(x) != null)
        .firstOrNull;
    final isWeekly = secondaryPlanFor(rc.offerings) == 'weekly';
    final otherPkg = packageForPlan(
      rc.offerings,
      isWeekly ? 'weekly' : 'monthly',
    );

    final plainOffer = plainPkg == null ? null : _offerOf(plainPkg);
    // The yearly-with-trial product has to exist in the store. In debug
    // builds, while it doesn't, a clearly-labelled placeholder is shown so
    // the design can be reviewed; it cannot be purchased.
    final trialOffer = trialPkg != null
        ? _offerOf(trialPkg)
        : (kDebugMode && plainOffer != null
              ? const _Offer(
                  pkg: null,
                  type: PackageType.annual,
                  price: '\$49.99',
                  perMonth: '\$4.17',
                  trial: '3 days',
                )
              : null);
    final mainOffer = _trialOn ? (trialOffer ?? plainOffer) : plainOffer;
    final otherOffer = otherPkg == null ? null : _offerOf(otherPkg);
    final loaded = mainOffer != null;
    final loading = !loaded && rc.isLoading;
    final hasToggle = trialOffer != null && plainOffer != null;
    final collapsed = !_showAll || otherOffer == null;

    final selectedOffer = (_selected == 'secondary' && !collapsed)
        ? otherOffer
        : mainOffer;

    // "Save X%" against paying weekly/monthly for a full year.
    int? saving;
    final mainPkg = mainOffer?.pkg;
    if (mainPkg != null &&
        otherPkg != null &&
        mainPkg.storeProduct.currencyCode ==
            otherPkg.storeProduct.currencyCode) {
      final otherPerYear = otherPkg.storeProduct.price * (isWeekly ? 52 : 12);
      if (otherPerYear > 0) {
        saving = ((1 - mainPkg.storeProduct.price / otherPerYear) * 100)
            .round()
            .clamp(1, 99);
      }
    }

    _Plan planOf(_Offer o, String id, {bool best = false, int? save}) {
      final title = switch (o.type) {
        PackageType.annual => 'Yearly',
        PackageType.weekly => 'Weekly',
        _ => 'Monthly',
      };
      return _Plan(
        id: id,
        title: title,
        badge: best ? 'Best value' : null,
        // No trial chip on any plan card: the toggle row, the button and the
        // footer already say it. (Weekly's store trial is not shown here.)
        trialBadge: null,
        price: o.price,
        per: o.per,
        sub: o.perMonth,
        subSuffix: '/month',
        save: save == null
            ? null
            : 'Save $save% vs. ${isWeekly ? 'weekly' : 'monthly'}',
        semantics: '$title, ${o.price} per ${o.per}',
      );
    }

    final align = p.centered
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: p.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && widget.allowDismiss) widget.onClose();
        },
        child: Scaffold(
          backgroundColor: p.bg,
          body: SafeArea(
            child: Column(
              children: [
                _header(p),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: box.maxHeight),
                        child: IntrinsicHeight(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                            child: Column(
                              crossAxisAlignment: align,
                              children: [
                                _Logo(p),
                                const SizedBox(height: 18),
                                Text(
                                  'Unlock TripRank Pro',
                                  textAlign: p.centered
                                      ? TextAlign.center
                                      : TextAlign.start,
                                  style: TextStyle(
                                    fontSize: 32,
                                    height: 1.1,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.8,
                                    color: p.text,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Get more from every drive.',
                                  style: TextStyle(fontSize: 16, color: p.sub),
                                ),
                                const Spacer(),
                                _Features(p),
                                const Spacer(),
                                if (loading)
                                  _Skeleton(p)
                                else if (!loaded)
                                  _LoadError(
                                    p: p,
                                    onRetry: () => ref
                                        .read(
                                          revenueCatServiceProvider.notifier,
                                        )
                                        .reloadOfferings(),
                                  )
                                else ...[
                                  _Plans(
                                    p: p,
                                    selected: _selected,
                                    onSelect: _select,
                                    collapsed: collapsed,
                                    plans: [
                                      planOf(
                                        mainOffer,
                                        'annual',
                                        best: true,
                                        save: saving,
                                      ),
                                      if (otherOffer != null)
                                        planOf(otherOffer, 'secondary'),
                                    ],
                                  ),
                                  if (hasToggle) ...[
                                    const SizedBox(height: 12),
                                    _TrialToggle(
                                      p: p,
                                      on: _trialOn,
                                      onChanged: _setTrial,
                                      subtitle: _trialOn
                                          ? '${trialOffer.trial} free, then ${trialOffer.price}/year'
                                          : 'Off: no trial, pay now',
                                    ),
                                  ],
                                  if (collapsed && otherOffer != null)
                                    TextButton(
                                      onPressed: () {
                                        HapticFeedback.selectionClick();
                                        setState(() => _showAll = true);
                                      },
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(60, 36),
                                      ),
                                      child: Text(
                                        'View all plans',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                          color: p.sub,
                                        ),
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _bottom(p, selectedOffer, loaded),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(_Palette p) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
    child: Row(
      children: [
        TextButton(
          onPressed: _restore,
          style: TextButton.styleFrom(minimumSize: const Size(60, 44)),
          child: Text(
            _isRestoring ? '...' : 'Restore',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: p.sub,
            ),
          ),
        ),
        const Spacer(),
        if (widget.allowDismiss)
          IconButton(
            tooltip: 'Close',
            onPressed: () {
              HapticFeedback.lightImpact();
              widget.onClose();
            },
            icon: Icon(Icons.close_rounded, color: p.text, size: 20),
            style: IconButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: p.line.withValues(alpha: 0.6),
            ),
          ),
      ],
    ),
  );

  Widget _bottom(_Palette p, _Offer? offer, bool loaded) {
    String footer = '';
    if (offer != null) {
      // One line on purpose: price, period, cancellation.
      footer = offer.trial != null
          ? '${offer.trial} free, then ${offer.price}/${offer.per}. '
                'Cancel anytime.'
          : '${offer.price}/${offer.per}, renews ${offer.renews}. '
                'Cancel anytime.';
    }
    final trial = offer?.trial;
    final enabled = loaded && !_isPurchasing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton(
              onPressed: enabled ? () => _purchase(offer) : null,
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: p.onAccent,
                disabledBackgroundColor: p.line,
                disabledForegroundColor: p.sub,
                shape: const StadiumBorder(),
              ),
              child: _isPurchasing
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: p.sub,
                      ),
                    )
                  : Text(
                      !loaded
                          ? 'Loading plans...'
                          : (trial != null
                                ? 'Start ${trial.replaceFirst(' ', '-').replaceFirst(RegExp(r's$'), '')} free trial'
                                : 'Continue'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
          if (footer.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                footer,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, height: 1.35, color: p.sub),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: () => _open(_termsUrl),
                style: TextButton.styleFrom(minimumSize: const Size(60, 36)),
                child: Text(
                  'Terms',
                  style: TextStyle(fontSize: 12, color: p.sub),
                ),
              ),
              Text('·', style: TextStyle(color: p.sub)),
              TextButton(
                onPressed: () => _open(_privacyUrl),
                style: TextButton.styleFrom(minimumSize: const Size(60, 36)),
                child: Text(
                  'Privacy',
                  style: TextStyle(fontSize: 12, color: p.sub),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The app mark (speedometer), drawn directly with no tile behind it.
class _Logo extends StatelessWidget {
  final _Palette p;
  const _Logo(this.p);

  @override
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: ColorFilter.mode(p.text, BlendMode.srcIn),
    child: Image.asset(
      'assets/icons/app_icon_glyph.png',
      width: 52,
      height: 52,
    ),
  );
}

class _Features extends StatelessWidget {
  final _Palette p;
  const _Features(this.p);

  static const _items = [
    (Icons.emoji_events_outlined, 'Global & city leaderboards', 'Leaderboards'),
    (Icons.insights_outlined, 'Full driving analytics', 'Analytics'),
    (Icons.view_in_ar_outlined, '3D route replays & cockpit', '3D replays'),
  ];

  @override
  Widget build(BuildContext context) {
    switch (p.features) {
      case _FeatureLayout.columns:
        return Row(
          children: [
            for (final it in _items)
              Expanded(
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: ShapeDecoration(
                        color: p.surface,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(_rCard),
                          side: BorderSide(color: p.line),
                        ),
                      ),
                      child: Icon(it.$1, size: 24, color: p.accent),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      it.$3,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: p.text,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      case _FeatureLayout.plain:
        return Column(
          children: [
            for (final it in _items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Icon(Icons.check_rounded, size: 22, color: p.accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        it.$2,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: p.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      case _FeatureLayout.grouped:
        return Container(
          width: double.infinity,
          decoration: ShapeDecoration(
            color: p.surface,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(_rCard),
            ),
          ),
          child: Column(
            children: [
              for (var i = 0; i < _items.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 14,
                  ),
                  child: Row(
                    children: [
                      Icon(_items[i].$1, size: 22, color: p.accent),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          _items[i].$2,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: p.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (i < _items.length - 1)
                  Divider(height: 1, indent: 50, color: p.line),
              ],
            ],
          ),
        );
    }
  }
}

/// What one purchasable (or, in debug only, placeholder) option shows.
class _Offer {
  /// Null only for the debug-only design placeholder; it can't be purchased.
  final Package? pkg;
  final PackageType type;
  final String price;
  final String? perMonth;
  final String? trial;
  const _Offer({
    required this.pkg,
    required this.type,
    required this.price,
    required this.perMonth,
    required this.trial,
  });

  String get per => switch (type) {
    PackageType.annual => 'year',
    PackageType.weekly => 'week',
    _ => 'month',
  };

  String get renews => switch (type) {
    PackageType.annual => 'yearly',
    PackageType.weekly => 'weekly',
    _ => 'monthly',
  };
}

class _Plan {
  final String id;
  final String title;
  final String? badge;
  final String? trialBadge;
  final String price;
  final String per;
  final String? sub;
  final String subSuffix;
  final String? save;
  final String semantics;

  const _Plan({
    required this.id,
    required this.title,
    required this.price,
    required this.per,
    required this.semantics,
    this.badge,
    this.trialBadge,
    this.sub,
    this.subSuffix = '',
    this.save,
  });

  String get subLine =>
      [if (sub != null) '$sub$subSuffix', ?save].join('  ·  ');
}

class _Plans extends StatelessWidget {
  final _Palette p;
  final String selected;
  final ValueChanged<String> onSelect;
  final List<_Plan> plans;
  final bool collapsed;
  const _Plans({
    required this.p,
    required this.selected,
    required this.onSelect,
    required this.plans,
    required this.collapsed,
  });

  @override
  Widget build(BuildContext context) {
    final shown = collapsed ? plans.take(1).toList() : plans;
    switch (p.plans) {
      case _PlanLayout.stacked:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _PlanCard(
                p: p,
                selected: selected == shown[i].id,
                onTap: () => onSelect(shown[i].id),
                plan: shown[i],
              ),
            ],
          ],
        );
      case _PlanLayout.sideBySide:
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < shown.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(
                  child: _PlanCard(
                    p: p,
                    compact: true,
                    selected: selected == shown[i].id,
                    onTap: () => onSelect(shown[i].id),
                    plan: shown[i],
                  ),
                ),
              ],
            ],
          ),
        );
      case _PlanLayout.list:
        return Column(
          children: [
            Container(
              width: double.infinity,
              decoration: ShapeDecoration(
                color: p.surface,
                shape: RoundedSuperellipseBorder(
                  borderRadius: BorderRadius.circular(_rCard),
                ),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    _PlanRow(
                      p: p,
                      selected: selected == shown[i].id,
                      onTap: () => onSelect(shown[i].id),
                      plan: shown[i],
                    ),
                    if (i < shown.length - 1)
                      Divider(height: 1, indent: 52, color: p.line),
                  ],
                ],
              ),
            ),
          ],
        );
    }
  }
}

class _PlanRow extends StatelessWidget {
  final _Palette p;
  final bool selected;
  final VoidCallback onTap;
  final _Plan plan;
  const _PlanRow({
    required this.p,
    required this.selected,
    required this.onTap,
    required this.plan,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label:
        '${plan.semantics}${plan.trialBadge == null ? '' : ', ${plan.trialBadge}'}',
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked,
              color: selected ? p.accent : p.sub,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        plan.title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: p.text,
                        ),
                      ),
                      if (plan.badge != null)
                        _Chip(p, plan.badge!, filled: true),
                      if (plan.trialBadge != null) _Chip(p, plan.trialBadge!),
                    ],
                  ),
                  if (plan.sub != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        '${plan.sub}${plan.subSuffix}',
                        style: TextStyle(
                          fontSize: 13,
                          color: p.sub,
                          fontFeatures: _tabular,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: plan.price,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: p.text,
                      fontFeatures: _tabular,
                    ),
                  ),
                  TextSpan(
                    text: '/${plan.per}',
                    style: TextStyle(fontSize: 13, color: p.sub),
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

class _PlanCard extends StatelessWidget {
  final _Palette p;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;
  final _Plan plan;

  const _PlanCard({
    required this.p,
    required this.selected,
    required this.onTap,
    required this.plan,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final radio = Icon(
      selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
      color: selected ? p.accent : p.sub,
    );
    final chips = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (!compact)
          Text(
            plan.title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: p.text,
            ),
          ),
        if (plan.badge != null) _Chip(p, plan.badge!, filled: true),
        if (plan.trialBadge != null) _Chip(p, plan.trialBadge!),
      ],
    );
    final priceText = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: plan.price,
            style: TextStyle(
              fontSize: compact ? 26 : 24,
              fontWeight: FontWeight.w700,
              color: p.text,
              fontFeatures: _tabular,
            ),
          ),
          if (!compact)
            TextSpan(
              text: ' / ${plan.per}',
              style: TextStyle(fontSize: 15, color: p.sub),
            ),
        ],
      ),
    );
    final subText = plan.subLine.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              compact
                  ? [
                      if (plan.sub != null) '${plan.sub}${plan.subSuffix}',
                    ].join()
                  : plan.subLine,
              style: TextStyle(
                fontSize: 13,
                color: p.sub,
                fontFeatures: _tabular,
              ),
            ),
          );

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${plan.semantics}${plan.trialBadge == null ? '' : ', ${plan.trialBadge}'}',
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          padding: const EdgeInsets.all(16),
          decoration: ShapeDecoration(
            color: selected ? p.surfaceSelected : p.surface,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(_rCard),
              side: BorderSide(
                color: selected ? p.accent : p.line,
                width: selected ? 2 : 1,
              ),
            ),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            plan.title,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: p.text,
                            ),
                          ),
                        ),
                        radio,
                      ],
                    ),
                    const SizedBox(height: 8),
                    priceText,
                    Text(
                      'per ${plan.per}',
                      style: TextStyle(fontSize: 14, color: p.sub),
                    ),
                    ?subText,
                    const Spacer(),
                    if (plan.badge != null || plan.trialBadge != null) ...[
                      const SizedBox(height: 10),
                      chips,
                    ],
                  ],
                )
              : Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          chips,
                          const SizedBox(height: 4),
                          priceText,
                          ?subText,
                        ],
                      ),
                    ),
                    radio,
                  ],
                ),
        ),
      ),
    );
  }
}

class _TrialToggle extends StatelessWidget {
  final _Palette p;
  final bool on;
  final ValueChanged<bool> onChanged;
  final String subtitle;
  const _TrialToggle({
    required this.p,
    required this.on,
    required this.onChanged,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
    decoration: ShapeDecoration(
      color: p.surface,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(_rCard),
        side: BorderSide(color: p.line),
      ),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Free trial',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: p.text,
                ),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: TextStyle(fontSize: 13, color: p.sub)),
            ],
          ),
        ),
        Switch.adaptive(
          value: on,
          onChanged: onChanged,
          activeThumbColor: p.onAccent,
          activeTrackColor: p.accent,
        ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  final _Palette p;
  final String text;
  final bool filled;
  const _Chip(this.p, this.text, {this.filled = false});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: ShapeDecoration(
      color: filled ? p.accent : Colors.transparent,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(_rChip),
        side: filled ? BorderSide.none : BorderSide(color: p.accent),
      ),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: filled ? p.onAccent : p.accent,
      ),
    ),
  );
}

class _Skeleton extends StatelessWidget {
  final _Palette p;
  const _Skeleton(this.p);

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < 2; i++)
        Container(
          height: 96,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: ShapeDecoration(
            color: p.surface,
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(_rCard),
            ),
          ),
        ),
    ],
  );
}

class _LoadError extends StatelessWidget {
  final _Palette p;
  final VoidCallback onRetry;
  const _LoadError({required this.p, required this.onRetry});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        'We could not load plans. Check your connection.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 14, color: p.sub),
      ),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: onRetry,
        style: OutlinedButton.styleFrom(
          foregroundColor: p.text,
          side: BorderSide(color: p.line),
          minimumSize: const Size(120, 44),
          shape: const StadiumBorder(),
        ),
        child: const Text('Retry'),
      ),
    ],
  );
}

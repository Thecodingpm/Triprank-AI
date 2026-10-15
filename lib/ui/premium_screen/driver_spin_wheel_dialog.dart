import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_fortune_wheel/flutter_fortune_wheel.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/widgets/app_dialogs.dart';

class DriverSpinWheelDialog extends ConsumerStatefulWidget {
  final VoidCallback onDismiss;
  final VoidCallback? onPurchased;

  const DriverSpinWheelDialog({
    super.key,
    required this.onDismiss,
    this.onPurchased,
  });

  /// Static helper to show the dialog cleanly with blur backdrop
  static Future<void> show(
    BuildContext context, {
    required VoidCallback onDismiss,
    VoidCallback? onPurchased,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.85),
      builder: (_) => DriverSpinWheelDialog(
        onDismiss: onDismiss,
        onPurchased: onPurchased,
      ),
    );
  }

  @override
  ConsumerState<DriverSpinWheelDialog> createState() =>
      _DriverSpinWheelDialogState();
}

class _WheelReward {
  final String label;
  final String sublabel;
  final Color bgColor;
  final Color accentColor;
  final IconData icon;

  const _WheelReward({
    required this.label,
    required this.sublabel,
    required this.bgColor,
    required this.accentColor,
    required this.icon,
  });
}

class _DriverSpinWheelDialogState extends ConsumerState<DriverSpinWheelDialog>
    with SingleTickerProviderStateMixin {
  final StreamController<int> _selectedCtrl = StreamController<int>.broadcast();

  // 6 Slices — Index 2 is the guaranteed winner: 70% OFF VIP!
  static const int _winningIndex = 2;

  static const List<_WheelReward> _rewards = [
    _WheelReward(
      label: '40% OFF',
      sublabel: 'Pro Pass',
      bgColor: Color(0xFF18181E),
      accentColor: Colors.white70,
      icon: Icons.local_offer_rounded,
    ),
    _WheelReward(
      label: '50% OFF',
      sublabel: 'Driver Pass',
      bgColor: Color(0xFF261D10),
      accentColor: Color(0xFFFFB300),
      icon: Icons.bolt_rounded,
    ),
    _WheelReward(
      label: '70% OFF',
      sublabel: 'VIP PASS',
      bgColor: Color(0xFF330E14),
      accentColor: Color(0xFFFF3B30),
      icon: Icons.star_rounded,
    ),
    _WheelReward(
      label: '30% OFF',
      sublabel: 'Pro Pass',
      bgColor: Color(0xFF141418),
      accentColor: Colors.white60,
      icon: Icons.speed_rounded,
    ),
    _WheelReward(
      label: '3 DAYS FREE',
      sublabel: 'VIP Trial',
      bgColor: Color(0xFF0F262B),
      accentColor: Color(0xFF00E5FF),
      icon: Icons.card_giftcard_rounded,
    ),
    _WheelReward(
      label: '45% OFF',
      sublabel: 'Season Pass',
      bgColor: Color(0xFF1D1B24),
      accentColor: Color(0xFFBB86FC),
      icon: Icons.military_tech_rounded,
    ),
  ];

  bool _isSpinning = false;
  bool _hasWon = false;
  bool _isPurchasing = false;

  // 10-minute urgency countdown
  int _secondsLeft = 600;
  Timer? _countdownTimer;
  Timer? _hapticTimer;

  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _hapticTimer?.cancel();
    _countdownTimer?.cancel();
    _selectedCtrl.close();
    _pulseCtrl.dispose();
    super.dispose();
  }

  void _startSpin() {
    if (_isSpinning || _hasWon) return;

    HapticFeedback.heavyImpact();
    setState(() => _isSpinning = true);

    // Haptic feedback tick bursts while wheel is spinning
    _hapticTimer?.cancel();
    _hapticTimer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      if (!_isSpinning || !mounted) {
        t.cancel();
      } else {
        HapticFeedback.selectionClick();
      }
    });

    // Send the predetermined winning index (70% OFF VIP)
    _selectedCtrl.add(_winningIndex);
  }

  void _onSpinEnd() {
    if (!_isSpinning) return;
    HapticFeedback.vibrate();

    setState(() {
      _isSpinning = false;
      _hasWon = true;
    });

    // Start 10-minute urgency countdown
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (mounted) {
        setState(() {
          if (_secondsLeft > 0) {
            _secondsLeft--;
          } else {
            t.cancel();
          }
        });
      }
    });
  }

  String _formatTimer(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _handleClaimDiscount() async {
    HapticFeedback.mediumImpact();
    setState(() => _isPurchasing = true);

    try {
      final notifier = ref.read(revenueCatServiceProvider.notifier);
      final packages = notifier.packages;

      // Prioritize annual / lifetime or best available package
      final targetPkg = packages?.yearly ?? packages?.monthly ?? packages?.lifetime;

      if (targetPkg != null) {
        await notifier.purchasePackage(targetPkg);
        if (mounted) {
          Navigator.of(context).pop();
          widget.onPurchased?.call();
        }
      } else {
        if (mounted) {
          showAppToast(
            context,
            message: 'Connecting to App Store...',
            icon: Icons.sync_rounded,
            iconColor: Colors.white,
          );
        }
        await notifier.reloadOfferings();
      }
    } finally {
      if (mounted) setState(() => _isPurchasing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rc = ref.watch(revenueCatServiceProvider);
    final yearlyPkg = rc.offerings?.current?.availablePackages
        .where((p) => p.packageType.name == 'annual')
        .firstOrNull;

    final standardPriceStr = yearlyPkg?.storeProduct.priceString ?? '\$49.99/yr';
    final rawPrice = yearlyPkg?.storeProduct.price;
    final currencySymbol = yearlyPkg?.storeProduct.currencyCode ?? '\$';

    // Calculate ~70% off price for display
    final discountedPriceStr = rawPrice != null
        ? '$currencySymbol ${(rawPrice * 0.3).toStringAsFixed(2)}/yr'
        : '\$14.99/yr';

    return PopScope(
      canPop: !_isSpinning,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) widget.onDismiss();
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 380),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
          decoration: BoxDecoration(
            color: const Color(0xFF101012),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: _hasWon
                  ? const Color(0xFFFFD60A).withValues(alpha: 0.6)
                  : const Color(0xFF2C2C30),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: _hasWon
                    ? const Color(0xFFFFD60A).withValues(alpha: 0.25)
                    : Colors.black.withValues(alpha: 0.8),
                blurRadius: 36,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: _hasWon
                      ? const Color(0xFFFF3B30).withValues(alpha: 0.18)
                      : const Color(0xFF24242A),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _hasWon
                        ? const Color(0xFFFF3B30).withValues(alpha: 0.5)
                        : Colors.white12,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _hasWon ? Icons.local_fire_department_rounded : Icons.bolt_rounded,
                      size: 13,
                      color: _hasWon ? const Color(0xFFFF3B30) : const Color(0xFFFFD60A),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _hasWon ? 'EXCLUSIVE DRIVER SPONSORSHIP' : 'ONE-TIME DRIVER CHANCE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: _hasWon ? const Color(0xFFFF5252) : Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Title
              Text(
                _hasWon ? 'YOU WON 70% OFF!' : 'SPIN FOR A DISCOUNT',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  color: Colors.white,
                ),
              ),

              const SizedBox(height: 5),

              // Subtitle / Urgency
              Text(
                _hasWon
                    ? 'Exclusive Season Pass discount unlocked for top drivers.'
                    : 'Before you go, spin to unlock up to 70% off your VIP driver pass.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
              ),

              const SizedBox(height: 18),

              // Wheel Container
              SizedBox(
                height: 250,
                width: 250,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer glow rim
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (_hasWon
                                    ? const Color(0xFFFFD60A)
                                    : const Color(0xFFFF3B30))
                                .withValues(alpha: 0.22),
                            blurRadius: 30,
                            spreadRadius: 4,
                          ),
                        ],
                        border: Border.all(
                          color: const Color(0xFF383842),
                          width: 4,
                        ),
                      ),
                    ),

                    // Fortune Wheel
                    FortuneWheel(
                      selected: _selectedCtrl.stream,
                      animateFirst: false,
                      duration: const Duration(milliseconds: 3600),
                      onAnimationEnd: _onSpinEnd,
                      physics: CircularPanPhysics(
                        duration: const Duration(seconds: 1),
                        curve: Curves.decelerate,
                      ),
                      indicators: const [
                        FortuneIndicator(
                          alignment: Alignment.topCenter,
                          child: TriangleIndicator(
                            color: Color(0xFFFFD60A),
                            elevation: 8,
                          ),
                        ),
                      ],
                      items: _rewards.map((r) {
                        return FortuneItem(
                          style: FortuneItemStyle(
                            color: r.bgColor,
                            borderColor: const Color(0xFF282832),
                            borderWidth: 1.2,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 20),
                            child: Row(
                              children: [
                                Icon(r.icon, size: 13, color: r.accentColor),
                                const SizedBox(width: 5),
                                Text(
                                  r.label,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                    color: r.accentColor,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    // Center Hub Cap (Logo / Bolt)
                    GestureDetector(
                      onTap: _isSpinning || _hasWon ? null : _startSpin,
                      child: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF141416),
                          border: Border.all(
                            color: const Color(0xFFFFD60A),
                            width: 2.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.8),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                        child: Center(
                          child: _isSpinning
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Color(0xFFFFD60A),
                                  ),
                                )
                              : const Icon(
                                  Icons.electric_bolt_rounded,
                                  size: 24,
                                  color: Color(0xFFFFD60A),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Action Area (Pre-spin vs Won)
              if (!_hasWon) ...[
                // Spin Button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSpinning ? null : _startSpin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFFD60A),
                      foregroundColor: Colors.black,
                      elevation: 8,
                      shadowColor: const Color(0xFFFFD60A).withValues(alpha: 0.4),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: Text(
                      _isSpinning ? 'SPINNING...' : 'TAP TO SPIN 🎯',
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _isSpinning
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).pop();
                          widget.onDismiss();
                        },
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'No thanks, I\'ll pay full price',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                ),
              ] else ...[
                // Won State: Countdown & Price
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF16161A),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF2C2C34)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                standardPriceStr,
                                style: TextStyle(
                                  fontSize: 11,
                                  decoration: TextDecoration.lineThrough,
                                  decorationColor: Colors.white54,
                                  color: Colors.white.withValues(alpha: 0.4),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF3B30),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  '-70%',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            discountedPriceStr,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFFFD60A),
                              letterSpacing: -0.3,
                            ),
                          ),
                        ],
                      ),
                      // Countdown Pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF3B30).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFFFF3B30).withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              'EXPIRES IN',
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFFF5252),
                              ),
                            ),
                            Text(
                              _formatTimer(_secondsLeft),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Claim Button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isPurchasing ? null : _handleClaimDiscount,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFFF3B30),
                      foregroundColor: Colors.white,
                      elevation: 8,
                      shadowColor: const Color(0xFFFF3B30).withValues(alpha: 0.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    child: _isPurchasing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            'CLAIM 70% DISCOUNT ⚡',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                  ),
                ),

                const SizedBox(height: 10),

                GestureDetector(
                  onTap: _isPurchasing
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).pop();
                          widget.onDismiss();
                        },
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'No thanks, continue to app',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

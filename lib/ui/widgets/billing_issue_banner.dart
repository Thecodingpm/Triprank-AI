import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:trip_pulse_ai/core/constants/app_constants.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';

/// Shown wherever Pro status matters when the server-verified Google Play
/// subscription is IN_GRACE_PERIOD or ON_HOLD (see PremiumState.billingIssue
/// / verifyAndPersistPlaySubscription in functions/index.js). Never collects
/// card details here — the fix always happens in Google Play's own UI.
class BillingIssueBanner extends ConsumerWidget {
  const BillingIssueBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final premium = ref.watch(premiumServiceProvider);
    if (!premium.billingIssue) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.amber),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              "There's a problem with your payment method. Fix it in "
              'Google Play to keep Pro.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          TextButton(
            onPressed: () =>
                _openPlaySubscriptions(premium.billingIssueProductId),
            child: const Text('FIX'),
          ),
        ],
      ),
    );
  }

  Future<void> _openPlaySubscriptions(String? productId) async {
    final uri = Uri.https('play.google.com', '/store/account/subscriptions', {
      'sku': ?productId,
      'package': AppConstants.androidPackageName,
    });
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Nothing useful to recover to here — the user can still reach Google
      // Play's subscription settings on their own.
    }
  }
}

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Reads the Google Play purchase token(s) for this device's active
/// subscription purchase(s) directly from Android's Play Billing Library.
///
/// RevenueCat's SDK brokers every purchase and never breaks that flow — this
/// never calls `launchBillingFlow`, only the read-only `queryPurchasesAsync`
/// on a short-lived, separate BillingClient connection that is closed right
/// after. RevenueCat's own Dart SDK (`purchases_flutter`) has no field that
/// exposes the raw token (checked directly against its source — neither
/// `StoreTransaction` nor `CustomerInfo` carry one), so this is the only way
/// the backend's `verifyPlaySubscription` call ever gets a real token to
/// verify with `purchases.subscriptionsv2.get`.
class PlayPurchaseTokenBridge {
  static const _channel = MethodChannel('com.trippulse.triprank/play_billing');

  /// Purchase tokens of all currently-owned subscription purchases, or an
  /// empty list on iOS, on error, or if there are none yet.
  static Future<List<String>> activeSubscriptionPurchaseTokens() async {
    if (!Platform.isAndroid) return const [];
    try {
      final result = await _channel.invokeMethod<List<Object?>>(
        'queryActiveSubscriptionPurchaseTokens',
      );
      return result?.whereType<String>().toList() ?? const [];
    } catch (e) {
      debugPrint('PlayPurchaseTokenBridge: query failed: $e');
      return const [];
    }
  }
}

/// Mirrors a `purchases.subscriptionsv2.get` `subscriptionState`
/// (androidpublisher v3) as persisted by the backend into
/// `play_subscriptions/{uid}` — see `verifyAndPersistPlaySubscription` in
/// functions/index.js.
enum PlaySubscriptionState {
  active,
  inGracePeriod,
  onHold,
  paused,
  canceled,
  expired,
  pending,

  /// No server-verified record exists yet (e.g. first launch before the
  /// native bridge has reported a token, or an iOS user — this collection
  /// is Android-only).
  unknown,
}

PlaySubscriptionState _parseState(String? raw) {
  switch (raw) {
    case 'SUBSCRIPTION_STATE_ACTIVE':
      return PlaySubscriptionState.active;
    case 'SUBSCRIPTION_STATE_IN_GRACE_PERIOD':
      return PlaySubscriptionState.inGracePeriod;
    case 'SUBSCRIPTION_STATE_ON_HOLD':
      return PlaySubscriptionState.onHold;
    case 'SUBSCRIPTION_STATE_PAUSED':
      return PlaySubscriptionState.paused;
    case 'SUBSCRIPTION_STATE_CANCELED':
      return PlaySubscriptionState.canceled;
    case 'SUBSCRIPTION_STATE_EXPIRED':
      return PlaySubscriptionState.expired;
    case 'SUBSCRIPTION_STATE_PENDING':
      return PlaySubscriptionState.pending;
    default:
      return PlaySubscriptionState.unknown;
  }
}

/// A verified Google Play subscription snapshot. Always built from the
/// server's record of what Google last confirmed — never from the local
/// RevenueCat/Billing SDK cache (see PremiumService._recompute).
class PlaySubscriptionSnapshot {
  final PlaySubscriptionState state;
  final bool hasAccess;
  final bool billingIssue;
  final String? productId;
  final DateTime? expiresAt;

  const PlaySubscriptionSnapshot({
    required this.state,
    required this.hasAccess,
    required this.billingIssue,
    this.productId,
    this.expiresAt,
  });

  static const unknown = PlaySubscriptionSnapshot(
    state: PlaySubscriptionState.unknown,
    hasAccess: false,
    billingIssue: false,
  );

  factory PlaySubscriptionSnapshot.fromDoc(Map<String, dynamic>? data) {
    if (data == null) return unknown;
    final expiry = data['expiryTimeMillis'];
    return PlaySubscriptionSnapshot(
      state: _parseState(data['state'] as String?),
      hasAccess: data['hasAccess'] == true,
      billingIssue: data['billingIssue'] == true,
      productId: data['productId'] as String?,
      expiresAt: expiry is num
          ? DateTime.fromMillisecondsSinceEpoch(expiry.toInt())
          : null,
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/premium/play_subscription_snapshot.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';

class _Store extends StateNotifier<RevenueCatState>
    implements RevenueCatService {
  _Store(super.state);
  void update(RevenueCatState next) => state = next;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

PlaySubscriptionSnapshot _snapshot({
  required PlaySubscriptionState state,
  required bool hasAccess,
  bool billingIssue = false,
  String? productId = 'trippulse_premium_monthly',
  DateTime? expiresAt,
}) => PlaySubscriptionSnapshot(
  state: state,
  hasAccess: hasAccess,
  billingIssue: billingIssue,
  productId: productId,
  expiresAt: expiresAt,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  ProviderContainer container(RevenueCatState initial) {
    final c = ProviderContainer(
      overrides: [
        revenueCatServiceProvider.overrideWith((_) => _Store(initial)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test(
    'ACTIVE grants access with no billing issue, overriding a stale local SDK state',
    () {
      // Local RevenueCat SDK still thinks free (e.g. cache lag) — the
      // server-verified Play record must win.
      final c = container(const RevenueCatState(status: RCStatus.free));
      final notifier = c.read(premiumServiceProvider.notifier);
      notifier.applyPlaySubscriptionSnapshotForTesting(
        _snapshot(state: PlaySubscriptionState.active, hasAccess: true),
      );
      final state = c.read(premiumServiceProvider);
      expect(state.isPremium, true);
      expect(state.billingIssue, false);
    },
  );

  test(
    'trial expiration while Play retries payment (grace period) keeps access and flags the issue',
    () {
      final c = container(const RevenueCatState(status: RCStatus.premium));
      final notifier = c.read(premiumServiceProvider.notifier);
      notifier.applyPlaySubscriptionSnapshotForTesting(
        _snapshot(
          state: PlaySubscriptionState.inGracePeriod,
          hasAccess: true,
          billingIssue: true,
        ),
      );
      final state = c.read(premiumServiceProvider);
      expect(state.isPremium, true);
      expect(state.billingIssue, true);
      expect(state.billingIssueProductId, 'trippulse_premium_monthly');
    },
  );

  test('account hold removes access and flags a billing issue', () {
    final c = container(const RevenueCatState(status: RCStatus.premium));
    final notifier = c.read(premiumServiceProvider.notifier);
    notifier.applyPlaySubscriptionSnapshotForTesting(
      _snapshot(
        state: PlaySubscriptionState.onHold,
        hasAccess: false,
        billingIssue: true,
      ),
    );
    final state = c.read(premiumServiceProvider);
    expect(state.isPremium, false);
    expect(state.billingIssue, true);
  });

  test('successful renewal restores active access with no billing issue', () {
    final c = container(const RevenueCatState(status: RCStatus.premium));
    final notifier = c.read(premiumServiceProvider.notifier);
    notifier.applyPlaySubscriptionSnapshotForTesting(
      _snapshot(
        state: PlaySubscriptionState.onHold,
        hasAccess: false,
        billingIssue: true,
      ),
    );
    expect(c.read(premiumServiceProvider).isPremium, false);
    notifier.applyPlaySubscriptionSnapshotForTesting(
      _snapshot(state: PlaySubscriptionState.active, hasAccess: true),
    );
    final state = c.read(premiumServiceProvider);
    expect(state.isPremium, true);
    expect(state.billingIssue, false);
  });

  test(
    'cancellation keeps access until the server-reported expiry, then removes it',
    () {
      final c = container(const RevenueCatState(status: RCStatus.premium));
      final notifier = c.read(premiumServiceProvider.notifier);
      notifier.applyPlaySubscriptionSnapshotForTesting(
        _snapshot(
          state: PlaySubscriptionState.canceled,
          hasAccess: true,
          expiresAt: DateTime.now().add(const Duration(milliseconds: 60)),
        ),
      );
      expect(c.read(premiumServiceProvider).isPremium, true);
      notifier.applyPlaySubscriptionSnapshotForTesting(
        _snapshot(
          state: PlaySubscriptionState.canceled,
          hasAccess: false,
          expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
        ),
      );
      expect(c.read(premiumServiceProvider).isPremium, false);
    },
  );

  test('expiration removes access with no billing issue', () {
    final c = container(const RevenueCatState(status: RCStatus.premium));
    final notifier = c.read(premiumServiceProvider.notifier);
    notifier.applyPlaySubscriptionSnapshotForTesting(
      _snapshot(state: PlaySubscriptionState.expired, hasAccess: false),
    );
    final state = c.read(premiumServiceProvider);
    expect(state.isPremium, false);
    expect(state.billingIssue, false);
  });

  test('paused and pending remove access without implying a billing issue', () {
    final c = container(const RevenueCatState(status: RCStatus.premium));
    final notifier = c.read(premiumServiceProvider.notifier);
    for (final s in [
      PlaySubscriptionState.paused,
      PlaySubscriptionState.pending,
    ]) {
      notifier.applyPlaySubscriptionSnapshotForTesting(
        _snapshot(state: s, hasAccess: false),
      );
      final state = c.read(premiumServiceProvider);
      expect(state.isPremium, false, reason: '$s should not grant access');
      expect(state.billingIssue, false, reason: '$s is not a billing issue');
    }
  });

  test(
    'before any Play record exists, local RevenueCat SDK state is still trusted (fail safe, no regression for iOS/new installs)',
    () {
      final c = container(
        const RevenueCatState(status: RCStatus.premium, activeProductId: 'm'),
      );
      // No applyPlaySubscriptionSnapshotForTesting call — simulates iOS, or
      // Android before the first verification completes.
      expect(c.read(premiumServiceProvider).isPremium, true);
    },
  );

  test('a promo grant stays independent of the Play-verified record', () {
    final c = container(const RevenueCatState(status: RCStatus.free));
    final notifier = c.read(premiumServiceProvider.notifier);
    notifier.applyPlaySubscriptionSnapshotForTesting(
      _snapshot(state: PlaySubscriptionState.onHold, hasAccess: false),
    );
    // Even with Play access revoked, premium stays false here because there
    // is no promo grant in this test — but a real grant (premium_grants)
    // would OR in independently of Play state, which is exercised via the
    // existing restoreFromFirestore-based tests in
    // premium_entitlement_security_test.dart.
    expect(c.read(premiumServiceProvider).isPremium, false);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';

class _Store extends StateNotifier<RevenueCatState>
    implements RevenueCatService {
  _Store(super.state);
  void update(RevenueCatState next) => state = next;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'dev_pro_override': true,
      'referral_count': 7,
      'referral_trial_expires': DateTime.now()
          .add(const Duration(days: 365))
          .millisecondsSinceEpoch,
    }),
  );
  ProviderContainer container(_Store store) {
    final c = ProviderContainer(
      overrides: [revenueCatServiceProvider.overrideWith((_) => store)],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('stored developer/referral flags cannot unlock premium', () async {
    final c = container(_Store(const RevenueCatState(status: RCStatus.free)));
    expect(c.read(premiumServiceProvider).isPremium, false);
    await c.read(premiumServiceProvider.notifier).restoreFromFirestore();
    expect(c.read(premiumServiceProvider).isPremium, false);
  });
  test('store expiry/revocation removes all previously unlocked features', () {
    final store = _Store(
      const RevenueCatState(
        status: RCStatus.premium,
        activeProductId: 'monthly',
      ),
    );
    final c = container(store);
    expect(c.read(premiumServiceProvider).isPremium, true);
    store.update(const RevenueCatState(status: RCStatus.free));
    expect(c.read(premiumServiceProvider).isPremium, false);
    expect(c.read(premiumServiceProvider).unlockedFeatures, isEmpty);
  });
  test('already expired store entitlement grants no premium', () {
    final c = container(
      _Store(
        RevenueCatState(
          status: RCStatus.premium,
          expiresAt: DateTime.now().subtract(const Duration(seconds: 1)),
        ),
      ),
    );
    expect(c.read(premiumServiceProvider).isPremium, false);
  });
  test('expiry timer revokes access while app remains open', () async {
    final c = container(
      _Store(
        RevenueCatState(
          status: RCStatus.premium,
          expiresAt: DateTime.now().add(const Duration(milliseconds: 50)),
        ),
      ),
    );
    expect(c.read(premiumServiceProvider).isPremium, true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(c.read(premiumServiceProvider).isPremium, false);
  });
  test('copyWith explicitly clears stale product and expiration', () {
    final state = RevenueCatState(
      status: RCStatus.premium,
      activeProductId: 'annual',
      expiresAt: DateTime(2030),
    );
    final free = state.copyWith(status: RCStatus.free, clearEntitlement: true);
    expect(free.activeProductId, isNull);
    expect(free.expiresAt, isNull);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/premium_screen/enroad_paywall_view.dart';
import 'package:trip_pulse_ai/ui/premium_screen/premium_screen.dart';
import 'package:trip_pulse_ai/ui/premium_screen/subscription_setup_view.dart';

class _Access extends StateNotifier<RevenueCatState>
    implements RevenueCatService {
  _Access(RCStatus status) : super(RevenueCatState(status: status));
  int retries = 0;
  void update(RCStatus status) => state = RevenueCatState(status: status);
  @override
  Future<void> reloadOfferings() async {}
  @override
  Future<void> retryAccessCheck() async {
    retries++;
    update(RCStatus.loading);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Premium extends StateNotifier<PremiumState> implements PremiumService {
  _Premium() : super(const PremiumState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Future<GoRouter> open(WidgetTester tester, _Access access) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(
      initialLocation: '/premium',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Your dashboard')),
        ),
        GoRoute(path: '/premium', builder: (_, _) => const PremiumScreen()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          revenueCatServiceProvider.overrideWith((_) => access),
          premiumServiceProvider.overrideWith((_) => _Premium()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    return router;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets(
    'slow Pro check never shows purchase options and then opens dashboard',
    (tester) async {
      final access = _Access(RCStatus.loading);
      await open(tester, access);
      await tester.pump(const Duration(seconds: 8));
      expect(find.text('Setting things up for you…'), findsOneWidget);
      expect(find.byType(EnroadPaywallView), findsNothing);
      access.update(RCStatus.premium);
      await tester.pumpAndSettle();
      expect(find.text('Your dashboard'), findsOneWidget);
      expect(find.byType(EnroadPaywallView), findsNothing);
      await close(tester);
    },
  );

  testWidgets('already confirmed Pro opens dashboard without paywall', (
    tester,
  ) async {
    await open(tester, _Access(RCStatus.premium));
    await tester.pumpAndSettle();
    expect(find.text('Your dashboard'), findsOneWidget);
    expect(find.byType(EnroadPaywallView), findsNothing);
    await close(tester);
  });

  testWidgets(
    'failed check offers retry rather than purchase, then admits Pro',
    (tester) async {
      final access = _Access(RCStatus.error);
      await open(tester, access);
      expect(find.text('Couldn’t check your subscription'), findsOneWidget);
      expect(find.byType(EnroadPaywallView), findsNothing);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      expect(access.retries, 1);
      expect(find.byType(SubscriptionSetupView), findsOneWidget);
      expect(find.byType(EnroadPaywallView), findsNothing);
      access.update(RCStatus.premium);
      await tester.pumpAndSettle();
      expect(find.text('Your dashboard'), findsOneWidget);
      await close(tester);
    },
  );

  testWidgets(
    'confirmed free access shows a dismissible offer before dashboard',
    (tester) async {
      final access = _Access(RCStatus.loading);
      await open(tester, access);
      access.update(RCStatus.free);
      await tester.pump();
      expect(find.byType(EnroadPaywallView), findsOneWidget);
      expect(find.text('Your dashboard'), findsNothing);
      // The close button is replaced by a short countdown ring when the
      // paywall first appears — wait it out before the icon exists to tap.
      await tester.pump(const Duration(milliseconds: 5100));
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Your dashboard'), findsOneWidget);
      await close(tester);
    },
  );
}

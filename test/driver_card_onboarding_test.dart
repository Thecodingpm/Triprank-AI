import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import 'package:trip_pulse_ai/ui/onboarding/onboarding_screen.dart';
import 'package:trip_pulse_ai/ui/onboarding/score_reveal.dart';
import 'package:trip_pulse_ai/ui/premium_screen/enroad_paywall_view.dart';

class _Profile extends UserProfileService {
  String name = '';
  String country = '';
  bool done = false;
  @override
  Future<String?> getAvatarId() async => null;
  @override
  Future<void> saveAvatarId(String value) async {}
  @override
  Future<String> getDisplayName() async => name;
  @override
  Future<Map<String, String>> getLocation() async => {};
  @override
  Future<String> ensureAuthenticated() async => 'guest';
  @override
  Future<bool> isNameAvailable(String name) async => name != 'Taken';
  @override
  Future<void> saveDisplayName(String value) async {
    name = value;
  }

  @override
  Future<void> saveLocation({
    required String city,
    required String state,
    required String country,
    required String countryCode,
    required String region,
  }) async {
    this.country = country;
  }

  @override
  Future<void> saveVehicleType(String type) async {}
  @override
  Future<void> markSetupDone() async {
    done = true;
  }
}

void main() {
  testWidgets(
    'requires choices, saves identity and units, then opens the dashboard',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final profile = _Profile();
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // Deterministic locale so the auto-detected country step is
      // predictable (device region -> United States).
      tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      final router = GoRouter(
        initialLocation: '/onboarding',
        routes: [
          GoRoute(
            path: '/onboarding',
            builder: (_, _) => const OnboardingScreen(),
          ),
          GoRoute(
            path: '/',
            builder: (_, _) =>
                const Scaffold(body: Text('Dashboard destination')),
          ),
        ],
      );
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [userProfileServiceProvider.overrideWithValue(profile)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Started'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Motorbike'));
      await tester.pump();
      await tester.tap(find.text('Continue with Motorbike'));
      await tester.pumpAndSettle();
      expect(find.text('Tell us about your bike'), findsOneWidget);
      // Make and Year both start on a neutral "Select..." placeholder, not
      // a silently pre-filled default, so Continue stays disabled until all
      // three fields — Make, Model and Year — are actually confirmed.
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Select make'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aprilia').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select model'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('RS 660').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Select year'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${DateTime.now().year + 1}').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // Driving frequency has its own screen, right after the vehicle —
      // its own question, not an addendum tucked under "what brings you
      // here?" — and it's the one that feeds the projected-score payoff
      // later on.
      expect(find.text('How often do you drive?'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Daily'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // Country step is separate from the profile step, and pre-fills from
      // the device locale (en_US -> United States) without any interaction.
      expect(find.text('Where are you driving?'), findsOneWidget);
      expect(find.text('United States'), findsOneWidget);
      await tester.ensureVisible(find.text('United States'));
      await tester.tap(find.text('United States'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Pakistan');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pakistan').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // "What brings you here?" used to come right after the country step
      // — removed as a near-duplicate of the "What's your goal?" question
      // later in the flow, so country now leads straight into the account
      // step.
      // Profile data gathered so far isn't persisted until the dedicated
      // build-profile screen, reached well after the driver profile step.
      expect(profile.name, isEmpty);
      expect(profile.country, isEmpty);
      expect(profile.done, isFalse);
      expect(find.text('Save your account'), findsOneWidget);
      expect(find.text('Continue with Google'), findsOneWidget);
      expect(find.text('Continue with Email'), findsOneWidget);
      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Miles'));
      await tester.tap(find.text('Miles'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('settings_units'), 'Imperial');
      expect(prefs.getString('onboarding_vehicle_type'), isNull);
      expect(prefs.getInt('onboarding_driving_focus'), isNull);
      expect(prefs.getString('onboarding_driving_frequency'), isNull);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explore without location'));
      await tester.pumpAndSettle();
      // What's your goal?, asked right before the driver profile so the
      // profile-build screen that follows can point straight at it.
      expect(find.text('What’s your goal?'), findsOneWidget);
      await tester.tap(find.text('Drive safer'));
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Your driver profile'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'Ali');
      await tester.pump();
      expect(find.text('Use 4–20 characters.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Taken');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('That name is taken. Try another.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Alex');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(find.text('Name available'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      // The "Building your profile" checklist (shown leaving this step,
      // ahead of the summary reveal) pauses briefly then reveals its 4
      // items at uneven, item-specific intervals (~11.1s total);
      // pumpAndSettle's 100ms-step heuristic doesn't reliably carry a
      // multi-stage staggered animation like this one all the way through,
      // so jump past its known total duration explicitly.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 11600));
      await tester.pumpAndSettle();
      expect(profile.name, 'Alex');
      expect(profile.country, 'Pakistan');
      expect(prefs.getString('onboarding_vehicle_type'), 'Motorbike');
      expect(prefs.getInt('onboarding_driving_focus'), 1);
      expect(prefs.getString('onboarding_driving_frequency'), 'Daily');
      // The celebration headline reveals word by word (separate Text
      // widgets internally), collapsed back into one Semantics label.
      expect(find.bySemanticsLabel('Alex, you’re ready.'), findsOneWidget);
      expect(find.text('Miles · mph'), findsOneWidget);
      expect(profile.done, isFalse);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      // Projected score is now a press-and-hold reveal (illustrative only:
      // base 70 for a motorbike, +14 for a daily rider — see
      // _projectedScoreBounds) rather than plain text, so the score only
      // appears after actually holding the button for its full duration.
      expect(
        find.text('Press and hold to reveal your score'),
        findsOneWidget,
      );
      expect(find.text('70–84'), findsNothing);
      final holdGesture = await tester.startGesture(
        tester.getCenter(find.byType(ScoreRevealCard)),
      );
      // A beat for the tap recognizer to resolve onTapDown through the
      // gesture arena before jumping the clock forward.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1900));
      await holdGesture.up();
      // The hold's completion triggers a real Future.delayed (the brief
      // white beat) before the count-up animation even starts — a Timer
      // scheduled as a side effect of a Ticker callback doesn't resolve
      // within the same pump() call that completed the Ticker, so it needs
      // its own explicit pump before pumpAndSettle can track the
      // count-up animation that follows it.
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('70–84'), findsOneWidget);
      // No Continue button on this step — the reveal itself finishes
      // onboarding after a short pause to actually read the score, straight
      // to the paywall (the social-proof screen that used to sit here was
      // removed — this app has no real reviews or downloads to honestly
      // show yet).
      await tester.pump(const Duration(milliseconds: 2700));
      await tester.pump();
      await tester.pumpAndSettle();
      if (kUnlockAllFeaturesForTesting) {
        expect(find.text('Dashboard destination'), findsOneWidget);
      } else {
        // Paywall is presented right after onboarding completes. Simulate a
        // purchase with the existing developer premium toggle instead of
        // driving a real RevenueCat purchase flow.
        expect(find.byType(EnroadPaywallView), findsOneWidget);
        container
            .read(premiumServiceProvider.notifier)
            .setDeveloperPremium(true);
        await tester.pumpAndSettle();
      }
      expect(profile.done, isTrue);
      expect(find.text('Dashboard destination'), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      expect(tester.takeException(), isNull);
    },
  );
}

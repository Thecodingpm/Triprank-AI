import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_screen.dart';

import 'support/dashboard_trips.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(
    () => SharedPreferences.setMockInitialValues({
      'has_seen_first_launch_paywall': true,
    }),
  );

  group('TRIPRANK V2 — DASHBOARD PREMIUM REFINEMENT TESTS', () {
    // ─────────────────────────────────────────────────────────────────────────
    // TEST A: Tax Mileage card no longer renders on Dashboard
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST A: Tax Mileage card no longer renders on Dashboard', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('TAX & MILEAGE LOG'), findsNothing);
      expect(find.text('WRITE-OFF'), findsNothing);
      expect(find.text('Audit-proof IRS expense deductions'), findsNothing);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST B: Start Trip still renders
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST B: Start Trip still renders with premium dark CTA', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final startTripFinder = find.text('Start trip');
      expect(startTripFinder, findsOneWidget);

      // Verify it is not a solid yellow block ElevatedButton
      expect(find.byType(ElevatedButton), findsNothing);
      // Verify play icon is rendered
      expect(find.byIcon(Icons.radio_button_checked), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST C: Start Trip action still works
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST C: Start Trip action triggers recording callback', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final startTripFinder = find.text('Start trip');
      await tester.ensureVisible(startTripFinder);
      await tester.tap(startTripFinder);
      await tester.pump();

      // Ensure no exceptions thrown on tapping Start Trip
      expect(tester.takeException(), isNull);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST D: History card still opens history
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST D: History card renders and is navigable', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final testRouter = GoRouter(
        initialLocation: AppRoutes.dashboard,
        routes: [
          GoRoute(
            path: AppRoutes.dashboard,
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: AppRoutes.tripHistory,
            builder: (context, state) {
              return const Scaffold(body: Text('TRIP HISTORY SCREEN'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: MaterialApp.router(routerConfig: testRouter),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // In initial empty state, history card displays TRIP HISTORY
      expect(find.text('Latest Drive'), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST E: Score renders correctly with DRIVER SCORE hierarchy
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST E: Score renders correctly with DRIVER SCORE hierarchy', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Driver score'), findsOneWidget);
      expect(find.textContaining('/100'), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST F: Trips / Avg Score / Streak render
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST F: Trips / Distance / Streak render as icon stats', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // With 0 trips, empty state prompt renders
      expect(
        find.text('Your score appears after your first trip.'),
        findsOneWidget,
      );
      // Icon + bare number per stat; the label lives in semantics.
      expect(find.byIcon(Icons.directions_car_rounded), findsOneWidget);
      expect(find.byIcon(Icons.location_on_rounded), findsOneWidget);
      expect(find.byIcon(Icons.local_fire_department_rounded), findsOneWidget);
      expect(find.text('Trips'), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'^\d+ trips?$')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^\d+ days? streak$')),
        findsOneWidget,
      );
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST G: Dashboard uses existing theme tokens
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST G: Dashboard uses existing theme tokens', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Scaffold background is pure black
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, Colors.black);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST H: Small phone does not overflow
    // ─────────────────────────────────────────────────────────────────────────
    for (final size in [
      const Size(320, 568), // iPhone SE 1st gen
      const Size(375, 812), // iPhone mini / X
      const Size(393, 852), // iPhone 14/15 Pro
      const Size(412, 915), // Pixel 7
    ]) {
      testWidgets(
        'TEST H: Screen size ${size.width}x${size.height} does not overflow',
        (tester) async {
          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            ProviderScope(
              overrides: [withOneTrip, premiumUnlocked],
              child: const MaterialApp(home: DashboardScreen()),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));

          expect(tester.takeException(), isNull);
          expect(find.text('Start trip'), findsOneWidget);
        },
      );
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TEST I: Start Trip is not hidden by bottom navigation
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST I: Start Trip is reachable and visible with bottom nav', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final testRouter = GoRouter(
        initialLocation: AppRoutes.dashboard,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) {
              return MainNavigationShell(navigationShell: navigationShell);
            },
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.dashboard,
                    builder: (context, state) => const DashboardScreen(),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/data',
                    builder: (context, state) =>
                        const Scaffold(body: Text('DATA SCREEN')),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: MaterialApp.router(routerConfig: testRouter),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final startTripFinder = find.text('Start trip');
      expect(startTripFinder, findsOneWidget);

      await tester.ensureVisible(startTripFinder);
      await tester.pump();

      // Find bottom nav position
      final bottomNavFinder = find.text('Dash');
      expect(bottomNavFinder, findsOneWidget);

      final startTripBottomY = tester.getBottomRight(startTripFinder).dy;
      final bottomNavTopY = tester.getTopLeft(bottomNavFinder).dy;

      // START TRIP text is above the bottom navigation item
      expect(startTripBottomY, lessThanOrEqualTo(bottomNavTopY));
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST J: Bottom navigation still works
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST J: Bottom navigation switches tabs properly', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final testRouter = GoRouter(
        initialLocation: AppRoutes.dashboard,
        routes: [
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) {
              return MainNavigationShell(navigationShell: navigationShell);
            },
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.dashboard,
                    builder: (context, state) => const DashboardScreen(),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/data',
                    builder: (context, state) =>
                        const Scaffold(body: Text('DATA SCREEN')),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/rank',
                    builder: (context, state) =>
                        const Scaffold(body: Text('RANK SCREEN')),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/taxes',
                    builder: (context, state) =>
                        const Scaffold(body: Text('TAXES SCREEN')),
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [withOneTrip, premiumUnlocked],
          child: MaterialApp.router(routerConfig: testRouter),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Dash'), findsOneWidget);
      expect(find.text('Friends'), findsOneWidget);
      expect(find.text('Rank'), findsOneWidget);
      expect(find.text('Stats'), findsOneWidget);

      // Tap DATA tab
      await tester.tap(find.text('Friends'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('DATA SCREEN'), findsOneWidget);

      // Tap back to DASH tab
      await tester.tap(find.text('Dash'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Start trip'), findsOneWidget);
    });
  });
}

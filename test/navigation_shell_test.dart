import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';

void main() {
  group('TripRank V2 — Chunk 1: Navigation Architecture Tests', () {
    test('AppRoutes contains all required canonical routes', () {
      expect(AppRoutes.dashboard, '/');
      expect(AppRoutes.analytics, '/analytics');
      expect(AppRoutes.leaderboard, '/leaderboard');
      expect(AppRoutes.taxMileage, '/tax-mileage');
      expect(AppRoutes.tripHistory, '/trip-history');
      expect(AppRoutes.tripDetails, '/trip-details');
      expect(AppRoutes.tripReplay, '/trip-replay');
      expect(AppRoutes.splash, '/splash');
      expect(AppRoutes.onboarding, '/onboarding');
      expect(AppRoutes.premium, '/premium');
    });

    test(
      'createAppRouter returns a router with StatefulShellRoute branches',
      () {
        final router = createAppRouter(observers: []);
        expect(router, isA<GoRouter>());

        // Find the StatefulShellRoute in the route hierarchy
        final shellRoutes = router.configuration.routes
            .whereType<StatefulShellRoute>()
            .toList();

        expect(
          shellRoutes.length,
          1,
          reason: 'Expected exactly one persistent StatefulShellRoute',
        );

        final shell = shellRoutes.first;
        expect(
          shell.branches.length,
          4,
          reason: 'Expected 4 branches: DASH, DATA, RANK, 1V1',
        );

        // Verify branch 0: Dashboard (/)
        final branch0Route = shell.branches[0].routes.first as GoRoute;
        expect(branch0Route.path, AppRoutes.dashboard);

        // Verify branch 1: Analytics (/analytics)
        final branch1Route = shell.branches[1].routes.first as GoRoute;
        expect(branch1Route.path, AppRoutes.analytics);

        // Verify branch 2: Leaderboard (/leaderboard)
        final branch2Route = shell.branches[2].routes.first as GoRoute;
        expect(branch2Route.path, AppRoutes.leaderboard);

        // Verify branch 3: Friend Battles (/driver-battle)
        final branch3Route = shell.branches[3].routes.first as GoRoute;
        expect(branch3Route.path, AppRoutes.driverBattle);
      },
    );

    test('Non-tab standalone routes are mounted on root navigator', () {
      final router = createAppRouter(observers: []);
      final rootPaths = router.configuration.routes
          .whereType<GoRoute>()
          .map((r) => r.path)
          .toSet();

      expect(rootPaths.contains(AppRoutes.splash), isTrue);
      expect(rootPaths.contains(AppRoutes.onboarding), isTrue);
      expect(rootPaths.contains(AppRoutes.drivingDashboard), isTrue);
      expect(rootPaths.contains(AppRoutes.profile), isTrue);
      expect(rootPaths.contains(AppRoutes.premium), isTrue);
      expect(rootPaths.contains(AppRoutes.tripHistory), isTrue);
      expect(rootPaths.contains('${AppRoutes.tripDetails}/:tripId'), isTrue);
      expect(rootPaths.contains('${AppRoutes.tripReplay}/:tripId'), isTrue);
      expect(rootPaths.contains(AppRoutes.hud), isTrue);
      expect(rootPaths.contains('/emergency-sos'), isFalse);
    });

    testWidgets(
      'MainNavigationShell replaces tax with 1v1 and preserves rankTabKey',
      (tester) async {
        // Mock StatefulNavigationShell by building the router
        final testRouter = GoRouter(
          initialLocation: '/',
          routes: [
            StatefulShellRoute.indexedStack(
              builder: (context, state, navigationShell) {
                return MainNavigationShell(navigationShell: navigationShell);
              },
              branches: [
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/',
                      builder: (context, state) => const Text('Screen 0: DASH'),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/data',
                      builder: (context, state) => const Text('Screen 1: DATA'),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/rank',
                      builder: (context, state) => const Text('Screen 2: RANK'),
                    ),
                  ],
                ),
                StatefulShellBranch(
                  routes: [
                    GoRoute(
                      path: '/driver-battle',
                      builder: (context, state) =>
                          const Text('Screen 3: 1V1'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(MaterialApp.router(routerConfig: testRouter));
        await tester.pumpAndSettle();

        // Check tab labels
        expect(find.text('DASH'), findsOneWidget);
        expect(find.text('DATA'), findsOneWidget);
        expect(find.text('RANK'), findsOneWidget);
        expect(find.text('TAXES'), findsNothing);
        expect(find.text('1V1'), findsOneWidget);

        // Check rankTabKey is mounted
        expect(MainNavigationShell.rankTabKey.currentContext, isNotNull);

        // Initial active screen is DASH
        expect(find.text('Screen 0: DASH'), findsOneWidget);

        // Tap DATA tab
        await tester.tap(find.text('DATA'));
        await tester.pumpAndSettle();
        expect(find.text('Screen 1: DATA'), findsOneWidget);

        // Tap RANK tab
        await tester.tap(find.text('RANK'));
        await tester.pumpAndSettle();
        expect(find.text('Screen 2: RANK'), findsOneWidget);


        await tester.tap(find.text('1V1'));
        await tester.pumpAndSettle();
        expect(find.text('Screen 3: 1V1'), findsOneWidget);

        // Tap DASH tab again
        await tester.tap(find.text('DASH'));
        await tester.pumpAndSettle();
        expect(find.text('Screen 0: DASH'), findsOneWidget);

        // Rapid tab switching stress test (50 switches)
        for (int i = 0; i < 50; i++) {
          final tabIndex = i % 4;
          final tabName = ['DASH', 'DATA', 'RANK', '1V1'][tabIndex];
          await tester.tap(find.text(tabName));
          await tester.pump();
        }
        await tester.pumpAndSettle();

        // Confirm no exception and current screen is stable
        expect(tester.takeException(), isNull);
      },
    );
  });
}

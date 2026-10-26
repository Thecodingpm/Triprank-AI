import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_screen.dart';

import 'support/dashboard_trips.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  SharedPreferences.setMockInitialValues({
    'has_seen_first_launch_paywall': true,
  });

  testWidgets(
    'When tapping DASH tab, DashboardScreen is rendered with authentic dashboard UI before recording',
    (tester) async {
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
              // BRANCH 0: Dashboard (DASH) — matches app_router.dart
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: AppRoutes.dashboard,
                    builder: (context, state) => const DashboardScreen(),
                  ),
                ],
              ),
              // BRANCH 1: DATA placeholder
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
          overrides: [withOneTrip],
          child: MaterialApp.router(routerConfig: testRouter),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Confirm DASH label is present in bottom bar
      final dashTabFinder = find.text('Dash');
      expect(dashTabFinder, findsOneWidget);

      // 2. Tap DASH tab
      await tester.tap(dashTabFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 3. Confirm EXACT runtime widget is DashboardScreen
      expect(find.byType(DashboardScreen), findsOneWidget);

      // 4. Confirm classic dashboard components render when idle
      expect(find.text('Start trip'), findsOneWidget);
      expect(find.text('Driver score'), findsOneWidget);

      // 5. Confirm map is NOT forced before trip starts
      expect(find.byType(ActiveDriveView), findsNothing);
    },
  );
}

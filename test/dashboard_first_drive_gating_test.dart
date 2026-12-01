import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_screen.dart';
import 'package:trip_pulse_ai/ui/dashboard/first_drive_hero.dart';

import 'support/dashboard_trips.dart';

final _locating = socialLocationProvider.overrideWith(
  (ref) =>
      Stream.value(const SocialLocationState(SocialLocationStatus.locating)),
);

Future<void> _pump(WidgetTester tester, List<Override> overrides) async {
  await tester.binding.setSurfaceSize(const Size(393, 852));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [_locating, premiumUnlocked, ...overrides],
      child: const MaterialApp(home: DashboardScreen()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('no trips shows the first-drive screen, never zeroed stats', (
    tester,
  ) async {
    await _pump(tester, [
      dashboardTripsProvider.overrideWith((ref) async => const <Trip>[]),
    ]);
    expect(find.byType(FirstDriveHero), findsOneWidget);
    expect(find.text('Driver score'), findsNothing);
  });

  testWidgets('first load shows a spinner, not the stats or first-drive UI', (
    tester,
  ) async {
    final never = Completer<List<Trip>>();
    await _pump(tester, [
      dashboardTripsProvider.overrideWith((ref) => never.future),
    ]);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Driver score'), findsNothing);
    expect(find.byType(FirstDriveHero), findsNothing);
  });

  testWidgets(
    'a failed load with no local trips shows the retry state, not the first-drive hero',
    (tester) async {
      await _pump(tester, [
        dashboardTripsProvider.overrideWith(
          (ref) => Future<List<Trip>>.error(StateError('offline')),
        ),
      ]);
      // A load failure must never be presented as "you have never driven" —
      // that is how a quota/network error used to look like data loss.
      expect(find.text('COULD NOT LOAD YOUR TRIPS'), findsOneWidget);
      expect(find.text('RETRY'), findsOneWidget);
      expect(find.byType(FirstDriveHero), findsNothing);
      expect(find.text('Driver score'), findsNothing);
    },
  );

  testWidgets('a refresh keeps the first-drive screen up (no stats flash)', (
    tester,
  ) async {
    var calls = 0;
    final slow = Completer<List<Trip>>();
    await _pump(tester, [
      dashboardTripsProvider.overrideWith(
        (ref) => calls++ == 0 ? Future.value(const <Trip>[]) : slow.future,
      ),
    ]);
    expect(find.byType(FirstDriveHero), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(DashboardScreen)),
    );
    container.invalidate(dashboardTripsProvider);
    await tester.pump();
    expect(find.byType(FirstDriveHero), findsOneWidget);
    expect(find.text('Driver score'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('an account with trips gets the stats dashboard', (tester) async {
    await _pump(tester, [withOneTrip]);
    expect(find.text('Driver score'), findsOneWidget);
    expect(find.byType(FirstDriveHero), findsNothing);
  });

  testWidgets(
    'the avatar opens Settings on both the first-drive screen and dashboard',
    (tester) async {
      Future<void> tapAvatarWith(Override trips, String expected) async {
        final router = GoRouter(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const DashboardScreen()),
            GoRoute(
              path: AppRoutes.profile,
              builder: (_, _) => const Text('SETTINGS_PAGE'),
            ),
            GoRoute(
              path: AppRoutes.avatarSelection,
              builder: (_, _) => const Text('AVATAR_PAGE'),
            ),
            GoRoute(
              path: AppRoutes.premium,
              builder: (_, _) => const SizedBox(),
            ),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [_locating, premiumUnlocked, trips],
            child: MaterialApp.router(routerConfig: router),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.bySemanticsLabel(RegExp('^Settings')));
        await tester.pumpAndSettle();
        expect(find.text(expected), findsOneWidget);
      }

      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tapAvatarWith(
        dashboardTripsProvider.overrideWith((ref) async => const <Trip>[]),
        'SETTINGS_PAGE',
      );
      await tapAvatarWith(withOneTrip, 'SETTINGS_PAGE');
    },
  );
}

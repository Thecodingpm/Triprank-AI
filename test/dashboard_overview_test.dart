import 'dart:io';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/services/revenue_cat/revenue_cat_service.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_overview.dart';

class _Score extends StateNotifier<DriverScoreState>
    implements DriverScoreViewModel {
  _Score(super.state);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Store extends StateNotifier<RevenueCatState>
    implements RevenueCatService {
  _Store() : super(const RevenueCatState(status: RCStatus.free));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final entry in {
      'DashboardTest':
          '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
      'MaterialIcons':
          '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    }.entries) {
      final file = File(entry.value);
      if (await file.exists()) {
        final loader = FontLoader(entry.key)
          ..addFont(
            Future.value(ByteData.sublistView(await file.readAsBytes())),
          );
        await loader.load();
      }
    }
  });
  testWidgets('four tabs preserve existing branch destinations without Trips', (
    tester,
  ) async {
    final router = GoRouter(
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) =>
              MainNavigationShell(navigationShell: shell),
          branches: List.generate(
            5,
            (index) => StatefulShellBranch(
              routes: [
                GoRoute(
                  path: index == 0 ? '/' : '/branch$index',
                  builder: (context, state) => Text('Destination $index'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    expect(find.text('Trips'), findsNothing);
    for (final entry in {
      'Friends': 2,
      'Rank': 3,
      'You': 4,
      'Dash': 0,
    }.entries) {
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(find.text('Destination ${entry.value}'), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final size in [const Size(320, 568), const Size(393, 852)]) {
    testWidgets(
      'dashboard empty state is honest and start action works at $size',
      (tester) async {
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        var started = 0;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              driverScoreProvider.overrideWith(
                (_) => _Score(const DriverScoreState(isLoading: false)),
              ),
              dashboardTripsProvider.overrideWith((_) async => <Trip>[]),
              revenueCatServiceProvider.overrideWith((_) => _Store()),
            ],
            child: MaterialApp(
              theme: ThemeData.dark().copyWith(
                splashFactory: NoSplash.splashFactory,
                textTheme: ThemeData.dark().textTheme.apply(
                  fontFamily: 'DashboardTest',
                ),
              ),
              home: Scaffold(
                backgroundColor: Colors.black,
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                    onStartTrip: () => started++,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Your first route starts here.'), findsOneWidget);
        expect(find.text('85'), findsNothing);
        await tester.ensureVisible(find.text('Start trip'));
        await tester.tap(find.text('Start trip'));
        expect(started, 1);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'latest drive without geometry keeps trip accessible; render layout',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            driverScoreProvider.overrideWith(
              (_) => _Score(
                const DriverScoreState(
                  overallScore: 85,
                  totalTrips: 12,
                  totalDistanceKm: 148,
                  streak: 3,
                  isLoading: false,
                ),
              ),
            ),
            dashboardTripsProvider.overrideWith(
              (_) async => [
                Trip(
                  id: 'latest',
                  name: 'Evening drive',
                  startTime: DateTime(2026, 10, 9, 18, 24),
                  status: TripStatus.completed,
                  route: const [],
                  events: const [],
                ),
              ],
            ),
            revenueCatServiceProvider.overrideWith((_) => _Store()),
          ],
          child: MaterialApp(
            theme: ThemeData.dark().copyWith(
              splashFactory: NoSplash.splashFactory,
              textTheme: ThemeData.dark().textTheme.apply(
                fontFamily: 'DashboardTest',
              ),
            ),
            home: RepaintBoundary(
              key: boundaryKey,
              child: Scaffold(
                backgroundColor: Colors.black,
                body: SingleChildScrollView(
                  child: DashboardOverview(
                    startKey: GlobalKey(),
                    battleKey: GlobalKey(),
                    onStartTrip: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Evening drive'), findsOneWidget);
      expect(find.text('Route unavailable'), findsOneWidget);
      expect(find.text('View trip'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final image =
            await (boundaryKey.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          '/tmp/triprank-dashboard-render.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    },
  );
}

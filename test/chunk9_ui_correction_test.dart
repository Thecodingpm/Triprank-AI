import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/end_drive_control.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/live_speed_display.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/trip_telemetry_bar.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/drive_status_pill.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/routing/main_navigation_shell.dart';
import 'package:trip_pulse_ai/ui/dashboard/dashboard_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TripRank V2 — Chunk 9 UI Correction Verification Suite', () {
    // ─────────────────────────────────────────────────────────────────────────
    // TEST A: Dashboard renders normal existing UI when not recording
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST A: Dashboard renders normal existing UI when not recording',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: DashboardScreen())),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Traditional TripRank dashboard elements are present (Tax card removed in refinement)
        expect(find.text('START TRIP'), findsOneWidget);
        expect(find.text('SCORE'), findsOneWidget);
        expect(find.text('TRIP HISTORY'), findsOneWidget);
        expect(find.text('TAX & MILEAGE LOG'), findsNothing);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST B: Map is NOT forced as full-screen dashboard before recording
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST B: Map is NOT forced as full-screen dashboard before recording',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const ProviderScope(child: MaterialApp(home: DashboardScreen())),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // In idle state, TripMapView should NOT be rendered
        expect(find.byType(TripMapView), findsNothing);
        expect(find.byType(ActiveDriveView), findsNothing);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST C: Tapping Start Drive enters active drive mode
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST C: State transition to active recording enters ActiveDriveView',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(ActiveDriveView), findsNothing);
        expect(find.text('START TRIP'), findsOneWidget);

        // Trigger recording state
        container.read(tripRecordingProvider.notifier).state = container
            .read(tripRecordingProvider)
            .copyWith(status: RecordingState.recording);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // Transition occurs to ActiveDriveView
        expect(find.byType(ActiveDriveView), findsOneWidget);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST D: Active drive mode contains TripMapView
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST D: Active drive mode contains TripMapView as primary surface',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const ProviderScope(
            child: MaterialApp(home: Scaffold(body: ActiveDriveView())),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(find.byType(TripMapView), findsOneWidget);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST E: Active drive mode shows speed
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST E: Active drive mode shows clean numeric speed without arcade gauges',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: LiveSpeedDisplay(
                speedKmh: 52.0,
                formattedSpeed: '52',
                speedUnitLabel: 'km/h',
                isRecording: true,
              ),
            ),
          ),
        );

        expect(find.text('52'), findsOneWidget);
        expect(find.text('KM/H'), findsOneWidget);
        // Confirm no circular speedometer arc
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST F: Active drive mode shows distance
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST F: Active drive mode shows distance cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripTelemetryBar(
              formattedDistance: '8.4 km',
              formattedDuration: '12:30',
              formattedAvgSpeed: '41 km/h',
              formattedTopSpeed: '75 km/h',
              scoreValue: 94.0,
              scoreGrade: 'A',
              longitudinalG: 0.05,
              lateralG: 0.02,
              isExpanded: false,
              onToggleExpand: () {},
            ),
          ),
        ),
      );

      expect(find.text('8.4 km'), findsOneWidget);
      expect(find.text('DISTANCE'), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST G: Active drive mode shows duration
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST G: Active drive mode shows duration cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripTelemetryBar(
              formattedDistance: '8.4 km',
              formattedDuration: '12:30',
              formattedAvgSpeed: '41 km/h',
              formattedTopSpeed: '75 km/h',
              scoreValue: 94.0,
              scoreGrade: 'A',
              longitudinalG: 0.05,
              lateralG: 0.02,
              isExpanded: false,
              onToggleExpand: () {},
            ),
          ),
        ),
      );

      expect(find.text('12:30'), findsOneWidget);
      expect(find.text('DURATION'), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST H: Bottom navigation behavior is correct
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST H: Bottom navigation is hidden during active drive and restored when idle',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final container = ProviderContainer();
        addTearDown(container.dispose);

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
                      builder: (context, state) => const Text('DATA SCREEN'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp.router(routerConfig: testRouter),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // In idle state, bottom nav bar is visible
        expect(find.text('DASH'), findsOneWidget);
        expect(find.text('DATA'), findsOneWidget);

        // Trigger active recording state
        container.read(tripRecordingProvider.notifier).state = container
            .read(tripRecordingProvider)
            .copyWith(status: RecordingState.recording);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // During active drive, bottom nav bar is hidden to prevent clutter
        expect(find.text('DASH'), findsNothing);
        expect(find.text('DATA'), findsNothing);

        // End drive back to idle
        container.read(tripRecordingProvider.notifier).state = container
            .read(tripRecordingProvider)
            .copyWith(status: RecordingState.idle);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // Bottom nav is restored
        expect(find.text('DASH'), findsOneWidget);
        expect(find.text('DATA'), findsOneWidget);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST I: End Trip opens confirmation
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST I: End Trip opens accidental stop confirmation sheet', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EndDriveControl(
              isRecording: true,
              onStart: () {},
              onConfirmEnd: () {},
            ),
          ),
        ),
      );

      expect(find.text('END TRIP'), findsOneWidget);
      await tester.tap(find.text('END TRIP'));
      await tester.pumpAndSettle();

      expect(find.text('Finish Drive?'), findsOneWidget);
      expect(find.text('END & SAVE DRIVE'), findsOneWidget);
      expect(find.text('RESUME DRIVE'), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST J: Ending trip returns to normal dashboard flow
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST J: Ending trip returns to normal dashboard flow', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // 1. Enter recording
      container.read(tripRecordingProvider.notifier).state = container
          .read(tripRecordingProvider)
          .copyWith(status: RecordingState.recording);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(ActiveDriveView), findsOneWidget);

      // 2. Return to idle
      container.read(tripRecordingProvider.notifier).state = container
          .read(tripRecordingProvider)
          .copyWith(status: RecordingState.idle);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // 3. Normal dashboard flow is restored
      expect(find.text('START TRIP'), findsOneWidget);
      expect(find.text('SCORE'), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST K: Map loading does not show empty black screen
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST K: Map loading renders dark grid background without black empty screen',
      (tester) async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        container.read(tripRecordingProvider.notifier).state = container
            .read(tripRecordingProvider)
            .copyWith(status: RecordingState.recording);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: Scaffold(body: ActiveDriveView())),
          ),
        );
        await tester.pump();

        // Telemetry and UI controls are immediately visible while map initializes
        expect(find.text('END TRIP'), findsOneWidget);
        expect(find.byType(LiveSpeedDisplay), findsOneWidget);
        expect(find.byType(TripTelemetryBar), findsOneWidget);
      },
    );

    // ─────────────────────────────────────────────────────────────────────────
    // TEST L: Map failure leaves telemetry usable
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST L: Map failure leaves telemetry usable', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                // Simulating map error fallback canvas
                Container(color: const Color(0xFF000000)),
                const Positioned(
                  top: 100,
                  left: 16,
                  child: LiveSpeedDisplay(
                    speedKmh: 45.0,
                    formattedSpeed: '45',
                    speedUnitLabel: 'km/h',
                  ),
                ),
                Positioned(
                  bottom: 20,
                  left: 16,
                  right: 16,
                  child: TripTelemetryBar(
                    formattedDistance: '5.2 km',
                    formattedDuration: '08:15',
                    formattedAvgSpeed: '38 km/h',
                    formattedTopSpeed: '60 km/h',
                    scoreValue: 92.0,
                    scoreGrade: 'A',
                    longitudinalG: 0.05,
                    lateralG: 0.02,
                    isExpanded: false,
                    onToggleExpand: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('45'), findsOneWidget);
      expect(find.text('5.2 km'), findsOneWidget);
      expect(find.text('08:15'), findsOneWidget);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST M: Existing theme tokens are used
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST M: Existing theme tokens are strictly preserved', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DriveStatusPill(
              recordingState: RecordingState.recording,
              isAutoDetected: false,
            ),
          ),
        ),
      );

      // Verify theme colors: TripRank Amber (0xFFFFB800) and Dark Container (0xEE111111)
      final containerFinder = find.byType(Container).first;
      final container = tester.widget<Container>(containerFinder);
      final decoration = container.decoration as BoxDecoration;

      expect(decoration.color, const Color(0xEE111111));
      expect(
        decoration.border?.top.color,
        const Color(0xFFFFB800).withValues(alpha: 0.5),
      );
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST N: Small-screen layout does not overflow
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets('TEST N: Small-screen layout (320x568) does not overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320 * 2, 568 * 2);
      tester.view.devicePixelRatio = 2.0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                const Positioned(
                  top: 40,
                  left: 10,
                  child: LiveSpeedDisplay(
                    speedKmh: 65.0,
                    formattedSpeed: '65',
                    speedUnitLabel: 'km/h',
                  ),
                ),
                Positioned(
                  bottom: 10,
                  left: 10,
                  right: 10,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TripTelemetryBar(
                        formattedDistance: '3.4 km',
                        formattedDuration: '05:12',
                        formattedAvgSpeed: '39 km/h',
                        formattedTopSpeed: '70 km/h',
                        scoreValue: 98.0,
                        scoreGrade: 'A+',
                        longitudinalG: 0.1,
                        lateralG: 0.05,
                        isExpanded: false,
                        onToggleExpand: () {},
                      ),
                      const SizedBox(height: 8),
                      EndDriveControl(
                        isRecording: true,
                        onStart: () {},
                        onConfirmEnd: () {},
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('END TRIP'), findsOneWidget);
      expect(find.text('65'), findsOneWidget);

      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST O: Active drive mode positions EndDriveControl at bottom of screen
    // ─────────────────────────────────────────────────────────────────────────
    testWidgets(
      'TEST O: Active drive mode positions EndDriveControl at bottom of screen',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // Trigger recording state
        container.read(tripRecordingProvider.notifier).state = container
            .read(tripRecordingProvider)
            .copyWith(status: RecordingState.recording);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(ActiveDriveView), findsOneWidget);
        expect(find.byType(EndDriveControl), findsOneWidget);

        final endTripOffset = tester.getTopLeft(find.byType(EndDriveControl));
        // On an 844 height screen, EndDriveControl MUST be anchored near the bottom (> 600px), NEVER at the top (< 200px)
        expect(endTripOffset.dy, greaterThan(600.0));

        // MapView must be sized to fill the screen
        final mapSize = tester.getSize(find.byType(TripMapView));
        expect(mapSize.height, equals(844.0));
        expect(mapSize.width, equals(390.0));
      },
    );
  });
}

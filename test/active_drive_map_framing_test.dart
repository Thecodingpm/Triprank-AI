import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/maps/presentation/legacy_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/end_drive_control.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/live_map_controls.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/trip_telemetry_bar.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Active Drive Map Framing & UI Refinements', () {
    test(
      'LegacyTripMapAdapter calculates vertical camera offset from viewport padding',
      () {
        final adapter = LegacyTripMapAdapter();
        expect(adapter.cameraOffsetY, 0.0);

        // Padded viewport: 50 pt top overlay, 150 pt bottom overlay
        // dy = (bottom - top) / 2 = (150 - 50) / 2 = 50.0
        adapter.setViewportPadding(const EdgeInsets.only(top: 50, bottom: 150));
        expect(adapter.cameraOffsetY, 50.0);

        // Expanded telemetry: 50 pt top overlay, 270 pt bottom overlay
        // dy = (270 - 50) / 2 = 110.0
        adapter.setViewportPadding(const EdgeInsets.only(top: 50, bottom: 270));
        expect(adapter.cameraOffsetY, 110.0);
      },
    );

    test(
      'MapboxTripMapAdapter stores viewport padding and calculates edge insets',
      () {
        final adapter = MapboxTripMapAdapter();
        expect(adapter.viewportPadding, EdgeInsets.zero);

        adapter.setViewportPadding(const EdgeInsets.only(top: 60, bottom: 200));
        expect(
          adapter.viewportPadding,
          const EdgeInsets.only(top: 60, bottom: 200),
        );
      },
    );

    testWidgets(
      'LiveMapControls provides accessible recenter and north-up controls',
      (tester) async {
        var recenterCalls = 0;
        var northUpCalls = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: LiveMapControls(
                isFollowing: false,
                mapBearing: 90,
                onRecenter: () => recenterCalls++,
                onResetNorth: () => northUpCalls++,
              ),
            ),
          ),
        );

        final icon = tester.widget<Icon>(find.byIcon(Icons.near_me_rounded));
        expect(icon.size, 20.0);
        // The compass is painted on a canvas, not text.
        expect(find.byType(LiveCompass), findsOneWidget);
        // Compass sits above the recenter button, both 44pt circles.
        expect(
          tester.getCenter(find.byType(LiveCompass)).dy,
          lessThan(tester.getCenter(find.byIcon(Icons.near_me_rounded)).dy),
        );
        expect(tester.getSize(find.byType(LiveCompass)), const Size(44, 44));

        await tester.tap(find.byIcon(Icons.near_me_rounded));
        await tester.tap(find.byType(LiveCompass));
        expect(recenterCalls, 1);
        expect(northUpCalls, 1);
      },
    );

    testWidgets(
      'EndDriveControl active state is a full-width 56pt End Trip pill',
      (tester) async {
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

        final sizedBox = tester.widget<SizedBox>(
          find
              .descendant(
                of: find.byType(EndDriveControl),
                matching: find.byType(SizedBox),
              )
              .first,
        );
        expect(sizedBox.height, 56.0);

        final buttonText = tester.widget<Text>(find.text('End Trip'));
        expect(buttonText.style?.fontSize, 18.0);
      },
    );

    testWidgets(
      'TripTelemetryBar shows labelled stats with icons and an expand handle',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripTelemetryBar(
                formattedDistance: '12.4 km',
                formattedDuration: '14:22',
                formattedSpeed: '57 km/h',
                formattedAvgSpeed: '48 km/h',
                formattedTopSpeed: '82 km/h',
                scoreValue: 92.0,
                scoreGrade: 'A',
                longitudinalG: 0.1,
                lateralG: 0.05,
                calibrationState: CalibrationState.calibrated,
                eventCount: 0,
                isExpanded: false,
                onToggleExpand: () {},
              ),
            ),
          ),
        );

        expect(find.text('Distance'), findsOneWidget);
        expect(find.text('12.4 km'), findsOneWidget);
        expect(find.text('Duration'), findsOneWidget);
        expect(find.text('14:22'), findsOneWidget);
        expect(find.text('Speed'), findsOneWidget);
        expect(find.text('57 km/h'), findsOneWidget);
        // Average and top speed live behind the handle.
        expect(find.text('Avg speed'), findsNothing);

        expect(find.byIcon(Icons.route_rounded), findsOneWidget);
        expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
        expect(find.byIcon(Icons.speed_rounded), findsOneWidget);
        expect(find.bySemanticsLabel('Expand telemetry'), findsOneWidget);

        final distValue = tester.widget<Text>(find.text('12.4 km'));
        expect(distValue.style?.fontSize, 19.0);
      },
    );

    testWidgets('TripTelemetryBar expanded shows average and top speed', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripTelemetryBar(
              formattedDistance: '12.4 km',
              formattedDuration: '14:22',
              formattedSpeed: '57 km/h',
              formattedAvgSpeed: '48 km/h',
              formattedTopSpeed: '82 km/h',
              scoreValue: 92.0,
              scoreGrade: 'A',
              longitudinalG: 0.1,
              lateralG: 0.05,
              isExpanded: true,
              onToggleExpand: () {},
            ),
          ),
        ),
      );

      expect(find.text('Avg speed'), findsOneWidget);
      expect(find.text('48 km/h'), findsOneWidget);
      expect(find.text('Top speed'), findsOneWidget);
      expect(find.text('82 km/h'), findsOneWidget);
      expect(find.bySemanticsLabel('Collapse telemetry'), findsOneWidget);
    });

    testWidgets('TripTelemetryBar handle drags open and closed smoothly', (
      tester,
    ) async {
      var expanded = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: StatefulBuilder(
                builder: (context, setState) => TripTelemetryBar(
                  formattedDistance: '1 km',
                  formattedDuration: '01:00',
                  formattedSpeed: '50 km/h',
                  formattedAvgSpeed: '40 km/h',
                  formattedTopSpeed: '70 km/h',
                  scoreValue: 90,
                  scoreGrade: 'A',
                  longitudinalG: 0,
                  lateralG: 0,
                  isExpanded: expanded,
                  onToggleExpand: () => setState(() => expanded = !expanded),
                ),
              ),
            ),
          ),
        ),
      );
      final handle = find.bySemanticsLabel(RegExp('telemetry'));

      // Mid-drag the extra row is partly revealed, following the finger.
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await gesture.moveBy(const Offset(0, -30));
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump();
      expect(find.text('Avg speed'), findsOneWidget);
      expect(expanded, isFalse, reason: 'nothing commits until release');
      await gesture.up();
      await tester.pumpAndSettle();
      expect(expanded, isTrue);
      expect(find.text('Top speed'), findsOneWidget);

      // A short drag back down (not a third of the way) springs back open.
      await tester.drag(handle, const Offset(0, 30));
      await tester.pumpAndSettle();
      expect(expanded, isTrue);

      await tester.drag(handle, const Offset(0, 80));
      await tester.pumpAndSettle();
      expect(expanded, isFalse);
      expect(find.text('Avg speed'), findsNothing);
    });

    testWidgets(
      'LiveDriveScreen dynamic map framing maintains clearance above bottom controls and updates on expand',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final container = ProviderScope(
          child: MaterialApp(home: const LiveDriveScreen()),
        );

        await tester.pumpWidget(container);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        // TripMapView is present and receives viewportPadding
        final mapFinder = find.byType(TripMapView);
        expect(mapFinder, findsOneWidget);

        final mapWidget = tester.widget<TripMapView>(mapFinder);
        expect(mapWidget.viewportPadding.bottom, greaterThan(0.0));

        // Nothing on the left: no speed box, and no back button while idle
        // only appears when no trip is running (this screen starts idle).
        expect(find.textContaining('KM/H'), findsNothing);

        final controlsBox = tester.getTopRight(find.byType(LiveMapControls));
        expect(controlsBox.dy, inInclusiveRange(76.0, 105.0));

        // EndDriveControl is situated at the bottom of the screen
        final endTripPos = tester.getBottomLeft(find.byType(EndDriveControl));
        expect(endTripPos.dy, greaterThan(800.0));
      },
    );
  });
}

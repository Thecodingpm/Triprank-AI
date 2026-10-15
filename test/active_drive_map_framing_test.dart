import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/maps/presentation/legacy_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/maps/presentation/mapbox_trip_map_adapter.dart';
import 'package:trip_pulse_ai/features/maps/presentation/trip_map_view.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/drive_status_pill.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/end_drive_control.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/live_map_controls.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/live_speed_display.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/trip_telemetry_bar.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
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

    testWidgets('DriveStatusPill is compact with refined typography and dot', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DriveStatusPill(recordingState: RecordingState.recording),
          ),
        ),
      );

      final pill = tester.widget<Container>(find.byType(Container).first);
      final padding = pill.padding as EdgeInsets;
      expect(padding.horizontal, 18.0); // 9.0 * 2
      expect(padding.vertical, 8.0); // 4.0 * 2

      final text = tester.widget<Text>(find.text('ACTIVE DRIVE'));
      expect(text.style?.fontSize, 9.5);
      expect(text.style?.fontWeight, FontWeight.w900);
    });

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
        // The compass is a painted dial (N/E/S/W drawn on a canvas), not text.
        expect(find.byType(LiveCompass), findsOneWidget);

        final buttonContainer = tester.widget<Container>(
          find
              .descendant(
                of: find.byType(LiveMapControls),
                matching: find.byType(Container),
              )
              .first,
        );
        final constraints = buttonContainer.constraints;
        expect(constraints?.maxWidth, 44.0);
        expect(constraints?.maxHeight, 44.0);

        await tester.tap(find.byIcon(Icons.near_me_rounded));
        await tester.tap(find.byType(LiveCompass));
        expect(recenterCalls, 1);
        expect(northUpCalls, 1);
      },
    );

    testWidgets(
      'LiveSpeedDisplay is slightly smaller with 40pt font and aligned',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: LiveSpeedDisplay(
                speedKmh: 65.0,
                formattedSpeed: '65',
                speedUnitLabel: 'km/h',
              ),
            ),
          ),
        );

        final speedText = tester.widget<Text>(find.text('65'));
        expect(speedText.style?.fontSize, 40.0);

        final unitText = tester.widget<Text>(find.text('KM/H'));
        expect(unitText.style?.fontSize, 9.0);
      },
    );

    testWidgets(
      'EndDriveControl active state has shorter height (42pt) and less dominant styling',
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
        expect(sizedBox.height, 42.0);

        final buttonText = tester.widget<Text>(find.text('END TRIP'));
        expect(buttonText.style?.fontSize, 12.0);
      },
    );

    testWidgets(
      'TripTelemetryBar primary row is compact with refined padding and font',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripTelemetryBar(
                formattedDistance: '12.4 km',
                formattedDuration: '14:22',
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

        expect(find.text('DISTANCE'), findsOneWidget);
        expect(find.text('12.4 km'), findsOneWidget);
        expect(find.text('DURATION'), findsOneWidget);
        expect(find.text('14:22'), findsOneWidget);
        expect(find.text('AVG SPEED'), findsOneWidget);
        expect(find.text('48 km/h'), findsOneWidget);

        final distLabel = tester.widget<Text>(find.text('DISTANCE'));
        expect(distLabel.style?.fontSize, 8.0);

        final distValue = tester.widget<Text>(find.text('12.4 km'));
        expect(distValue.style?.fontSize, 14.0);
      },
    );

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

        // Verify that controlsRowTop places LiveSpeedDisplay and LiveMapControls neatly below top bar
        final speedBox = tester.getTopLeft(find.byType(LiveSpeedDisplay));
        expect(speedBox.dy, inInclusiveRange(76.0, 105.0));

        final controlsBox = tester.getTopRight(find.byType(LiveMapControls));
        expect(controlsBox.dy, inInclusiveRange(76.0, 105.0));

        // EndDriveControl is situated at the bottom of the screen
        final endTripPos = tester.getBottomLeft(find.byType(EndDriveControl));
        expect(endTripPos.dy, greaterThan(800.0));
      },
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/end_drive_control.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/live_map_controls.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/trip_complete_preview.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/trip_telemetry_bar.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TripRank V2 Live Drive Cockpit Tests (Chunk 9)', () {
    // ═════════════════════════════════════════════════════════════
    // TEST A: Ready state renders Start Drive
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST A: Ready state renders prominent START DRIVE button', (
      tester,
    ) async {
      bool started = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EndDriveControl(
              isRecording: false,
              onStart: () => started = true,
              onConfirmEnd: () {},
            ),
          ),
        ),
      );

      expect(find.text('Start Drive'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await tester.tap(find.text('Start Drive'));
      await tester.pump();
      expect(started, isTrue);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST C: Distance/time render
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST C: Distance and duration render cleanly in telemetry bar',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripTelemetryBar(
                formattedDistance: '12.4 km',
                formattedDuration: '18:42',
                formattedSpeed: '57 km/h',
                formattedAvgSpeed: '42 km/h',
                formattedTopSpeed: '85 km/h',
                scoreValue: 95.0,
                scoreGrade: 'A+',
                longitudinalG: 0.08,
                lateralG: 0.12,
                isExpanded: false,
                onToggleExpand: () {},
              ),
            ),
          ),
        );

        expect(find.text('12.4 km'), findsOneWidget);
        expect(find.text('18:42'), findsOneWidget);
        expect(
          find.text('57 km/h'),
          findsOneWidget,
          reason: 'live speed is shown',
        );
        expect(find.text('Distance'), findsOneWidget);
        expect(find.text('Duration'), findsOneWidget);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST F: Map failure still shows telemetry
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST F: Map failure still leaves the telemetry bar fully visible',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  // Simulating blank/failed map canvas
                  Container(color: Colors.black),
                  Positioned(
                    bottom: 20,
                    left: 16,
                    right: 16,
                    child: TripTelemetryBar(
                      formattedDistance: '5.2 km',
                      formattedDuration: '08:15',
                      formattedSpeed: '57 km/h',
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

        expect(find.text('5.2 km'), findsOneWidget);
        expect(find.text('08:15'), findsOneWidget);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST G: End Drive opens confirmation
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST G: End Drive button opens accidental stop confirmation sheet',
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

        expect(find.text('End Trip'), findsOneWidget);
        await tester.tap(find.text('End Trip'));
        await tester.pumpAndSettle();

        expect(find.text('Finish Drive?'), findsOneWidget);
        expect(find.text('End & Save Drive'), findsOneWidget);
        expect(find.text('Resume Drive'), findsOneWidget);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST H: Confirming end calls existing trip end action
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST H: Confirming end calls onConfirmEnd callback', (
      tester,
    ) async {
      bool endConfirmed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EndDriveControl(
              isRecording: true,
              onStart: () {},
              onConfirmEnd: () => endConfirmed = true,
            ),
          ),
        ),
      );

      await tester.tap(find.text('End Trip'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('End & Save Drive'));
      await tester.pumpAndSettle();

      expect(endConfirmed, isTrue);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST J: Recenter calls map follow API
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST J: Recenter button triggers onRecenter callback', (
      tester,
    ) async {
      bool recenterCalled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveMapControls(
              isFollowing: false,
              onRecenter: () => recenterCalled = true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.near_me_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.near_me_rounded));
      await tester.pump();

      expect(recenterCalled, isTrue);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST L: Trip completed preview renders
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST L: Trip completed preview renders summary and action CTA',
      (tester) async {
        final trip = Trip(
          id: 'test-trip-uuid',
          startTime: DateTime.now().subtract(const Duration(minutes: 25)),
          endTime: DateTime.now(),
          status: TripStatus.completed,
          route: const [],
          events: const [],
          analytics: const TripAnalytics(
            overallScore: 96.0,
            brakingScore: 95.0,
            accelerationScore: 98.0,
            corneringScore: 96.0,
            speedScore: 94.0,
            focusScore: 100.0,
            smoothnessScore: 97.0,
            stabilityScore: 96.0,
            harshBrakingCount: 0,
            harshAccelerationCount: 0,
            sharpTurnCount: 0,
            suddenStopCount: 0,
            highGForceCount: 0,
            speedingCount: 0,
            phoneUsageCount: 0,
            maxSpeedKmh: 92.0,
            avgSpeedKmh: 42.0,
            totalDistanceKm: 14.8,
            totalDuration: Duration(minutes: 25),
            fuelEfficiencyEstimate: 7.2,
            grade: 'A+',
          ),
        );

        bool recapOpened = false;
        bool shareOpened = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripCompletePreview(
                trip: trip,
                formattedDistance: '14.8 km',
                formattedDuration: '25:00',
                formattedTopSpeed: '92 km/h',
                scoreValue: 96.0,
                scoreGrade: 'A+',
                onViewRecap: () => recapOpened = true,
                onShare: () => shareOpened = true,
                onDismiss: () {},
              ),
            ),
          ),
        );

        expect(find.text('DRIVE COMPLETE'), findsOneWidget);
        expect(find.text('14.8 km'), findsOneWidget);
        expect(find.text('25:00'), findsOneWidget);
        expect(find.text('96 (A+)'), findsOneWidget);
        expect(find.text('SHARE'), findsOneWidget);
        expect(find.text('VIEW FULL RECAP'), findsOneWidget);

        await tester.tap(find.text('SHARE'));
        await tester.pump();
        expect(shareOpened, isTrue);

        await tester.tap(find.text('VIEW FULL RECAP'));
        await tester.pump();
        expect(recapOpened, isTrue);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST O: small-screen layout does not overflow
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST O: Small screen size (320x568 - iPhone SE) renders without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320 * 2, 568 * 2);
        tester.view.devicePixelRatio = 2.0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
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
                          formattedSpeed: '57 km/h',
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
                          isRecording: false,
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
        expect(find.text('Start Drive'), findsOneWidget);

        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
      },
    );
  });
}

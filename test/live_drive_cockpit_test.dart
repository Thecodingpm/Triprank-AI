import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/drive_status_pill.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/end_drive_control.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/g_force_indicator.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/gps_quality_indicator.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/live_map_controls.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/live_speed_display.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/trip_complete_preview.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/components/trip_telemetry_bar.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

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

      expect(find.text('START DRIVE'), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);

      await tester.tap(find.text('START DRIVE'));
      await tester.pump();
      expect(started, isTrue);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST B: Active state renders speed
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST B: Active state renders live speed prominently', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LiveSpeedDisplay(
              speedKmh: 72.4,
              formattedSpeed: '72',
              speedUnitLabel: 'km/h',
              isRecording: true,
            ),
          ),
        ),
      );

      expect(find.text('72'), findsOneWidget);
      expect(find.text('KM/H'), findsOneWidget);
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
        expect(find.text('42 km/h'), findsOneWidget);
        expect(find.text('DISTANCE'), findsOneWidget);
        expect(find.text('DURATION'), findsOneWidget);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST D: Temporary stop state renders
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST D: Temporary stop state renders STOPPED TEMPORARILY badge',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DriveStatusPill(
                recordingState: RecordingState.paused,
                isTemporaryStop: true,
              ),
            ),
          ),
        );

        expect(find.text('STOPPED TEMPORARILY'), findsOneWidget);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST E: GPS weak state renders
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST E: GPS weak state renders Weak GPS indicator', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GpsQualityIndicator(
              accuracyMeters: 25.0, // > 15m and <= 35m
              hasGpsFix: true,
            ),
          ),
        ),
      );

      expect(find.text('Weak GPS'), findsOneWidget);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST F: Map failure still shows telemetry
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST F: Map failure still leaves speed and telemetry bar fully visible',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Stack(
                children: [
                  // Simulating blank/failed map canvas
                  Container(color: Colors.black),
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

        expect(find.text('END TRIP'), findsOneWidget);
        await tester.tap(find.text('END TRIP'));
        await tester.pumpAndSettle();

        expect(find.text('Finish Drive?'), findsOneWidget);
        expect(find.text('END & SAVE DRIVE'), findsOneWidget);
        expect(find.text('RESUME DRIVE'), findsOneWidget);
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

      await tester.tap(find.text('END TRIP'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('END & SAVE DRIVE'));
      await tester.pumpAndSettle();

      expect(endConfirmed, isTrue);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST I: Auto-detected indicator only appears for auto trips
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST I: Auto-detected indicator appears only when isAutoDetected is true',
      (tester) async {
        // Manual drive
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
        expect(find.text('ACTIVE DRIVE'), findsOneWidget);
        expect(find.text('AUTO DRIVE'), findsNothing);

        // Auto-detected drive
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DriveStatusPill(
                recordingState: RecordingState.recording,
                isAutoDetected: true,
              ),
            ),
          ),
        );
        expect(find.text('AUTO DRIVE'), findsOneWidget);
      },
    );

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
    // TEST K: Sensor quality degraded does not crash
    // ═════════════════════════════════════════════════════════════
    testWidgets(
      'TEST K: Degraded sensor calibration displays CALIBRATING without crashing',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: GForceIndicator(
                longitudinalG: 0.0,
                lateralG: 0.0,
                calibrationState: CalibrationState.calibrating,
              ),
            ),
          ),
        );

        expect(find.text('CALIBRATING'), findsOneWidget);
        expect(find.text('G-FORCE'), findsOneWidget);
      },
    );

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
                onDismiss: () {},
              ),
            ),
          ),
        );

        expect(find.text('DRIVE COMPLETE'), findsOneWidget);
        expect(find.text('14.8 km'), findsOneWidget);
        expect(find.text('25:00'), findsOneWidget);
        expect(find.text('96 (A+)'), findsOneWidget);
        expect(find.text('VIEW FULL RECAP'), findsOneWidget);

        await tester.tap(find.text('VIEW FULL RECAP'));
        await tester.pump();
        expect(recapOpened, isTrue);
      },
    );

    // ═════════════════════════════════════════════════════════════
    // TEST M: mph preference renders mph
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST M: mph unit preference formats speed as mph', (
      tester,
    ) async {
      const unit = UnitState(system: UnitSystem.imperial);
      final speedMph = unit
          .speed(100.0)
          .round()
          .toString(); // 100 km/h ≈ 62 mph

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveSpeedDisplay(
              speedKmh: 100.0,
              formattedSpeed: speedMph,
              speedUnitLabel: unit.speedLabel,
            ),
          ),
        ),
      );

      expect(find.text('62'), findsOneWidget);
      expect(find.text('MPH'), findsOneWidget);
    });

    // ═════════════════════════════════════════════════════════════
    // TEST N: km/h preference renders km/h
    // ═════════════════════════════════════════════════════════════
    testWidgets('TEST N: km/h unit preference formats speed as km/h', (
      tester,
    ) async {
      const unit = UnitState(system: UnitSystem.metric);
      final speedKmh = unit.speed(100.0).round().toString();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LiveSpeedDisplay(
              speedKmh: 100.0,
              formattedSpeed: speedKmh,
              speedUnitLabel: unit.speedLabel,
            ),
          ),
        ),
      );

      expect(find.text('100'), findsOneWidget);
      expect(find.text('KM/H'), findsOneWidget);
    });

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
        expect(find.text('START DRIVE'), findsOneWidget);
        expect(find.text('65'), findsOneWidget);

        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
      },
    );
  });
}

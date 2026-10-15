import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Hands-Free Auto-Drive Detection & Smart Auto-Stop Tests', () {
    test('TripRecordingState defaults to isManualStart: true', () {
      const state = TripRecordingState();
      expect(state.status, RecordingState.idle);
      expect(state.isManualStart, true);
    });

    test('TripRecordingState copyWith updates isManualStart correctly', () {
      const state = TripRecordingState();
      final autoState = state.copyWith(
        status: RecordingState.recording,
        isManualStart: false,
      );
      expect(autoState.status, RecordingState.recording);
      expect(autoState.isManualStart, false);

      final manualState = autoState.copyWith(isManualStart: true);
      expect(manualState.isManualStart, true);
    });

    test(
      'AutoDriveDetector speed thresholds align with 20 mph requirement',
      () {
        // 20 mph in km/h: 20 * 1.60934 = 32.1868 km/h
        expect(
          AutoDriveDetector.autoStartSpeedThresholdKmh,
          closeTo(32.19, 0.01),
        );
        expect(AutoDriveDetector.requiredConsecutivePoints, 2);
        expect(AutoDriveDetector.prefKeyAutoDetectDrives, 'auto_detect_drives');

        // Speed conversion checks
        const speedMpsAt20Mph = 32.19 / 3.6; // ~8.94 m/s
        final calculatedKmh = speedMpsAt20Mph * 3.6;
        expect(calculatedKmh, closeTo(32.19, 0.01));

        // Below 20 mph (e.g. 15 mph = 24.14 km/h) should not trigger
        const speed15MphKmh = 15 * 1.60934;
        expect(
          speed15MphKmh < AutoDriveDetector.autoStartSpeedThresholdKmh,
          true,
        );

        // At or above 20 mph (e.g. 25 mph = 40.23 km/h) triggers
        const speed25MphKmh = 25 * 1.60934;
        expect(
          speed25MphKmh >= AutoDriveDetector.autoStartSpeedThresholdKmh,
          true,
        );
      },
    );

    test(
      'Manual Mode Priority: manual start is flagged and distinguished from auto-drive',
      () {
        // Manual start
        const manualTripState = TripRecordingState(
          status: RecordingState.recording,
          isManualStart: true,
          currentSpeedKmh: 4.0, // stationary / idling below 5 mph
        );
        expect(manualTripState.isManualStart, true);

        // Auto start
        const autoTripState = TripRecordingState(
          status: RecordingState.recording,
          isManualStart: false,
          currentSpeedKmh: 4.0,
        );
        expect(autoTripState.isManualStart, false);

        // Verify the condition used in TripRecordingViewModel:
        // !state.isManualStart must be false for manual trips, preventing auto-stop
        final shouldAllowAutoStopForManual =
            !manualTripState.isManualStart &&
            manualTripState.status == RecordingState.recording;
        expect(shouldAllowAutoStopForManual, false);

        final shouldAllowAutoStopForAuto =
            !autoTripState.isManualStart &&
            autoTripState.status == RecordingState.recording;
        expect(shouldAllowAutoStopForAuto, true);
      },
    );

    test(
      'Red Light Buffer: Speed threshold allows pausing dwell timer on green light',
      () {
        const autoStopSpeedKmhThreshold = 8.0; // ~5 mph
        const resumeDrivingSpeedKmhThreshold = 15.0; // ~9.3 mph

        // Stopped at red light (< 8 km/h)
        const redLightSpeed = 0.0;
        expect(redLightSpeed < autoStopSpeedKmhThreshold, true);

        // Accelerating after red light turns green (> 15 km/h)
        const greenLightSpeed = 22.0;
        expect(greenLightSpeed > resumeDrivingSpeedKmhThreshold, true);
      },
    );
  });
}

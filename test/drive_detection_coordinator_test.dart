import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';
import 'package:trip_pulse_ai/core/tracking/drive_detection_coordinator.dart';
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_detection_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_lifecycle_controller.dart';
import 'package:trip_pulse_ai/features/tracking/domain/auto_trip_state.dart';

class _FakeFsmController extends AutoTripLifecycleController {
  _FakeFsmController(Ref ref)
    : super(ref: ref, config: AutoTripDetectionConfig.defaults);

  final _fakeDecisions = StreamController<AutoTripDecision>.broadcast();

  @override
  Stream<AutoTripDecision> get decisions => _fakeDecisions.stream;

  @override
  void start(Stream<DriveActivityEvent> activityStream) {
    // No-op for coordinator unit tests.
  }

  void emitDecision(AutoTripDecision decision) {
    _fakeDecisions.add(decision);
  }

  @override
  Future<void> dispose() async {
    await _fakeDecisions.close();
    await super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel(
    'com.trippulse.triprank/activity_detection',
  );

  late List<String> recordedCalls;

  setUp(() {
    recordedCalls = <String>[];
    SharedPreferences.setMockInitialValues({
      AutoDriveDetector.prefKeyAutoDetectDrives: true,
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, (call) async {
          recordedCalls.add(call.method);
          if (call.method == 'requestActivityPermission') {
            return true;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(methodChannel, null);
  });

  test(
    'arms wake geofence immediately and re-arms after verification cancel or short trip discard',
    () async {
      late _FakeFsmController fakeFsm;
      final testProvider = Provider<DriveDetectionCoordinator>((ref) {
        fakeFsm = _FakeFsmController(ref);
        final coordinator = DriveDetectionCoordinator(
          ref,
          autoInit: false,
          fsmControllerOverride: fakeFsm,
        );
        ref.onDispose(coordinator.dispose);
        return coordinator;
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final coordinator = container.read(testProvider);
      await coordinator.evaluateWithFlags(
        nativeEnabled: true,
        fsmEnabled: true,
      );

      expect(coordinator.isNativeActive, isTrue);
      expect(coordinator.isFsmActive, isTrue);
      expect(
        recordedCalls.where((c) => c == 'plantWakeGeofence').length,
        equals(1),
      );

      // Verification timeout returns FSM to idle -> must re-arm geofence!
      fakeFsm.emitDecision(
        const AutoTripDecision(
          event: AutoTripLifecycleEvent.cancelGpsVerification,
          reason: AutoTripReason.verificationTimeout,
          fromState: AutoTripFsmState.probableDrive,
          toState: AutoTripFsmState.idle,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        recordedCalls.where((c) => c == 'plantWakeGeofence').length,
        equals(2),
      );

      // Short-trip discard returns FSM to idle -> must re-arm geofence again!
      fakeFsm.emitDecision(
        const AutoTripDecision(
          event: AutoTripLifecycleEvent.discardShortTrip,
          reason: AutoTripReason.shortTripFiltered,
          fromState: AutoTripFsmState.finishCandidate,
          toState: AutoTripFsmState.idle,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        recordedCalls.where((c) => c == 'plantWakeGeofence').length,
        equals(3),
      );
    },
  );

  test('stays inactive when user has not opted in to auto-detect', () async {
    SharedPreferences.setMockInitialValues({
      AutoDriveDetector.prefKeyAutoDetectDrives: false,
    });

    final testProvider = Provider<DriveDetectionCoordinator>((ref) {
      final coordinator = DriveDetectionCoordinator(ref, autoInit: false);
      ref.onDispose(coordinator.dispose);
      return coordinator;
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final coordinator = container.read(testProvider);
    await coordinator.evaluateWithFlags(nativeEnabled: true, fsmEnabled: true);

    expect(coordinator.isNativeActive, isFalse);
    expect(coordinator.isFsmActive, isFalse);
    expect(recordedCalls, isEmpty);
  });
}

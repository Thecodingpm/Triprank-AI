import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/location/social_location_source.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

const bool _internalDriveSimulator = bool.fromEnvironment(
  'TRIPRANK_INTERNAL_TOOLS',
  defaultValue: false,
);

bool developerDriveSimulatorAvailable({
  bool debugBuild = kDebugMode,
  bool internalBuild = _internalDriveSimulator,
}) => debugBuild || internalBuild;

class DeveloperDriveSimulationState {
  final bool isRunning;
  final int emittedPoints;
  final int totalPoints;

  const DeveloperDriveSimulationState({
    this.isRunning = false,
    this.emittedPoints = 0,
    this.totalPoints = 36,
  });

  double get progress => totalPoints == 0 ? 0 : emittedPoints / totalPoints;
}

class DeveloperDriveSimulator
    extends StateNotifier<DeveloperDriveSimulationState> {
  DeveloperDriveSimulator(this._ref)
    : super(const DeveloperDriveSimulationState());

  final Ref _ref;
  Timer? _timer;
  static const _totalPoints = 36;

  Future<void> start() async {
    if (!developerDriveSimulatorAvailable() || state.isRunning) return;
    final recorder = _ref.read(tripRecordingProvider.notifier);
    final recording = _ref.read(tripRecordingProvider);
    if (recording.status != RecordingState.idle) {
      throw StateError('Finish the current trip before starting a simulation.');
    }

    final mock = _ref.read(developerMockLocationProvider);
    final startLatitude = mock.latitude;
    final startLongitude = mock.longitude;

    await recorder.startTrip(
      isManual: true,
      startSource: 'developer_simulation',
      developerSimulation: true,
    );
    if (_ref.read(tripRecordingProvider).status != RecordingState.recording) {
      throw StateError('The simulated drive could not be started.');
    }

    state = const DeveloperDriveSimulationState(
      isRunning: true,
      emittedPoints: 0,
      totalPoints: _totalPoints,
    );
    _emitPoint(0, startLatitude, startLongitude);
    var index = 1;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (_ref.read(tripRecordingProvider).status != RecordingState.recording) {
        timer.cancel();
        state = const DeveloperDriveSimulationState();
        return;
      }
      _emitPoint(index, startLatitude, startLongitude);
      index++;
      if (index >= _totalPoints) {
        timer.cancel();
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await recorder.stopTrip();
        state = const DeveloperDriveSimulationState();
      }
    });
  }

  void _emitPoint(int index, double startLat, double startLng) {
    // A gentle two-turn urban route of roughly 400 metres.
    final eastMeters = index <= 12
        ? index * 11.0
        : index <= 24
        ? 132.0 + (index - 12) * 7.0
        : 216.0 + (index - 24) * 4.0;
    final northMeters = index <= 12
        ? index * 2.0
        : index <= 24
        ? 24.0 + (index - 12) * 8.0
        : 120.0 + (index - 24) * 10.0;
    final latitude = startLat + northMeters / 111320.0;
    final longitude =
        startLng +
        eastMeters /
            (111320.0 * math.cos(startLat * math.pi / 180).abs().clamp(0.2, 1));
    final heading = index <= 12
        ? 79.7
        : index <= 24
        ? 41.2
        : 21.8;
    _ref
        .read(tripRecordingProvider.notifier)
        .injectDeveloperGpsPoint(
          GpsPoint(
            latitude: latitude,
            longitude: longitude,
            altitude: 0,
            speed: 11,
            heading: heading,
            accuracy: 3,
            timestamp: DateTime.now(),
          ),
        );
    state = DeveloperDriveSimulationState(
      isRunning: true,
      emittedPoints: index + 1,
      totalPoints: _totalPoints,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final developerDriveSimulatorProvider =
    StateNotifierProvider<
      DeveloperDriveSimulator,
      DeveloperDriveSimulationState
    >((ref) => DeveloperDriveSimulator(ref));

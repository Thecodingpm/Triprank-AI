import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

class SpeedometerState {
  final double currentSpeedKmh;
  final double maxSpeedKmh;
  final double averageSpeedKmh;
  final double heading;
  final double altitude;
  final List<double> speedHistory; // last 60 readings

  const SpeedometerState({
    this.currentSpeedKmh = 0,
    this.maxSpeedKmh = 0,
    this.averageSpeedKmh = 0,
    this.heading = 0,
    this.altitude = 0,
    this.speedHistory = const [],
  });

  SpeedometerState copyWith({
    double? currentSpeedKmh,
    double? maxSpeedKmh,
    double? averageSpeedKmh,
    double? heading,
    double? altitude,
    List<double>? speedHistory,
  }) {
    return SpeedometerState(
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      maxSpeedKmh: maxSpeedKmh ?? this.maxSpeedKmh,
      averageSpeedKmh: averageSpeedKmh ?? this.averageSpeedKmh,
      heading: heading ?? this.heading,
      altitude: altitude ?? this.altitude,
      speedHistory: speedHistory ?? this.speedHistory,
    );
  }
}

class SpeedometerViewModel extends StateNotifier<SpeedometerState> {
  final Ref _ref;
  StreamSubscription? _gpsSubscription;
  double _totalSpeed = 0;
  int _speedCount = 0;

  SpeedometerViewModel(this._ref) : super(const SpeedometerState()) {
    _listenToGps();
  }

  void _listenToGps() {
    final gpsService = _ref.read(gpsServiceProvider);
    _gpsSubscription = gpsService.pointStream.listen((point) {
      // Only count moving speed towards driving average (prevents red lights dragging average to 0)
      if (point.speedKmh > 3.0) {
        _speedCount++;
        _totalSpeed += point.speedKmh;
      }

      final history = [...state.speedHistory, point.speedKmh];
      if (history.length > 60) history.removeAt(0);

      // Glitch protection: only accept maxSpeed if GPS accuracy is solid (<= 25m) and <= 250 km/h
      final isValidMax =
          point.accuracy <= 25.0 &&
          point.speedKmh > state.maxSpeedKmh &&
          point.speedKmh <= 250.0;

      state = state.copyWith(
        currentSpeedKmh: point.speedKmh,
        maxSpeedKmh: isValidMax ? point.speedKmh : state.maxSpeedKmh,
        averageSpeedKmh: _speedCount > 0 ? _totalSpeed / _speedCount : 0.0,
        heading: point.heading,
        altitude: point.altitude,
        speedHistory: history,
      );
    });
  }

  void reset() {
    _totalSpeed = 0;
    _speedCount = 0;
    state = const SpeedometerState();
  }

  @override
  void dispose() {
    _gpsSubscription?.cancel();
    super.dispose();
  }
}

final speedometerProvider =
    StateNotifierProvider<SpeedometerViewModel, SpeedometerState>((ref) {
      return SpeedometerViewModel(ref);
    });

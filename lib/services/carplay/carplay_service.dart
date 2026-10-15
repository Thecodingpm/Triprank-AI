import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

/// Bridges Flutter trip data ↔ native CarPlay templates via MethodChannel.
class CarPlayService {
  static const _channel = MethodChannel('com.trippulse.carplay');

  bool _isConnected = false;
  bool get isConnected => _isConnected;

  final Ref _ref;
  Timer? _updateTimer;

  CarPlayService(this._ref) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  /// Handle calls FROM native CarPlay → Flutter.
  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onCarPlayConnected':
        _isConnected = true;
        _startPushingUpdates();
        debugPrint('[CarPlay] Connected');
      case 'onCarPlayDisconnected':
        _isConnected = false;
        _stopPushingUpdates();
        debugPrint('[CarPlay] Disconnected');
      case 'onStartTrip':
        _ref.read(tripRecordingProvider.notifier).startTrip();
        debugPrint('[CarPlay] Start trip requested');
      case 'onStopTrip':
        _ref.read(tripRecordingProvider.notifier).stopTrip();
        debugPrint('[CarPlay] Stop trip requested');
    }
  }

  /// Push trip state to native CarPlay every second while connected.
  void _startPushingUpdates() {
    _pushCurrentState();
    _updateTimer?.cancel();
    _updateTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _pushCurrentState();
    });
  }

  void _stopPushingUpdates() {
    _updateTimer?.cancel();
    _updateTimer = null;
  }

  void _pushCurrentState() {
    if (!_isConnected) return;

    final recording = _ref.read(tripRecordingProvider);
    final isActive = recording.status == RecordingState.recording;
    final isPaused = recording.status == RecordingState.paused;

    String status;
    if (isActive) {
      status = 'ACTIVE';
    } else if (isPaused) {
      status = 'PAUSED';
    } else {
      status = 'IDLE';
    }

    final elapsed = recording.elapsed;
    final h = elapsed.inHours;
    final m = elapsed.inMinutes % 60;
    final s = elapsed.inSeconds % 60;
    final duration = h > 0
        ? '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}'
        : '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';

    try {
      _channel.invokeMethod('updateTripData', {
        'speed': recording.currentSpeedKmh.toStringAsFixed(0),
        'distance': recording.totalDistanceKm.toStringAsFixed(1),
        'duration': duration,
        'status': status,
      });
    } catch (_) {}
  }

  void dispose() {
    _stopPushingUpdates();
  }
}

final carPlayServiceProvider = Provider<CarPlayService>((ref) {
  final service = CarPlayService(ref);
  ref.onDispose(() => service.dispose());
  return service;
});

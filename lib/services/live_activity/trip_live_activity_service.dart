import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Availability status for iOS ActivityKit Live Activities.
class LiveActivityAvailability {
  final bool supported;
  final bool enabled;

  const LiveActivityAvailability({
    required this.supported,
    required this.enabled,
  });

  static const unsupported = LiveActivityAvailability(
    supported: false,
    enabled: false,
  );

  bool get canStart => supported && enabled;
}

/// Isolated Flutter <-> iOS ActivityKit bridge for in-progress trip Live Activities.
class TripLiveActivityService {
  TripLiveActivityService._()
    : _channel = const MethodChannel('triprank/live_activity');

  @visibleForTesting
  TripLiveActivityService.withChannel(this._channel, {bool? forceIosPlatform})
    : _forceIosPlatform = forceIosPlatform;

  static final TripLiveActivityService instance = TripLiveActivityService._();

  static const double _kmToMiles = 0.621371;

  final MethodChannel _channel;
  bool? _forceIosPlatform;
  bool _hasActiveActivity = false;

  bool get _isSupportedPlatform {
    if (_forceIosPlatform != null) return _forceIosPlatform!;
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// Checks whether this device supports Live Activities (iOS 16.1+) and
  /// whether the user currently allows them in iOS Settings.
  Future<LiveActivityAvailability> checkAvailability() async {
    if (!_isSupportedPlatform) return LiveActivityAvailability.unsupported;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'isSupported',
      );
      if (raw == null) return LiveActivityAvailability.unsupported;
      return LiveActivityAvailability(
        supported: raw['supported'] == true,
        enabled: raw['enabled'] == true,
      );
    } on MissingPluginException {
      return LiveActivityAvailability.unsupported;
    } on PlatformException {
      return LiveActivityAvailability.unsupported;
    } catch (_) {
      return LiveActivityAvailability.unsupported;
    }
  }

  /// Queries/requests Live Activity authorization state safely without throwing
  /// on unsupported OS versions or denied permissions.
  Future<LiveActivityAvailability> requestPermission() async {
    if (!_isSupportedPlatform) return LiveActivityAvailability.unsupported;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'requestPermission',
      );
      if (raw == null) return LiveActivityAvailability.unsupported;
      return LiveActivityAvailability(
        supported: raw['supported'] == true,
        enabled: raw['enabled'] == true,
      );
    } on MissingPluginException {
      return LiveActivityAvailability.unsupported;
    } on PlatformException {
      return LiveActivityAvailability.unsupported;
    } catch (_) {
      return LiveActivityAvailability.unsupported;
    }
  }

  /// Starts a Live Activity for an active driving trip.
  Future<bool> startTrip({
    required String tripId,
    required DateTime startTime,
    double speedKmh = 0,
    double distanceKm = 0,
    Duration elapsed = Duration.zero,
    bool isImperial = false,
  }) async {
    if (!_isSupportedPlatform) return false;
    final permission = await requestPermission();
    if (!permission.canStart) {
      _hasActiveActivity = false;
      return false;
    }

    try {
      final response = await _channel
          .invokeMapMethod<String, dynamic>('startActivity', <String, dynamic>{
            'tripId': tripId,
            'startTimeMs': startTime.millisecondsSinceEpoch,
            ..._payloadForMetrics(
              speedKmh: speedKmh,
              distanceKm: distanceKm,
              elapsed: elapsed,
              isPaused: false,
              isImperial: isImperial,
            ),
          });
      _hasActiveActivity = response?['started'] == true;
      return _hasActiveActivity;
    } on MissingPluginException {
      _hasActiveActivity = false;
      return false;
    } on PlatformException {
      _hasActiveActivity = false;
      return false;
    } catch (_) {
      _hasActiveActivity = false;
      return false;
    }
  }

  /// Pushes updated live trip stats to the active Dynamic Island / Lock Screen.
  Future<void> updateTrip({
    required double speedKmh,
    required double distanceKm,
    required Duration elapsed,
    bool isPaused = false,
    bool isImperial = false,
  }) async {
    if (!_isSupportedPlatform || !_hasActiveActivity) return;
    try {
      await _channel.invokeMethod<bool>(
        'updateActivity',
        _payloadForMetrics(
          speedKmh: speedKmh,
          distanceKm: distanceKm,
          elapsed: elapsed,
          isPaused: isPaused,
          isImperial: isImperial,
        ),
      );
    } on MissingPluginException {
      _hasActiveActivity = false;
    } on PlatformException {
      // Non-fatal: next update or endTrip will resync cleanly.
    } catch (_) {}
  }

  /// Ends any running trip Live Activity cleanly.
  Future<void> endTrip() async {
    final wasActive = _hasActiveActivity;
    _hasActiveActivity = false;
    if (!_isSupportedPlatform || !wasActive) return;
    try {
      await _channel.invokeMethod<bool>('endActivity');
    } on MissingPluginException {
      // Ignore in test/headless environments.
    } on PlatformException {
      // Ignore native dismissal races cleanly.
    } catch (_) {}
  }

  Map<String, dynamic> _payloadForMetrics({
    required double speedKmh,
    required double distanceKm,
    required Duration elapsed,
    required bool isPaused,
    required bool isImperial,
  }) {
    final factor = isImperial ? _kmToMiles : 1.0;
    return <String, dynamic>{
      'speed': (speedKmh * factor).clamp(0.0, 999.0),
      'distance': (distanceKm * factor).clamp(0.0, 99999.0),
      'elapsedSeconds': elapsed.inSeconds < 0 ? 0 : elapsed.inSeconds,
      'speedUnit': isImperial ? 'mph' : 'km/h',
      'distanceUnit': isImperial ? 'mi' : 'km',
      'isPaused': isPaused,
    };
  }
}

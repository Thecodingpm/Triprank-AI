import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';

/// Service that automatically detects when the user begins driving (> 20 mph / ~32 km/h)
/// and initiates hands-free trip recording in the background.
class AutoDriveDetector {
  final Ref _ref;
  StreamSubscription<Position>? _passiveGpsSubscription;
  ProviderSubscription<TripRecordingState>? _tripStateSub;
  bool _isEnabled = false;
  int _consecutiveDrivePoints = 0;

  static const String prefKeyAutoDetectDrives = 'auto_detect_drives';

  /// 20 mph in km/h (20 * 1.60934 = 32.19 km/h)
  static const double autoStartSpeedThresholdKmh = 32.19;

  /// Require 2 consecutive GPS readings above threshold (~5-10s) to prevent false positives
  static const int requiredConsecutivePoints = 2;

  AutoDriveDetector(this._ref) {
    _init();
  }

  bool get isEnabled => _isEnabled;

  Future<void> _init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Automatic background collection must be explicitly enabled by the
      // user after the prominent disclosure and OS permission flow.
      _isEnabled = prefs.getBool(prefKeyAutoDetectDrives) ?? false;

      // Listen to trip recording state so we only monitor speed when idle.
      // Store the subscription so we can cancel it in dispose().
      _tripStateSub = _ref.listen<TripRecordingState>(
        tripRecordingProvider,
        (previous, next) {
          if (next.status == RecordingState.idle && _isEnabled) {
            _startPassiveMonitoring();
          } else {
            _stopPassiveMonitoring();
          }
        },
      );

      final currentStatus = _ref.read(tripRecordingProvider).status;
      if (currentStatus == RecordingState.idle && _isEnabled) {
        _startPassiveMonitoring();
      }
    } catch (e) {
      debugPrint('[AutoDriveDetector] Init error: $e');
    }
  }

  /// Stops passive GPS monitoring without touching the persisted
  /// [prefKeyAutoDetectDrives] preference — used when the native tier takes
  /// over detection. [setEnabled] persists, which would otherwise silently
  /// clear the user's own opt-in flag the moment native activates, leaving
  /// auto-detect permanently off from the next cold start onward.
  void stopForNativeHandoff() {
    _isEnabled = false;
    _stopPassiveMonitoring();
  }

  Future<void> setEnabled(bool enabled) async {
    _isEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefKeyAutoDetectDrives, enabled);

    final currentStatus = _ref.read(tripRecordingProvider).status;
    if (_isEnabled && currentStatus == RecordingState.idle) {
      _startPassiveMonitoring();
    } else {
      _stopPassiveMonitoring();
    }
  }

  Future<void> _startPassiveMonitoring() async {
    if (_passiveGpsSubscription != null) return;

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      final hasPerm = await Geolocator.checkPermission();
      if (hasPerm != LocationPermission.whileInUse &&
          hasPerm != LocationPermission.always) {
        return;
      }

      // Low power / standard location settings for passive speed detection.
      // iOS: without these, CLLocationManager silently stops delivering
      // updates once the app is backgrounded (screen off or app closed),
      // which is the plain LocationSettings default — matching the
      // "only detects driving while the screen is on" complaint.
      // Android: without a foreground service notification + wake lock,
      // modern Android (13+) suspends background location streams shortly
      // after the screen turns off.
      final LocationSettings locationSettings;
      if (Platform.isIOS) {
        locationSettings = AppleSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
          activityType: ActivityType.automotiveNavigation,
          pauseLocationUpdatesAutomatically: false,
          allowBackgroundLocationUpdates: true,
        );
      } else if (Platform.isAndroid) {
        locationSettings = AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
          forceLocationManager: false,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'TripRank — Drive Detection Active',
            notificationText: 'Monitoring for automatic trip recording.',
            enableWakeLock: true,
          ),
        );
      } else {
        locationSettings = const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 15,
        );
      }

      _consecutiveDrivePoints = 0;

      _passiveGpsSubscription =
          Geolocator.getPositionStream(
            locationSettings: locationSettings,
          ).listen(
            _onPassivePositionUpdate,
            onError: (e) {
              debugPrint(
                '[AutoDriveDetector] Passive GPS paused (location unavailable or permission not granted): $e',
              );
              _stopPassiveMonitoring();
            },
          );
    } catch (e) {
      debugPrint(
        '[AutoDriveDetector] Failed to start passive GPS monitoring: $e',
      );
      _stopPassiveMonitoring();
    }
  }

  void _onPassivePositionUpdate(Position position) {
    // Only detect if no trip is currently recording
    final status = _ref.read(tripRecordingProvider).status;
    if (status != RecordingState.idle || !_isEnabled) {
      _stopPassiveMonitoring();
      return;
    }

    // Position speed is in m/s; convert to km/h (1 m/s = 3.6 km/h)
    final speedKmh = position.speed * 3.6;

    if (speedKmh >= autoStartSpeedThresholdKmh) {
      _consecutiveDrivePoints++;
      debugPrint(
        '[AutoDriveDetector] Detected driving speed: ${speedKmh.toStringAsFixed(1)} km/h '
        '($_consecutiveDrivePoints/$requiredConsecutivePoints)',
      );

      if (_consecutiveDrivePoints >= requiredConsecutivePoints) {
        _consecutiveDrivePoints = 0;
        _triggerAutoDriveStart(speedKmh);
      }
    } else {
      _consecutiveDrivePoints = 0;
    }
  }

  void _triggerAutoDriveStart(double speedKmh) {
    _stopPassiveMonitoring();

    final speedMph = speedKmh / 1.60934;
    debugPrint(
      '[AutoDriveDetector] >>> AUTO-STARTING TRIP! Speed: ${speedMph.toStringAsFixed(1)} mph',
    );

    // 1. Start trip hands-free (isManual: false activates 3-minute dwell parking auto-stop)
    _ref.read(tripRecordingProvider.notifier).startTrip(isManual: false);

    // 2. Notify the driver on the phone.
    _ref
        .read(notificationServiceProvider)
        .showAutoDriveStarted(speedMph: speedMph);
  }

  void _stopPassiveMonitoring() {
    _passiveGpsSubscription?.cancel();
    _passiveGpsSubscription = null;
    _consecutiveDrivePoints = 0;
  }

  void dispose() {
    _tripStateSub?.close();
    _stopPassiveMonitoring();
  }
}

final autoDriveDetectorProvider = Provider<AutoDriveDetector>((ref) {
  final detector = AutoDriveDetector(ref);
  ref.onDispose(() => detector.dispose());
  return detector;
});

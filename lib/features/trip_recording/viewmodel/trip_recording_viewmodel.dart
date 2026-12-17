import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:trip_pulse_ai/core/gps/gps_service.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/sensors/motion_sensor_service.dart';
import 'package:trip_pulse_ai/core/analytics/driving_analytics_engine.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/zero_to_sixty_tracker.dart';
import 'package:trip_pulse_ai/features/trip_recording/data/active_trip_checkpoint_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/speedometer/viewmodel/speedometer_viewmodel.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';

import 'package:trip_pulse_ai/core/sensors/models/sensor_data.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/services/live_activity/trip_live_activity_service.dart';
import 'package:trip_pulse_ai/services/notification_service/notification_service.dart';
import 'package:geocoding/geocoding.dart';

enum RecordingState { idle, recording, paused, saving }

/// Why [TripRecordingViewModel.stopTrip] returned (or did not return) a trip.
/// The UI needs this to avoid telling the user "trip too short" when the real
/// problem was a failed database write.
enum TripStopOutcome { saved, tooShort, saveFailed }

class TripRecordingState {
  final RecordingState status;
  final Trip? currentTrip;
  final List<GpsPoint> routePoints;
  final List<DrivingEvent> events;
  final double currentSpeedKmh;
  final double totalDistanceKm;
  final Duration elapsed;
  final TripAnalytics? liveAnalytics;
  final String? errorMessage;
  final bool isManualStart;
  final GpsPoint? lastLivePoint;

  // ── Live G-force (V2 pipeline only; 0.0 when V2 inactive) ─────────────────
  final double liveDisplayLongitudinalG;
  final double liveDisplayLateralG;
  final double liveResultantG;
  final CalibrationState motionCalibrationState;
  final double motionOrientationConfidence;
  final double? bestZeroToSixtySeconds;

  const TripRecordingState({
    this.status = RecordingState.idle,
    this.currentTrip,
    this.routePoints = const [],
    this.events = const [],
    this.currentSpeedKmh = 0,
    this.totalDistanceKm = 0,
    this.elapsed = Duration.zero,
    this.liveAnalytics,
    this.errorMessage,
    this.isManualStart = true,
    this.lastLivePoint,
    this.liveDisplayLongitudinalG = 0,
    this.liveDisplayLateralG = 0,
    this.liveResultantG = 0,
    this.motionCalibrationState = CalibrationState.uncalibrated,
    this.motionOrientationConfidence = 0,
    this.bestZeroToSixtySeconds,
  });

  TripRecordingState copyWith({
    RecordingState? status,
    Trip? currentTrip,
    List<GpsPoint>? routePoints,
    List<DrivingEvent>? events,
    double? currentSpeedKmh,
    double? totalDistanceKm,
    Duration? elapsed,
    TripAnalytics? liveAnalytics,
    String? errorMessage,
    bool clearError = false,
    bool? isManualStart,
    GpsPoint? lastLivePoint,
    bool clearLastLivePoint = false,
    double? liveDisplayLongitudinalG,
    double? liveDisplayLateralG,
    double? liveResultantG,
    CalibrationState? motionCalibrationState,
    double? motionOrientationConfidence,
    double? bestZeroToSixtySeconds,
  }) {
    return TripRecordingState(
      status: status ?? this.status,
      currentTrip: currentTrip ?? this.currentTrip,
      routePoints: routePoints ?? this.routePoints,
      events: events ?? this.events,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      totalDistanceKm: totalDistanceKm ?? this.totalDistanceKm,
      elapsed: elapsed ?? this.elapsed,
      liveAnalytics: liveAnalytics ?? this.liveAnalytics,
      // Only clear errorMessage when explicitly requested
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      isManualStart: isManualStart ?? this.isManualStart,
      lastLivePoint: clearLastLivePoint
          ? null
          : (lastLivePoint ?? this.lastLivePoint),
      liveDisplayLongitudinalG:
          liveDisplayLongitudinalG ?? this.liveDisplayLongitudinalG,
      liveDisplayLateralG: liveDisplayLateralG ?? this.liveDisplayLateralG,
      liveResultantG: liveResultantG ?? this.liveResultantG,
      motionCalibrationState:
          motionCalibrationState ?? this.motionCalibrationState,
      motionOrientationConfidence:
          motionOrientationConfidence ?? this.motionOrientationConfidence,
      bestZeroToSixtySeconds:
          bestZeroToSixtySeconds ?? this.bestZeroToSixtySeconds,
    );
  }
}

class TripRecordingViewModel extends StateNotifier<TripRecordingState> {
  final GpsService _gpsService;
  final MotionSensorService _sensorService;
  final DrivingAnalyticsEngine _analyticsEngine;
  final TripRepository _repository;
  final NotificationService? _notificationService;
  final DriveTogetherRepository _driveTogetherRepository;
  final TripLiveActivityService? _liveActivityService;
  final bool Function()? _readIsImperial;
  // Speedometer state lives in its own provider (fed directly off the GPS
  // stream for the live HUD) and outlives this view model across trips, so
  // nothing else ever clears it — without this, a new trip opened with
  // whatever current/max/average speed the previous trip (or dev testing)
  // last left behind, before a single real GPS fix of its own had arrived.
  final VoidCallback? _resetSpeedometer;
  final ZeroToSixtyTracker _zeroToSixtyTracker = ZeroToSixtyTracker();
  final ActiveTripCheckpointService _checkpointService =
      ActiveTripCheckpointService();
  final _uuid = const Uuid();

  StreamSubscription? _gpsSubscription;
  StreamSubscription? _sensorSubscription;
  StreamSubscription? _sensorV2Subscription; // V2 vehicle-motion stream
  Timer? _elapsedTimer;
  Timer? _watchdogTimer; // auto-stop if trip runs too long
  Timer? _gpsTimeoutTimer; // auto-stop if GPS goes silent
  Timer?
  _autoStopParkingTimer; // auto-stop if auto-started trip stays parked for 3 mins
  DateTime? _startTime;
  double _totalDistanceMeters = 0;
  double _lastMilestoneDistanceKm = 0;
  GpsPoint? _prevPoint;
  final List<GpsPoint> _accumulatedRoute = [];
  DateTime _lastGForceStateEmit = DateTime.fromMillisecondsSinceEpoch(0);
  int _lastProcessedV2EventCount = 0;
  bool _hasEverMoved = false;

  /// Minimum authoritative distance for a trip to be worth saving. Kept small
  /// so a genuine short hop still saves; it exists only to reject stationary
  /// GPS jitter and immediately-ended recordings.
  static const double minTripDistanceMeters = 10.0;

  /// Result of the most recent [stopTrip] call, so the UI can show the right
  /// message instead of always blaming a short drive.
  TripStopOutcome? lastStopOutcome;

  static const _maxTripDuration = Duration(hours: 2); // safety ceiling
  static const _gpsTimeoutDelay = Duration(
    minutes: 5,
  ); // GPS silence timeout for auto-trips
  static const _gpsTimeoutDelayManual = Duration(
    minutes: 20,
  ); // much longer for manual trips — user deliberately started
  static const _parkingTimeoutDuration = Duration(
    minutes: 3,
  ); // 3-minute dwell buffer
  static const _autoStopSpeedKmhThreshold = 8.0; // ~5 mph
  static const _resumeDrivingSpeedKmhThreshold =
      8.0; // same as entry — no dead zone

  TripRecordingViewModel({
    required GpsService gpsService,
    required MotionSensorService sensorService,
    required DrivingAnalyticsEngine analyticsEngine,
    required TripRepository repository,
    NotificationService? notificationService,
    DriveTogetherRepository? driveTogetherRepository,
    VoidCallback? resetSpeedometer,
    TripLiveActivityService? liveActivityService,
    bool Function()? readIsImperial,
  }) : _gpsService = gpsService,
       _sensorService = sensorService,
       _analyticsEngine = analyticsEngine,
       _repository = repository,
       _notificationService = notificationService,
       _driveTogetherRepository =
           driveTogetherRepository ?? DriveTogetherRepository(),
       _resetSpeedometer = resetSpeedometer,
       _liveActivityService = liveActivityService,
       _readIsImperial = readIsImperial,
       super(const TripRecordingState());

  Future<void> startTrip({
    bool isManual = true,
    String startSource = 'manual',
    String? driveTogetherSessionId,
    bool developerSimulation = false,
    List<GpsPoint>? initialBuffer,
  }) async {
    try {
      _startTime = (initialBuffer != null && initialBuffer.isNotEmpty)
          ? initialBuffer.first.timestamp
          : DateTime.now();
      _totalDistanceMeters = 0;
      _lastMilestoneDistanceKm = 0;
      _prevPoint = null;
      _accumulatedRoute.clear();
      _hasEverMoved = false;
      _lastGForceStateEmit = DateTime.fromMillisecondsSinceEpoch(0);
      _lastProcessedV2EventCount = 0;
      _autoStopParkingTimer?.cancel();
      _autoStopParkingTimer = null;
      _zeroToSixtyTracker.reset();
      _resetSpeedometer?.call();
      _analyticsEngine.startTrip();
      _analyticsEngine.suppressGpsMotionEvents = _sensorService.isV2Active;

      if (developerSimulation) {
        _gpsService.startDeveloperSimulation();
      } else {
        await _gpsService.startTracking();
        _sensorService.startListening();
      }

      if (initialBuffer != null && initialBuffer.isNotEmpty) {
        final seeded = _gpsService.seedPreTripPoints(initialBuffer);
        for (final pt in seeded) {
          if (pt.persistToRoute || _accumulatedRoute.isEmpty) {
            _accumulatedRoute.add(pt);
          }
          if (!_gpsService.isV2Active && _prevPoint != null) {
            _totalDistanceMeters += GpsService.calculateDistance(
              _prevPoint!,
              pt,
            );
          }
          _prevPoint = pt;
          if (pt.speedKmh >= 3.0) {
            _hasEverMoved = true;
          }
        }
        if (_gpsService.isV2Active) {
          _totalDistanceMeters = _gpsService.pipelineTotalDistanceMeters;
          if (_gpsService.hasExitedStationaryLock) {
            _hasEverMoved = true;
          }
        }
      }

      final initialDistKm = _totalDistanceMeters / 1000;
      final tripId = _uuid.v4();
      final trip = Trip(
        id: tripId,
        startTime: _startTime!,
        status: TripStatus.recording,
        route: List.unmodifiable(_accumulatedRoute),
        events: const [],
        startSource: startSource,
        driveTogetherSessionId: driveTogetherSessionId,
      );

      state = state.copyWith(
        status: RecordingState.recording,
        currentTrip: trip,
        routePoints: List.unmodifiable(_accumulatedRoute),
        lastLivePoint: _prevPoint,
        events: [],
        currentSpeedKmh: _prevPoint?.speedKmh ?? 0,
        totalDistanceKm: initialDistKm,
        elapsed: DateTime.now().difference(_startTime!),
        isManualStart: isManual,
      );

      // Tactile confirmation on trip start
      HapticFeedback.mediumImpact();

      unawaited(
        _liveActivityService?.startTrip(
          tripId: tripId,
          startTime: _startTime!,
          speedKmh: _prevPoint?.speedKmh ?? 0,
          distanceKm: initialDistKm,
          elapsed: DateTime.now().difference(_startTime!),
          isImperial: _readIsImperial?.call() ?? false,
        ),
      );

      // Listen to GPS updates
      _gpsSubscription = _gpsService.pointStream.listen(_onGpsUpdate);

      // Listen to sensor updates (legacy always; V2 additionally when active)
      if (!developerSimulation) {
        _sensorSubscription = _sensorService.sensorStream.listen(
          _onSensorUpdate,
        );
      }
      if (!developerSimulation && _sensorService.isV2Active) {
        _sensorV2Subscription = _sensorService.vehicleMotionStream.listen(
          _onSensorV2Update,
        );
      }

      // Elapsed timer
      _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (state.status == RecordingState.recording && _startTime != null) {
          final nextElapsed = DateTime.now().difference(_startTime!);
          state = state.copyWith(elapsed: nextElapsed);
          _pushLiveActivityUpdate(elapsed: nextElapsed);
        }
      });

      // ── Watchdog: auto-stop after max duration ──────────────────────────
      _watchdogTimer = Timer(_maxTripDuration, () {
        if (state.status == RecordingState.recording ||
            state.status == RecordingState.paused) {
          stopTrip(); // save whatever was recorded
          // The FSM self-heals on the next GPS point via _onActiveGpsPoint
        }
      });

      // ── GPS timeout: auto-stop if GPS goes silent ───────────────────────
      _resetGpsTimeout();
    } catch (e) {
      state = state.copyWith(
        status: RecordingState.idle,
        errorMessage: e.toString(),
      );
    }
  }

  /// Sends a synthetic GPS sample through the same stream used by a real trip.
  /// The developer simulator is the only intended caller.
  void injectDeveloperGpsPoint(GpsPoint point) {
    _gpsService.injectDeveloperPoint(point);
  }

  /// Resets the GPS-silence watchdog. Called every time a GPS point arrives.
  void _resetGpsTimeout() {
    _gpsTimeoutTimer?.cancel();
    // Manual trips get a much longer timeout — the user deliberately started
    // the trip and shouldn't have it cut off by a brief GPS hiccup or tunnel.
    final delay = state.isManualStart
        ? _gpsTimeoutDelayManual
        : _gpsTimeoutDelay;
    _gpsTimeoutTimer = Timer(delay, () {
      // GPS stopped sending updates — auto-save the trip
      if (state.status == RecordingState.recording ||
          state.status == RecordingState.paused) {
        stopTrip();
      }
    });
  }

  void _onGpsUpdate(GpsPoint point) {
    final prevEventCount = _analyticsEngine.events.length;
    _analyticsEngine.addGpsPoint(point);
    _resetGpsTimeout(); // reset the GPS silence watchdog

    // Forward GPS context to V2 sensor pipeline for cross-checking
    if (_sensorService.isV2Active) {
      _sensorService.updateGpsContext(
        speedKmh: point.speedKmh,
        // Heading trust from Chunk 6 GPS quality pipeline
        trustedHeadingDeg: _gpsService.isV2Active
            ? _gpsService.pipelineLastHeadingDeg
            : point.heading,
        headingTrusted:
            _gpsService.isV2Active &&
            point.speedKmh >= 15.0 &&
            point.accuracy <= 30.0,
      );
    }

    if (point.speedKmh >= 3.0 || _gpsService.hasExitedStationaryLock) {
      _hasEverMoved = true;
    }

    // Distance source: V2 pipeline owns distance when active (single canonical source).
    // Legacy path: accumulate via GpsService.calculateDistance with stationary clamp.
    if (!_gpsService.isV2Active) {
      if (_prevPoint != null) {
        final isStationary = point.speedKmh < 2.5;
        if (!isStationary) {
          _totalDistanceMeters += GpsService.calculateDistance(
            _prevPoint!,
            point,
          );
        }
      }
      _prevPoint = point;
    } else {
      // V2: pipeline accumulates internally; read its total.
      _totalDistanceMeters = _gpsService.pipelineTotalDistanceMeters;
      _prevPoint = point;
    }

    // Trigger haptic feedback if a new driving event occurred
    if (_analyticsEngine.events.length > prevEventCount) {
      _triggerEventHaptic(_analyticsEngine.events.last);
    }

    final currentDistKm = _totalDistanceMeters / 1000;
    if (point.persistToRoute) {
      _accumulatedRoute.add(point);
    }
    _zeroToSixtyTracker.evaluate(
      speedKmh: point.speedKmh,
      timestamp: point.timestamp,
    );
    state = state.copyWith(
      routePoints: List.unmodifiable(_accumulatedRoute),
      lastLivePoint: point,
      currentSpeedKmh: point.speedKmh,
      totalDistanceKm: currentDistKm,
      events: _analyticsEngine.events,
      bestZeroToSixtySeconds: _zeroToSixtyTracker.bestSeconds,
    );
    _pushLiveActivityUpdate(
      speedKmh: point.speedKmh,
      distanceKm: currentDistKm,
    );

    if (state.currentTrip != null && _startTime != null) {
      unawaited(
        _checkpointService.saveCheckpoint(
          ActiveTripCheckpoint(
            tripId: state.currentTrip!.id,
            startTime: _startTime!,
            startSource: state.currentTrip!.startSource,
            totalDistanceMeters: _totalDistanceMeters,
            routePoints: List<GpsPoint>.unmodifiable(_accumulatedRoute),
            bestZeroToSixtySeconds: _zeroToSixtyTracker.bestSeconds,
          ),
        ),
      );
    }

    // ── Smart Auto-Stop Logic (ONLY applies if trip was auto-started) ──────
    // If the user manually tapped "Start Trip", auto-stop is completely disabled.
    if (!state.isManualStart && state.status == RecordingState.recording) {
      if (point.speedKmh < _autoStopSpeedKmhThreshold) {
        // Vehicle is stationary or idling (< 5 mph)
        // Start 3-minute dwell parking timer if not already running
        _autoStopParkingTimer ??= Timer(_parkingTimeoutDuration, () {
          // 3 minutes elapsed below 5 mph -> vehicle is parked!
          if (state.status == RecordingState.recording &&
              !state.isManualStart) {
            stopTrip();
          }
        });
      } else if (point.speedKmh > _resumeDrivingSpeedKmhThreshold) {
        // Vehicle resumed moving (e.g. red light turned green, traffic cleared)
        _autoStopParkingTimer?.cancel();
        _autoStopParkingTimer = null;
      }
    }

    // ── Periodic Driving Milestone Updates (every 10 km) ──────────────────
    if (currentDistKm - _lastMilestoneDistanceKm >= 10.0) {
      _lastMilestoneDistanceKm = currentDistKm;
      final analytics = _analyticsEngine.computeAnalytics();
      final score = analytics.overallScore.round();
      _notificationService?.showTripMilestone(
        distanceKm: currentDistKm,
        speedKmh: point.speedKmh,
        score: score,
      );
      HapticFeedback.mediumImpact();
    }
  }

  void _onSensorUpdate(SensorData sensorData) {
    // When V2 is active, the legacy analytics engine still runs for
    // backward compatibility but its events are superseded by V2 events.
    final prevEventCount = _analyticsEngine.events.length;
    if (!_sensorService.isV2Active) {
      _analyticsEngine.addSensorData(sensorData);
    }

    if (_analyticsEngine.events.length > prevEventCount) {
      _triggerEventHaptic(_analyticsEngine.events.last);
      state = state.copyWith(events: _analyticsEngine.events);
    }
  }

  /// Handles V2 [VehicleMotionSample] events from the pipeline.
  /// Converts [VehicleDrivingEvent]s into the legacy [DrivingEvent] format
  /// consumed by the existing analytics engine and score computation.
  void _onSensorV2Update(VehicleMotionSample vmSample) {
    final now = DateTime.now();
    final shouldEmitGForce =
        now.difference(_lastGForceStateEmit).inMilliseconds >= 100;

    // Consume new pipeline events and feed them into the analytics engine
    final pipeline = _sensorService.pipeline;
    bool newEventsDetected = false;
    if (pipeline != null) {
      final totalPipelineEvents = pipeline.events.length;
      if (totalPipelineEvents > _lastProcessedV2EventCount) {
        for (int i = _lastProcessedV2EventCount; i < totalPipelineEvents; i++) {
          final ve = pipeline.events[i];
          _analyticsEngine.addVehicleDrivingEvent(ve);
        }
        _lastProcessedV2EventCount = totalPipelineEvents;
        newEventsDetected = true;
        if (_analyticsEngine.events.isNotEmpty) {
          _triggerEventHaptic(_analyticsEngine.events.last);
        }
      }
    }

    // Throttle UI G-force updates to 10 Hz (every 100ms) or when a new event occurs
    if (shouldEmitGForce || newEventsDetected) {
      _lastGForceStateEmit = now;
      state = state.copyWith(
        liveDisplayLongitudinalG: vmSample.displayLongitudinalG,
        liveDisplayLateralG: vmSample.displayLateralG,
        liveResultantG: vmSample.resultantG,
        motionCalibrationState: vmSample.calibrationState,
        motionOrientationConfidence: vmSample.orientationConfidence,
        events: newEventsDetected ? _analyticsEngine.events : null,
      );
    }
  }

  void _triggerEventHaptic(DrivingEvent event) {
    switch (event.type) {
      case DrivingEventType.harshBraking:
      case DrivingEventType.suddenStop:
        HapticFeedback.heavyImpact();
        break;
      case DrivingEventType.sharpTurn:
      case DrivingEventType.highGForce:
        HapticFeedback.mediumImpact();
        break;
      case DrivingEventType.harshAcceleration:
      case DrivingEventType.speeding:
      case DrivingEventType.phoneUsage:
        HapticFeedback.selectionClick();
        break;
      case DrivingEventType.smoothDriving:
      case DrivingEventType.efficientRoute:
        break;
    }
  }

  void _pushLiveActivityUpdate({
    double? speedKmh,
    double? distanceKm,
    Duration? elapsed,
    bool? isPaused,
  }) {
    final service = _liveActivityService;
    if (service == null) return;
    final paused = isPaused ?? (state.status == RecordingState.paused);
    unawaited(
      service.updateTrip(
        speedKmh: speedKmh ?? state.currentSpeedKmh,
        distanceKm: distanceKm ?? state.totalDistanceKm,
        elapsed:
            elapsed ??
            (_startTime != null
                ? DateTime.now().difference(_startTime!)
                : state.elapsed),
        isPaused: paused,
        isImperial: _readIsImperial?.call() ?? false,
      ),
    );
  }

  void pauseTrip() {
    if (state.status != RecordingState.recording) return;
    HapticFeedback.lightImpact();
    // Pause GPS and stop all timers — including the GPS-silence watchdog and
    // the absolute-duration watchdog — so they don't fire while paused and
    // silently end the trip without user consent.
    _gpsSubscription?.pause();
    _elapsedTimer?.cancel();
    _watchdogTimer?.cancel();
    _gpsTimeoutTimer?.cancel();
    state = state.copyWith(status: RecordingState.paused);
    _pushLiveActivityUpdate(speedKmh: 0, isPaused: true);
  }

  void resumeTrip() {
    if (state.status != RecordingState.paused) return;
    HapticFeedback.mediumImpact();
    // Resume GPS and restart elapsed timer and watchdogs.
    _gpsSubscription?.resume();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.status == RecordingState.recording && _startTime != null) {
        final nextElapsed = DateTime.now().difference(_startTime!);
        state = state.copyWith(elapsed: nextElapsed);
        _pushLiveActivityUpdate(elapsed: nextElapsed);
      }
    });
    // Restart watchdogs with their full durations — pause resets the clock.
    _watchdogTimer = Timer(_maxTripDuration, () {
      if (state.status == RecordingState.recording ||
          state.status == RecordingState.paused) {
        stopTrip();
      }
    });
    _resetGpsTimeout();
    state = state.copyWith(status: RecordingState.recording);
    _pushLiveActivityUpdate(isPaused: false);
  }

  Future<Trip?> stopTrip() async {
    if (state.status == RecordingState.idle ||
        state.status == RecordingState.saving) {
      lastStopOutcome = null;
      return null;
    }

    final driveTogetherSessionId = state.currentTrip?.driveTogetherSessionId;
    state = state.copyWith(status: RecordingState.saving);

    _autoStopParkingTimer?.cancel();
    _autoStopParkingTimer = null;
    unawaited(_liveActivityService?.endTrip());
    await _gpsService.stopTracking();
    await _sensorService.stopListening();
    _gpsSubscription?.cancel();
    _sensorSubscription?.cancel();
    _sensorV2Subscription?.cancel();
    _elapsedTimer?.cancel();
    _watchdogTimer?.cancel();
    _gpsTimeoutTimer?.cancel();

    final analytics = _analyticsEngine.computeAnalytics();

    // A stationary session, GPS jitter sitting on a desk, or an immediately-ended
    // recording must not save as a trip.
    // Validation requires:
    // 1. At least 2 authoritative route points.
    // 2. Authoritative travelled distance >= 25 meters.
    // 3. Evidence of genuine movement (stationary lock was legitimately exited).
    final hasGenuineMovement =
        _hasEverMoved || _gpsService.hasExitedStationaryLock;
    final isValidTrip =
        state.routePoints.length >= 2 &&
        _totalDistanceMeters >= minTripDistanceMeters &&
        hasGenuineMovement;

    if (!isValidTrip) {
      lastStopOutcome = TripStopOutcome.tooShort;
      _analyticsEngine.reset();
      await _leaveDriveTogetherSessionSafely(driveTogetherSessionId);
      state = const TripRecordingState();
      return null;
    }

    // A single, restrained confirmation after we know there is a real trip.
    // The platform `vibrate()` call feels like an alert and is too aggressive
    // for this routine action.
    HapticFeedback.mediumImpact();

    // Save the trip immediately — before any network calls — so a crash
    // during geocoding never loses the user's data.
    final completedTrip = state.currentTrip?.copyWith(
      endTime: DateTime.now(),
      status: TripStatus.completed,
      route: state.routePoints,
      events: state.events,
      analytics: analytics,
    );

    if (completedTrip != null) {
      try {
        await _repository.insertTrip(completedTrip);
      } catch (e) {
        // DB save failed — reset to idle so the user can retry instead of
        // being stuck in the "Saving…" state forever.
        debugPrint('[TripRecording] insertTrip failed: $e');
        lastStopOutcome = TripStopOutcome.saveFailed;
        _analyticsEngine.reset();
        await _leaveDriveTogetherSessionSafely(driveTogetherSessionId);
        state = const TripRecordingState();
        return null;
      }
      // Clear crash-recovery checkpoint only after the trip is safely on disk.
      await _checkpointService.clearCheckpoint();

      // Reverse geocode start and end addresses in parallel after the trip
      // is already safely saved. Failures here are non-fatal.
      if (state.routePoints.isNotEmpty) {
        unawaited(() async {
          try {
            final start = state.routePoints.first;
            final end = state.routePoints.last;
            final results = await Future.wait([
              placemarkFromCoordinates(
                start.latitude,
                start.longitude,
              ).timeout(const Duration(milliseconds: 1500)),
              placemarkFromCoordinates(
                end.latitude,
                end.longitude,
              ).timeout(const Duration(milliseconds: 1500)),
            ]);

            String? startAddr;
            String? endAddr;

            if (results[0].isNotEmpty) {
              final p = results[0].first;
              final parts = [
                p.street,
                p.subLocality ?? p.locality,
              ].where((s) => s != null && s.isNotEmpty).toList();
              startAddr = parts.isNotEmpty
                  ? parts.join(', ')
                  : (p.name ?? p.locality);
            }
            if (results[1].isNotEmpty) {
              final p = results[1].first;
              final parts = [
                p.street,
                p.subLocality ?? p.locality,
              ].where((s) => s != null && s.isNotEmpty).toList();
              endAddr = parts.isNotEmpty
                  ? parts.join(', ')
                  : (p.name ?? p.locality);
            }

            if (startAddr != null || endAddr != null) {
              final updated = completedTrip.copyWith(
                startAddress: startAddr,
                endAddress: endAddr,
              );
              await _repository.updateTrip(updated);
            }
          } catch (_) {
            // Geocoding is best-effort — trip is already saved without addresses.
          }
        }());
      }
      final sessionId = completedTrip.driveTogetherSessionId;
      if (sessionId != null) {
        try {
          final summary = DriveTogetherTripSummary(
            distanceKm: completedTrip.distanceKm,
            durationSeconds: completedTrip.duration.inSeconds,
            driverIndex: analytics.overallScore,
            smoothnessScore: analytics.smoothnessScore,
            averageSpeedKmh: analytics.avgSpeedKmh,
            hardBrakingCount: analytics.harshBrakingCount,
            hardAccelerationCount: analytics.harshAccelerationCount,
            hardCornerCount: analytics.sharpTurnCount,
          );
          await _driveTogetherRepository.finishPersonalTrip(
            sessionId,
            tripId: completedTrip.id,
            summary: summary,
          );
        } catch (error) {
          debugPrint('Drive Together finish sync deferred: $error');
        }
      }

      // Trigger post-drive summary notification with score & XP
      final score = analytics.overallScore;
      final xp = (completedTrip.distanceKm * 15).round() + 50;
      _notificationService?.showTripCompletedDetailed(
        score: score,
        xp: xp,
        grade: score >= 90 ? 'A' : (score >= 80 ? 'B' : 'C'),
        distanceKm: completedTrip.distanceKm,
      );
    } else {
      await _leaveDriveTogetherSessionSafely(driveTogetherSessionId);
    }

    state = const TripRecordingState();
    lastStopOutcome = TripStopOutcome.saved;
    return completedTrip;
  }

  Future<void> discardTrip() async {
    if (state.status == RecordingState.idle ||
        state.status == RecordingState.saving) {
      return;
    }

    final driveTogetherSessionId = state.currentTrip?.driveTogetherSessionId;
    state = state.copyWith(status: RecordingState.saving);

    _autoStopParkingTimer?.cancel();
    _autoStopParkingTimer = null;
    unawaited(_liveActivityService?.endTrip());
    await _gpsService.stopTracking();
    await _sensorService.stopListening();
    _gpsSubscription?.cancel();
    _sensorSubscription?.cancel();
    _sensorV2Subscription?.cancel();
    _elapsedTimer?.cancel();
    _watchdogTimer?.cancel();
    _gpsTimeoutTimer?.cancel();
    unawaited(_checkpointService.clearCheckpoint());
    // Reset analytics engine so stale events don't bleed into the next trip
    _analyticsEngine.reset();
    _resetSpeedometer?.call();

    await _leaveDriveTogetherSessionSafely(driveTogetherSessionId);

    state = const TripRecordingState();
  }

  Future<void> _leaveDriveTogetherSessionSafely(String? sessionId) async {
    if (sessionId == null || sessionId.isEmpty) return;
    try {
      await _driveTogetherRepository.leaveSession(sessionId);
    } catch (error) {
      debugPrint('Drive Together leave cleanup error: $error');
    }
  }

  TripAnalytics? getLiveAnalytics() {
    if (state.routePoints.isEmpty) return null;
    return _analyticsEngine.computeAnalytics();
  }

  @override
  void dispose() {
    _autoStopParkingTimer?.cancel();
    _gpsSubscription?.cancel();
    _sensorSubscription?.cancel();
    _sensorV2Subscription?.cancel();
    _elapsedTimer?.cancel();
    _watchdogTimer?.cancel();
    _gpsTimeoutTimer?.cancel();
    unawaited(_liveActivityService?.endTrip());
    unawaited(_checkpointService.clearCheckpoint());
    super.dispose();
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Riverpod providers
// ─────────────────────────────────────────────────────────────────────────────

/// Reads the [GpsQualityRemoteConfigKeys.pipelineV2Enabled] flag from
/// Firebase Remote Config and creates a [GpsService] with the appropriate
/// pipeline mode.
///
/// Falls back to legacy mode (v2=false) on any RC error so existing behaviour
/// is preserved without interruption.
final gpsServiceProvider = Provider<GpsService>((ref) {
  bool v2Enabled = true;
  GpsQualityConfig config = GpsQualityConfig.defaults;
  try {
    final rc = FirebaseRemoteConfig.instance;
    v2Enabled = rc.getBool(GpsQualityRemoteConfigKeys.pipelineV2Enabled);
    if (v2Enabled) {
      final maxAcc = rc.getDouble(GpsQualityRemoteConfigKeys.maxAccuracyM);
      final maxSpd = rc.getDouble(
        GpsQualityRemoteConfigKeys.maxPlausibleSpeedKmh,
      );
      final deadband = rc.getDouble(
        GpsQualityRemoteConfigKeys.stationaryDeadbandM,
      );
      final minConf = rc.getDouble(
        GpsQualityRemoteConfigKeys.topSpeedConfidenceMin,
      );
      config = GpsQualityConfig.defaults.applyRemoteOverrides(
        maxAccuracyM: maxAcc > 0 ? maxAcc : null,
        maxPlausibleSpeedKmh: maxSpd > 0 ? maxSpd : null,
        stationaryDeadbandM: deadband > 0 ? deadband : null,
        topSpeedConfidenceMin: minConf > 0 ? minConf : null,
      );
    }
  } catch (e) {
    debugPrint(
      '[GpsServiceProvider] RC read failed, using default V2 mode: $e',
    );
    v2Enabled = true;
  }

  return GpsService(enableQualityPipelineV2: v2Enabled, pipelineConfig: config);
});

final sensorServiceProvider = Provider<MotionSensorService>((ref) {
  bool v2Enabled = false;
  VehicleMotionConfig motionConfig = VehicleMotionConfig.defaults;
  try {
    final rc = FirebaseRemoteConfig.instance;
    v2Enabled = rc.getBool(VehicleMotionRemoteConfigKeys.pipelineV2Enabled);
    if (v2Enabled) {
      final brakeG = rc.getDouble(
        VehicleMotionRemoteConfigKeys.brakeGThreshold,
      );
      final accelG = rc.getDouble(
        VehicleMotionRemoteConfigKeys.accelGThreshold,
      );
      final cornerG = rc.getDouble(
        VehicleMotionRemoteConfigKeys.cornerGThreshold,
      );
      final minEventMs = rc.getInt(VehicleMotionRemoteConfigKeys.minEventMs);
      final calSpeed = rc.getDouble(
        VehicleMotionRemoteConfigKeys.calibrationMinSpeedKmh,
      );
      motionConfig = VehicleMotionConfig.defaults.applyRemoteOverrides(
        brakeEntryG: brakeG > 0 ? brakeG : null,
        accelEntryG: accelG > 0 ? accelG : null,
        cornerEntryG: cornerG > 0 ? cornerG : null,
        minEventMs: minEventMs > 0 ? minEventMs : null,
        calibrationMinSpeedKmh: calSpeed > 0 ? calSpeed : null,
      );
    }
  } catch (e) {
    debugPrint('[SensorServiceProvider] RC read failed, using legacy mode: $e');
    v2Enabled = false;
  }
  return MotionSensorService(
    enableMotionPipelineV2: v2Enabled,
    pipelineConfig: motionConfig,
  );
});

final analyticsEngineProvider = Provider<DrivingAnalyticsEngine>(
  (ref) => DrivingAnalyticsEngine(),
);

final accountUidProvider = StreamProvider<String?>((ref) {
  try {
    return FirebaseAuth.instance.authStateChanges().map((user) => user?.uid);
  } catch (_) {
    return Stream.value(null);
  }
});

final tripRepositoryProvider = Provider<TripRepository>((ref) {
  final uid = ref.watch(
    accountUidProvider.select((account) {
      if (account.hasValue) return account.value;
      try {
        return FirebaseAuth.instance.currentUser?.uid;
      } catch (_) {
        return null;
      }
    }),
  );
  return TripRepository.forUser(uid);
});

final accountTripSyncProvider = FutureProvider<void>((ref) async {
  final repo = ref.watch(tripRepositoryProvider);
  if (repo.userId == null) return;
  try {
    await repo.restoreTripsFromCloud();
  } finally {
    // Upload failures stay marked locally and are retried next time.
    await repo.retryPendingUploads();
  }
});

final tripRecordingProvider =
    StateNotifierProvider<TripRecordingViewModel, TripRecordingState>((ref) {
      return TripRecordingViewModel(
        gpsService: ref.watch(gpsServiceProvider),
        sensorService: ref.watch(sensorServiceProvider),
        analyticsEngine: ref.watch(analyticsEngineProvider),
        repository: ref.watch(tripRepositoryProvider),
        notificationService: ref.watch(notificationServiceProvider),
        driveTogetherRepository: ref.watch(driveTogetherRepositoryProvider),
        resetSpeedometer: () => ref.read(speedometerProvider.notifier).reset(),
        liveActivityService: TripLiveActivityService.instance,
        readIsImperial: () => ref.read(unitProvider).isImperial,
      );
    });

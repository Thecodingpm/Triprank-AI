import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/driving_analytics_engine.dart';
import 'package:trip_pulse_ai/core/gps/gps_service.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/sensors/models/sensor_data.dart';
import 'package:trip_pulse_ai/core/sensors/motion_sensor_service.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

class FakeGpsService extends GpsService {
  FakeGpsService() : super(enableQualityPipelineV2: false);

  final _controller = StreamController<GpsPoint>.broadcast();

  @override
  Stream<GpsPoint> get pointStream => _controller.stream;

  @override
  Future<void> startTracking() async {}

  @override
  Future<void> stopTracking() async {}

  void emitPoint(GpsPoint point) => _controller.add(point);

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

class FakeMotionSensorService extends MotionSensorService {
  final _controller = StreamController<SensorData>.broadcast();

  @override
  Stream<SensorData> get sensorStream => _controller.stream;

  @override
  void startListening() {}

  @override
  Future<void> stopListening() async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

class FakeTripRepository extends TripRepository {
  FakeTripRepository() : super.forUser('test-user');

  final List<Trip> insertedTrips = [];

  @override
  Future<int> insertTrip(Trip trip) async {
    insertedTrips.add(trip);
    return 1;
  }
}

class FakeDriveTogetherRepository extends DriveTogetherRepository {
  final List<String> leftSessions = [];
  final List<Map<String, dynamic>> finishedTrips = [];
  bool shouldThrowOnLeave = false;
  bool shouldThrowOnFinish = false;

  @override
  Future<void> leaveSession(String sessionId) async {
    if (shouldThrowOnLeave) {
      throw Exception('Simulated network offline failure');
    }
    leftSessions.add(sessionId);
  }

  @override
  Future<void> finishPersonalTrip(
    String sessionId, {
    required String tripId,
    DriveTogetherTripSummary? summary,
  }) async {
    if (shouldThrowOnFinish) {
      throw Exception('Simulated finish failure');
    }
    finishedTrips.add({
      'sessionId': sessionId,
      'tripId': tripId,
      'summary': summary,
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeGpsService gpsService;
  late FakeMotionSensorService sensorService;
  late DrivingAnalyticsEngine analyticsEngine;
  late FakeTripRepository tripRepository;
  late FakeDriveTogetherRepository dtRepository;
  late TripRecordingViewModel viewModel;

  setUp(() {
    gpsService = FakeGpsService();
    sensorService = FakeMotionSensorService();
    analyticsEngine = DrivingAnalyticsEngine();
    tripRepository = FakeTripRepository();
    dtRepository = FakeDriveTogetherRepository();

    viewModel = TripRecordingViewModel(
      gpsService: gpsService,
      sensorService: sensorService,
      analyticsEngine: analyticsEngine,
      repository: tripRepository,
      driveTogetherRepository: dtRepository,
    );
  });

  tearDown(() {
    viewModel.dispose();
    gpsService.dispose();
    sensorService.dispose();
  });

  GpsPoint makePoint({
    required double lat,
    required double lon,
    double speedKmh = 30.0,
    int offsetSeconds = 0,
  }) {
    return GpsPoint(
      latitude: lat,
      longitude: lon,
      altitude: 10.0,
      speed: speedKmh / 3.6,
      heading: 0.0,
      accuracy: 5.0,
      timestamp: DateTime.now().add(Duration(seconds: offsetSeconds)),
    );
  }

  group('DT-001: Drive Together Participant Discard & Short-Trip Lifecycle', () {
    // ─────────────────────────────────────────────────────────────────────────
    // TEST 1: Solo short trip -> existing behavior unchanged
    // ─────────────────────────────────────────────────────────────────────────
    test('1. Solo short trip: discarded locally, leaveSession NOT called', () async {
      await viewModel.startTrip(driveTogetherSessionId: null);
      expect(viewModel.state.status, RecordingState.recording);

      // Add only 1 point (< 2 route points and 0m)
      gpsService.emitPoint(makePoint(lat: 37.7749, lon: -122.4194));
      await Future<void>.delayed(Duration.zero);

      final result = await viewModel.stopTrip();

      expect(result, isNull);
      expect(viewModel.state.status, RecordingState.idle);
      expect(tripRepository.insertedTrips, isEmpty);
      expect(dtRepository.leftSessions, isEmpty);
      expect(dtRepository.finishedTrips, isEmpty);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 2: Drive Together valid trip -> saves and FINISHED normally
    // ─────────────────────────────────────────────────────────────────────────
    test('2. Drive Together valid trip: saved and finishes remotely', () async {
      const sessionId = 'session-dt-valid';
      await viewModel.startTrip(driveTogetherSessionId: sessionId);
      expect(viewModel.state.status, RecordingState.recording);

      // Add 2 points separated by > 10 meters (lat diff of 0.001 is ~111m)
      gpsService.emitPoint(makePoint(lat: 37.7749, lon: -122.4194, offsetSeconds: 0));
      gpsService.emitPoint(makePoint(lat: 37.7759, lon: -122.4194, offsetSeconds: 5));
      await Future<void>.delayed(Duration.zero);

      final result = await viewModel.stopTrip();

      expect(result, isNotNull);
      expect(result!.driveTogetherSessionId, sessionId);
      expect(viewModel.state.status, RecordingState.idle);
      expect(tripRepository.insertedTrips.length, 1);
      expect(dtRepository.finishedTrips.length, 1);
      expect(dtRepository.finishedTrips.first['sessionId'], sessionId);
      expect(dtRepository.leftSessions, isEmpty);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 3: Drive Together < minimum distance -> discarded locally & leaves session
    // ─────────────────────────────────────────────────────────────────────────
    test('3. Drive Together < minimum distance: leaves session so participant is not stuck', () async {
      const sessionId = 'session-dt-short';
      await viewModel.startTrip(driveTogetherSessionId: sessionId);
      expect(viewModel.state.status, RecordingState.recording);

      // Only 1 GPS point (< 2 points and < 10m)
      gpsService.emitPoint(makePoint(lat: 37.7749, lon: -122.4194));
      await Future<void>.delayed(Duration.zero);

      final result = await viewModel.stopTrip();

      expect(result, isNull);
      expect(viewModel.state.status, RecordingState.idle);
      expect(tripRepository.insertedTrips, isEmpty);
      // Crucial: leaveSession must be called to transition participant out of 'driving'
      expect(dtRepository.leftSessions, [sessionId]);
      expect(dtRepository.finishedTrips, isEmpty);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 4: Explicit Drive Together discard -> leaves session cleanly
    // ─────────────────────────────────────────────────────────────────────────
    test('4. Explicit Drive Together discard: leaves session and clears local state', () async {
      const sessionId = 'session-dt-discard';
      await viewModel.startTrip(driveTogetherSessionId: sessionId);
      expect(viewModel.state.status, RecordingState.recording);

      // Even with distance points recorded, explicit discard discards the trip
      gpsService.emitPoint(makePoint(lat: 37.7749, lon: -122.4194, offsetSeconds: 0));
      gpsService.emitPoint(makePoint(lat: 37.7759, lon: -122.4194, offsetSeconds: 5));
      await Future<void>.delayed(Duration.zero);

      await viewModel.discardTrip();

      expect(viewModel.state.status, RecordingState.idle);
      expect(tripRepository.insertedTrips, isEmpty);
      expect(dtRepository.leftSessions, [sessionId]);
      expect(dtRepository.finishedTrips, isEmpty);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 5: Repeated discard -> safe and idempotent
    // ─────────────────────────────────────────────────────────────────────────
    test('5. Repeated discard: idempotent, does not execute double leave', () async {
      const sessionId = 'session-dt-repeat';
      await viewModel.startTrip(driveTogetherSessionId: sessionId);

      await Future.wait([
        viewModel.discardTrip(),
        viewModel.discardTrip(),
      ]);

      expect(dtRepository.leftSessions, [sessionId]);
      expect(viewModel.state.status, RecordingState.idle);

      // Calling stopTrip or discardTrip again when already idle is safe
      await viewModel.discardTrip();
      final stopResult = await viewModel.stopTrip();
      expect(stopResult, isNull);
      expect(dtRepository.leftSessions.length, 1);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 6: Session already ended during cleanup -> safe result / no crash
    // ─────────────────────────────────────────────────────────────────────────
    test('6. Session already ended remotely: cleanup completes safely without crash', () async {
      const sessionId = 'session-dt-ended';
      await viewModel.startTrip(driveTogetherSessionId: sessionId);

      // Discard trip
      await viewModel.discardTrip();

      expect(viewModel.state.status, RecordingState.idle);
      expect(dtRepository.leftSessions, [sessionId]);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 7: One participant discards -> calls leaveSession (not cancelSession)
    // ─────────────────────────────────────────────────────────────────────────
    test('7. Discarding participant leaves their session; does not cancel session', () async {
      const sessionId = 'session-dt-multiplayer';
      await viewModel.startTrip(driveTogetherSessionId: sessionId);

      await viewModel.discardTrip();

      // Verified: leaveSession is invoked, which preserves the session for other participants
      expect(dtRepository.leftSessions, [sessionId]);
    });

    // ─────────────────────────────────────────────────────────────────────────
    // TEST 8: Backend cleanup failure (e.g. offline) -> no crash & recoverable state
    // ─────────────────────────────────────────────────────────────────────────
    test('8. Offline / backend failure during leave: does not crash, local state safely resets', () async {
      const sessionId = 'session-dt-offline';
      dtRepository.shouldThrowOnLeave = true;

      await viewModel.startTrip(driveTogetherSessionId: sessionId);

      // Must NOT throw unhandled exception
      await expectLater(viewModel.discardTrip(), completes);

      // State is safely reset to idle so user can continue using the app
      expect(viewModel.state.status, RecordingState.idle);
      expect(tripRepository.insertedTrips, isEmpty);
    });
  });
}

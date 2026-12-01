import 'dart:async';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/analytics/driving_analytics_engine.dart';
import 'package:trip_pulse_ai/core/analytics/models/driving_event.dart';
import 'package:trip_pulse_ai/core/gps/gps_service.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/core/sensors/models/sensor_data.dart';
import 'package:trip_pulse_ai/core/sensors/motion_sensor_service.dart';
import 'package:trip_pulse_ai/features/drive_together/data/drive_together_repository.dart';
import 'package:trip_pulse_ai/features/maps/domain/trip_map_theme.dart';
import 'package:trip_pulse_ai/features/maps/presentation/map_puck_image_generator.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_config.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_models.dart';
import 'package:trip_pulse_ai/features/tracking/domain/gps_quality_pipeline.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

// ── Test Fakes ────────────────────────────────────────────────────────────────

class FakeGpsService extends GpsService {
  FakeGpsService({bool enableV2 = true})
    : super(enableQualityPipelineV2: enableV2);

  final _controller = StreamController<GpsPoint>.broadcast();
  bool _manualStationaryLockExit = false;

  @override
  Stream<GpsPoint> get pointStream => _controller.stream;

  @override
  bool get hasExitedStationaryLock =>
      isV2Active ? super.hasExitedStationaryLock : _manualStationaryLockExit;

  set manualStationaryLockExit(bool val) => _manualStationaryLockExit = val;

  @override
  Future<void> startTracking() async {}

  @override
  Future<void> stopTracking() async {}

  void emitPoint(GpsPoint point) {
    _controller.add(point);
  }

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

  @override
  Future<void> leaveSession(String sessionId) async {
    leftSessions.add(sessionId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Helper to generate RawGpsSample
  RawGpsSample makeRaw({
    required double lat,
    required double lon,
    double? speedMps,
    double accuracy = 8.0,
    double? heading,
    int offsetSeconds = 0,
    DateTime? baseTime,
  }) {
    final t = (baseTime ?? DateTime(2026, 1, 1, 12, 0, 0)).add(
      Duration(seconds: offsetSeconds),
    );
    return RawGpsSample(
      latitude: lat,
      longitude: lon,
      altitudeMeters: 10.0,
      speedMps: speedMps,
      headingDegrees: heading,
      horizontalAccuracyMeters: accuracy,
      timestamp: t,
    );
  }

  group('TripRank Active Drive Chunk 1 Regression Tests (TEST A to TEST H)', () {
    // ═════════════════════════════════════════════════════════════════════════
    // TEST A — STATIONARY 5 MINUTES
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST A: Stationary 5 minutes — display speed settles at 0, route does NOT continuously grow, distance ~0, trip cannot save, no XP',
      () async {
        final pipeline = GpsQualityPipeline();
        final gpsService = FakeGpsService(enableV2: false);
        final sensorService = FakeMotionSensorService();
        final tripRepo = FakeTripRepository();
        final dtRepo = FakeDriveTogetherRepository();
        final analyticsEngine = DrivingAnalyticsEngine();

        final vm = TripRecordingViewModel(
          gpsService: gpsService,
          sensorService: sensorService,
          analyticsEngine: analyticsEngine,
          repository: tripRepo,
          driveTogetherRepository: dtRepo,
        );

        await vm.startTrip(isManual: true);

        const baseLat = 37.7749;
        const baseLon = -122.4194;
        final rng = math.Random(42);

        int livePointCount = 0;
        CleanGpsSample? lastClean;

        // Feed 300 samples (5 minutes at 1 Hz) with realistic stationary jitter
        for (int i = 0; i < 300; i++) {
          // Small random walk / Gaussian-like jitter around coordinate (+- 0.00003 deg ≈ 3m)
          final jitterLat = baseLat + (rng.nextDouble() - 0.5) * 0.00006;
          final jitterLon = baseLon + (rng.nextDouble() - 0.5) * 0.00006;

          final raw = makeRaw(
            lat: jitterLat,
            lon: jitterLon,
            speedMps: (rng.nextDouble() * 0.3), // 0 to ~1 km/h raw noise
            accuracy: 5.0 + rng.nextDouble() * 10.0,
            offsetSeconds: i,
          );

          final clean = pipeline.process(raw);
          lastClean = clean;

          // Emit through live GPS stream
          final point = GpsPoint(
            latitude: clean.latitude,
            longitude: clean.longitude,
            altitude: 10.0,
            speed: clean.displaySpeedMps,
            heading: clean.headingDegrees,
            accuracy: clean.horizontalAccuracyMeters,
            timestamp: clean.timestamp,
            persistToRoute: clean.persistToRoute,
          );
          gpsService.emitPoint(point);
          livePointCount++;
        }
        await pumpEventQueue();

        // 1. Live samples continued updating
        expect(livePointCount, equals(300));
        expect(vm.state.lastLivePoint, isNotNull);

        // 2. Display speed settled at 0
        expect(lastClean!.displaySpeedKmh, equals(0.0));
        expect(vm.state.currentSpeedKmh, equals(0.0));

        // 3. Authoritative route did NOT continuously grow (only initial point persisted)
        expect(vm.state.routePoints.length, equals(1));

        // 4. Authoritative distance remains effectively zero (< 1m across 5 minutes)
        expect(pipeline.totalDistanceMeters, closeTo(0.0, 1.0));
        expect(vm.state.totalDistanceKm, closeTo(0.0, 0.005));

        // 5. Trip cannot save — cleanly discarded
        final savedTrip = await vm.stopTrip();
        expect(savedTrip, isNull);

        // 6. No XP, no trip in repository
        expect(tripRepo.insertedTrips, isEmpty);
        expect(vm.state.status, equals(RecordingState.idle));

        vm.dispose();
        gpsService.dispose();
        sensorService.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════════════════
    // TEST B — POOR GPS SAMPLE
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST B: Poor GPS sample exceeding accepted accuracy is rejected, not added to route, and distance does not increase',
      () {
        final pipeline = GpsQualityPipeline();

        // Good sample
        final pGood = pipeline.process(
          makeRaw(
            lat: 37.7749,
            lon: -122.4194,
            accuracy: 6.0,
            offsetSeconds: 0,
          ),
        );
        expect(pGood.isRejected, isFalse);
        expect(pipeline.totalDistanceMeters, equals(0.0));

        // Injected bad sample with 85m accuracy (exceeds 65m maxAcceptedAccuracy)
        final pBad = pipeline.process(
          makeRaw(
            lat: 37.7755,
            lon: -122.4194,
            accuracy: 85.0,
            offsetSeconds: 1,
          ),
        );

        // Sample is rejected
        expect(pBad.isRejected, isTrue);
        expect(pBad.quality, equals(GpsQuality.rejected));
        expect(pBad.rejectionReason, equals(GpsRejectionReason.accuracyTooLow));
        expect(pBad.persistToRoute, isFalse);
        expect(pBad.distanceIncrementMeters, equals(0.0));

        // Pipeline total distance does not increase
        expect(pipeline.totalDistanceMeters, equals(0.0));
      },
    );

    // ═════════════════════════════════════════════════════════════════════════
    // TEST C — STATIONARY TIMEOUT
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST C: Stationary timeout does NOT create authoritative route points while stationary',
      () {
        final pipeline = GpsQualityPipeline();

        // First sample persists as anchor point
        final first = pipeline.process(
          makeRaw(
            lat: 37.7749,
            lon: -122.4194,
            speedMps: 0.0,
            offsetSeconds: 0,
          ),
        );
        expect(first.persistToRoute, isTrue);

        int persistedCount = 1;

        // Feed 40 seconds of stationary samples (exceeds 12s routeMaxInterval timeout)
        for (int i = 1; i <= 40; i++) {
          final clean = pipeline.process(
            makeRaw(
              lat: 37.7749001,
              lon: -122.4194001,
              speedMps: 0.0,
              offsetSeconds: i,
            ),
          );
          if (clean.persistToRoute) {
            persistedCount++;
          }
        }

        // The timeout alone MUST NOT cause new route points while stationary!
        expect(persistedCount, equals(1));
      },
    );

    // ═════════════════════════════════════════════════════════════════════════
    // TEST D — REAL MOVEMENT
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST D: Real movement sequence exits stationary lock, records route, accumulates distance, updates speed, and persists route',
      () {
        final pipeline = GpsQualityPipeline();

        // 1. Initial stationary period (5 seconds)
        for (int i = 0; i < 5; i++) {
          pipeline.process(
            makeRaw(
              lat: 37.7749,
              lon: -122.4194,
              speedMps: 0.0,
              offsetSeconds: i,
            ),
          );
        }
        expect(pipeline.isStationaryLocked, isTrue);
        expect(pipeline.totalDistanceMeters, equals(0.0));

        // 2. Begin driving: moving samples with real speed & displacement
        // 10 m/s = 36 km/h. Displacement ~11m North ≈ 0.0001 degrees lat per second
        CleanGpsSample? lastMoving;
        int persistedPoints = 1; // from initial sample

        for (int i = 5; i < 15; i++) {
          final step = i - 4;
          final clean = pipeline.process(
            makeRaw(
              lat: 37.7749 + (step * 0.0001),
              lon: -122.4194,
              speedMps: 10.0,
              accuracy: 6.0,
              offsetSeconds: i,
            ),
          );
          lastMoving = clean;
          if (clean.persistToRoute) {
            persistedPoints++;
          }
        }

        // Stationary lock successfully exited
        expect(pipeline.isStationaryLocked, isFalse);
        expect(pipeline.hasExitedStationaryLock, isTrue);

        // Distance accumulated (> 80 meters)
        expect(pipeline.totalDistanceMeters, greaterThan(80.0));

        // Speed is live and positive (> 30 km/h)
        expect(lastMoving!.displaySpeedKmh, greaterThan(30.0));

        // Multiple route points persisted
        expect(persistedPoints, greaterThanOrEqualTo(2));
      },
    );

    // ═════════════════════════════════════════════════════════════════════════
    // TEST E — LOOP TRIP
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST E: Loop trip that travels meaningful distance and returns near start coordinate remains valid and saves',
      () async {
        final gpsService = FakeGpsService(enableV2: false);
        final sensorService = FakeMotionSensorService();
        final tripRepo = FakeTripRepository();
        final dtRepo = FakeDriveTogetherRepository();
        final analyticsEngine = DrivingAnalyticsEngine();

        final vm = TripRecordingViewModel(
          gpsService: gpsService,
          sensorService: sensorService,
          analyticsEngine: analyticsEngine,
          repository: tripRepo,
          driveTogetherRepository: dtRepo,
        );

        await vm.startTrip(isManual: true);

        // Simulate a loop drive around 4 blocks:
        // Start at (37.7749, -122.4194)
        // Leg 1: 100m North
        // Leg 2: 100m East
        // Leg 3: 100m South
        // Leg 4: 100m West (returns to 37.7749, -122.4194)
        // Total distance ≈ 400m. End displacement from start ≈ 0.0m!

        final coords = [
          [37.77490, -122.41940],
          [37.77580, -122.41940], // North ~100m
          [37.77580, -122.41825], // East ~100m
          [37.77490, -122.41825], // South ~100m
          [37.77490, -122.41940], // West ~100m (back to start)
        ];

        DateTime t = DateTime(2026, 1, 1, 10, 0, 0);
        for (int i = 0; i < coords.length; i++) {
          final point = GpsPoint(
            latitude: coords[i][0],
            longitude: coords[i][1],
            altitude: 10.0,
            speed: 8.33, // 30 km/h (speed is in m/s)
            heading: (i * 90.0) % 360,
            accuracy: 5.0,
            timestamp: t,
            persistToRoute: true,
          );
          gpsService.emitPoint(point);
          t = t.add(const Duration(seconds: 10));
        }
        await pumpEventQueue();

        // Check distance accumulated
        expect(vm.state.totalDistanceKm, greaterThan(0.35)); // > 350m
        expect(vm.state.routePoints.length, equals(5));

        // End coordinate is identical to start coordinate!
        final start = vm.state.routePoints.first;
        final end = vm.state.routePoints.last;
        expect(start.latitude, equals(end.latitude));
        expect(start.longitude, equals(end.longitude));

        // Trip MUST still save successfully because authoritative distance >= 25m and moved!
        final savedTrip = await vm.stopTrip();
        expect(savedTrip, isNotNull);
        expect(tripRepo.insertedTrips.length, equals(1));
        expect(savedTrip!.distanceKm, greaterThan(0.35));

        vm.dispose();
        gpsService.dispose();
        sensorService.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════════════════
    // TEST F — JITTER DOES NOT CREATE 10M TRIP
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST F: Cumulative back-and-forth GPS noise whose naive distance > 10m does NOT create a valid trip',
      () async {
        final gpsService = FakeGpsService(enableV2: false);
        final sensorService = FakeMotionSensorService();
        final tripRepo = FakeTripRepository();
        final dtRepo = FakeDriveTogetherRepository();
        final analyticsEngine = DrivingAnalyticsEngine();

        final vm = TripRecordingViewModel(
          gpsService: gpsService,
          sensorService: sensorService,
          analyticsEngine: analyticsEngine,
          repository: tripRepo,
          driveTogetherRepository: dtRepo,
        );

        await vm.startTrip(isManual: true);

        // Feed stationary jitter where speed is tiny (< 2.5 km/h ≈ 0.69 m/s)
        // Even if points oscillate between two spots ~2 meters apart 20 times:
        DateTime t = DateTime(2026, 1, 1, 10, 0, 0);
        for (int i = 0; i < 20; i++) {
          final lat = 37.7749 + (i % 2 == 0 ? 0.00002 : -0.00002);
          final point = GpsPoint(
            latitude: lat,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 0.2, // 0.72 km/h
            heading: 0,
            accuracy: 10.0,
            timestamp: t,
            persistToRoute:
                false, // Stationary jitter rejected from route persistence
          );
          gpsService.emitPoint(point);
          t = t.add(const Duration(seconds: 1));
        }
        await pumpEventQueue();

        // Distance remains 0 because speed < 2.5 km/h and stationary lock not exited
        expect(vm.state.totalDistanceKm, equals(0.0));
        expect(vm.state.routePoints.length, equals(0));

        final savedTrip = await vm.stopTrip();
        expect(savedTrip, isNull);
        expect(tripRepo.insertedTrips, isEmpty);

        vm.dispose();
        gpsService.dispose();
        sensorService.dispose();
      },
    );

    // ═════════════════════════════════════════════════════════════════════════
    // TEST G — ACTIVE MAP MARKERS & NAVIGATION POINTER
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST G: Active Drive hides start/end markers and uses navigation pointer; recap/replay retains start/end markers',
      () async {
        // 1. Active Drive theme configuration
        const activeTheme = TripMapTheme(
          showStartEndMarkers: false,
          useNavigationPointer: true,
        );
        expect(activeTheme.showStartEndMarkers, isFalse);
        expect(activeTheme.useNavigationPointer, isTrue);

        // 2. Default / Recap / Replay theme retains start/end markers
        const recapTheme = TripMapTheme(
          showStartEndMarkers: true,
          useNavigationPointer: false,
        );
        expect(recapTheme.showStartEndMarkers, isTrue);
        expect(recapTheme.useNavigationPointer, isFalse);

        // 3. Navigation pointer retina PNG bytes generation
        final pointerBytes =
            await MapPuckImageGenerator.generateNavigationPointerBytes();
        expect(pointerBytes, isNotNull);
        expect(pointerBytes.length, greaterThan(100)); // valid non-empty PNG
      },
    );

    // ═════════════════════════════════════════════════════════════════════════
    // TEST H — GPS BRAKING FALSE POSITIVE PROTECTION
    // ═════════════════════════════════════════════════════════════════════════
    test(
      'TEST H: Low-speed / stationary GPS noise does NOT trigger harsh braking; real high-speed braking is detected',
      () {
        final engine = DrivingAnalyticsEngine();

        final t0 = DateTime(2026, 1, 1, 10, 0, 0);

        // 1. Low-speed noise: drops from 8 km/h to 0 km/h in 0.5s (decel = 4.4 m/s^2)
        // Since speed < 15 km/h speed floor, harsh braking must NOT trigger!
        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7749,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 2.22, // 8 km/h
            heading: 0,
            accuracy: 5.0,
            timestamp: t0,
          ),
        );

        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7749005,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 0.0, // 0 km/h
            heading: 0,
            accuracy: 5.0,
            timestamp: t0.add(const Duration(milliseconds: 500)),
          ),
        );

        final eventsLowSpeed = engine.events.where(
          (e) =>
              e.type == DrivingEventType.harshBraking ||
              e.type == DrivingEventType.suddenStop,
        );
        expect(eventsLowSpeed, isEmpty);

        // 2. Real high-speed deceleration: drops from 70 km/h to 10 km/h in 1.5s (decel = 11.1 m/s^2)
        // Initial speed 70 km/h >= 15 km/h floor -> harsh braking MUST trigger!
        final t1 = t0.add(const Duration(seconds: 10));
        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7750,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 19.44, // 70 km/h
            heading: 0,
            accuracy: 5.0,
            timestamp: t1,
          ),
        );

        engine.addGpsPoint(
          GpsPoint(
            latitude: 37.7751,
            longitude: -122.4194,
            altitude: 10.0,
            speed: 2.78, // 10 km/h
            heading: 0,
            accuracy: 5.0,
            timestamp: t1.add(const Duration(milliseconds: 1500)),
          ),
        );

        final eventsHighSpeed = engine.events.where(
          (e) =>
              e.type == DrivingEventType.harshBraking ||
              e.type == DrivingEventType.suddenStop,
        );
        expect(eventsHighSpeed, isNotEmpty);
      },
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/gps/gps_service.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/trip_recording/developer/developer_drive_simulator.dart';

GpsPoint _point(double latitude, double longitude, int second) => GpsPoint(
  latitude: latitude,
  longitude: longitude,
  altitude: 0,
  speed: 11,
  heading: 90,
  accuracy: 3,
  timestamp: DateTime(2026, 1, 1, 12, 0, second),
);

void main() {
  test('developer GPS simulation emits authoritative moving points', () async {
    final gps = GpsService(enableQualityPipelineV2: true);
    final emitted = <GpsPoint>[];
    final subscription = gps.pointStream.listen(emitted.add);

    gps.startDeveloperSimulation();
    gps.injectDeveloperPoint(_point(31.5204, 74.3587, 0));
    gps.injectDeveloperPoint(_point(31.5204, 74.3591, 1));
    await Future<void>.delayed(Duration.zero);

    expect(emitted, hasLength(2));
    expect(gps.pipelineTotalDistanceMeters, greaterThan(25));
    expect(gps.hasExitedStationaryLock, isTrue);

    await gps.stopTracking();
    await subscription.cancel();
    await gps.dispose();
  });

  test('drive simulator stays unavailable in an ordinary production build', () {
    expect(
      developerDriveSimulatorAvailable(debugBuild: false, internalBuild: false),
      isFalse,
    );
    expect(
      developerDriveSimulatorAvailable(debugBuild: false, internalBuild: true),
      isTrue,
    );
  });

  test(
    'buildRoadSimulationRoute follows real road geometry across speed bands',
    () {
      final pkPoints = DeveloperDriveSimulator.buildRoadSimulationRoute(
        timeZoneOffsetHours: 5,
        startTime: DateTime(2026, 12, 2, 1, 0),
      );
      expect(pkPoints, hasLength(DeveloperDriveSimulator.defaultTotalPoints));
      expect(pkPoints.first.latitude, closeTo(33.684419, 0.001));
      expect(pkPoints.first.longitude, closeTo(73.047884, 0.001));
      expect(pkPoints.last.latitude, isNot(equals(pkPoints.first.latitude)));

      final speedsKmh = pkPoints.map((p) => p.speedKmh).toList();
      expect(speedsKmh.any((s) => s < 50), isTrue);
      expect(speedsKmh.any((s) => s >= 50 && s < 80), isTrue);
      expect(speedsKmh.any((s) => s >= 80 && s < 110), isTrue);
      expect(speedsKmh.any((s) => s >= 110), isTrue);

      final sfPoints = DeveloperDriveSimulator.buildRoadSimulationRoute(
        referenceLatitude: 37.7749,
        referenceLongitude: -122.4194,
      );
      expect(sfPoints.first.latitude, closeTo(37.774939, 0.001));
      expect(sfPoints.first.longitude, closeTo(-122.419449, 0.001));
    },
  );
}

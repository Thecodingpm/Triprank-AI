/// Chunk 4 — Unit tests for DriveActivityEvent domain model.
///
/// These tests run purely on the Dart VM (no platform channels required).
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/core/tracking/drive_activity_event.dart';

void main() {
  group('DriveActivityEvent.fromMap()', () {
    test('parses inVehicle with high confidence correctly', () {
      final now = DateTime.now().millisecondsSinceEpoch;
      final event = DriveActivityEvent.fromMap({
        'type': 'inVehicle',
        'confidence': 85,
        'timestamp': now,
      });

      expect(event.type, DriveActivityType.inVehicle);
      expect(event.confidence, 85);
      expect(event.timestamp.millisecondsSinceEpoch, closeTo(now, 5));
    });

    test('parses notInVehicle correctly', () {
      final event = DriveActivityEvent.fromMap({
        'type': 'notInVehicle',
        'confidence': 90,
        'timestamp': 0,
      });

      expect(event.type, DriveActivityType.notInVehicle);
    });

    test('defaults to uncertain for unknown type string', () {
      final event = DriveActivityEvent.fromMap({
        'type': 'cycling',
        'confidence': 60,
      });

      expect(event.type, DriveActivityType.uncertain);
    });

    test('clamps confidence below 0 to 0', () {
      final event = DriveActivityEvent.fromMap({
        'type': 'inVehicle',
        'confidence': -10,
      });
      expect(event.confidence, 0);
    });

    test('clamps confidence above 100 to 100', () {
      final event = DriveActivityEvent.fromMap({
        'type': 'inVehicle',
        'confidence': 150,
      });
      expect(event.confidence, 100);
    });

    test('defaults timestamp to now when absent', () {
      final before = DateTime.now().millisecondsSinceEpoch;
      final event = DriveActivityEvent.fromMap({
        'type': 'uncertain',
        'confidence': 30,
        // no 'timestamp' key
      });
      final after = DateTime.now().millisecondsSinceEpoch;

      expect(
        event.timestamp.millisecondsSinceEpoch,
        inInclusiveRange(before, after),
      );
    });

    test('handles null values gracefully', () {
      final event = DriveActivityEvent.fromMap({
        'type': null,
        'confidence': null,
        'timestamp': null,
      });

      expect(event.type, DriveActivityType.uncertain);
      expect(event.confidence, 0);
    });
  });

  group('DriveActivityType enum', () {
    test('all three variants are distinct', () {
      expect(DriveActivityType.values.length, 3);
      expect(
        DriveActivityType.inVehicle,
        isNot(DriveActivityType.notInVehicle),
      );
      expect(DriveActivityType.inVehicle, isNot(DriveActivityType.uncertain));
      expect(
        DriveActivityType.notInVehicle,
        isNot(DriveActivityType.uncertain),
      );
    });
  });

  group('DriveActivityEvent.toString()', () {
    test('produces readable output', () {
      final event = DriveActivityEvent(
        type: DriveActivityType.inVehicle,
        confidence: 85,
        timestamp: DateTime(2025, 1, 15, 12, 0, 0),
      );

      final str = event.toString();
      expect(str, contains('inVehicle'));
      expect(str, contains('85'));
      expect(str, contains('2025'));
    });
  });
}

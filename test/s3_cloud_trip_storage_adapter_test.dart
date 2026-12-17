import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/trips/data/s3_cloud_trip_storage_adapter.dart';

void main() {
  group('tripIdFromRouteStoragePath', () {
    test('extracts the trip id from a well-formed path', () {
      expect(
        tripIdFromRouteStoragePath(
          'users/abc123/trips/trip-uuid-456/route.polyline',
        ),
        'trip-uuid-456',
      );
    });

    test('throws on a path missing the route.polyline suffix', () {
      expect(
        () => tripIdFromRouteStoragePath('users/abc123/trips/trip-uuid-456'),
        throwsArgumentError,
      );
    });

    test('throws on an unrelated path', () {
      expect(
        () => tripIdFromRouteStoragePath('some/other/path.txt'),
        throwsArgumentError,
      );
    });
  });
}

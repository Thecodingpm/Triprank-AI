import 'package:flutter_test/flutter_test.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/maps/presentation/vehicle_motion_interpolator.dart';

void main() {
  group('VehicleMotionInterpolator', () {
    test('moves position, speed, and bearing on one progress value', () {
      const begin = MapVehicleState(
        position: MapCoordinate(51.5000, -0.1200),
        bearing: 350,
        speedKmh: 20,
      );
      const end = MapVehicleState(
        position: MapCoordinate(51.5010, -0.1180),
        bearing: 10,
        speedKmh: 40,
      );

      final middle = VehicleMotionInterpolator.interpolate(begin, end, 0.5);

      expect(middle.position.latitude, closeTo(51.5005, 0.00001));
      expect(middle.position.longitude, closeTo(-0.1190, 0.00001));
      expect(middle.bearing, closeTo(0, 0.001));
      expect(middle.speedKmh, 30);
    });

    test('returns exact endpoints', () {
      const begin = MapCoordinate(33.6844, 73.0479);
      const end = MapCoordinate(33.7000, 73.0600);

      expect(
        VehicleMotionInterpolator.interpolateCoordinate(begin, end, 0),
        begin,
      );
      expect(
        VehicleMotionInterpolator.interpolateCoordinate(begin, end, 1),
        end,
      );
    });

    test('crosses the antimeridian without a world-width jump', () {
      const begin = MapCoordinate(10, 179.9);
      const end = MapCoordinate(10, -179.9);
      final middle = VehicleMotionInterpolator.interpolateCoordinate(
        begin,
        end,
        0.5,
      );

      expect(middle.longitude.abs(), closeTo(180, 0.01));
    });
  });
}

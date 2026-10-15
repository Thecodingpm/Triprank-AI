import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:trip_pulse_ai/ui/demo_trip/demo_trip_screen.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';

void main() {
  test('demo toggle is temporary and can be cleared', () {
    final container = ProviderContainer();
    expect(container.read(demoTripEnabledProvider), false);
    container.read(demoTripEnabledProvider.notifier).state = true;
    expect(container.read(demoTripEnabledProvider), true);
    container.read(demoTripEnabledProvider.notifier).state = false;
    expect(container.read(demoTripEnabledProvider), false);
    container.dispose();
    final fresh = ProviderContainer();
    expect(fresh.read(demoTripEnabledProvider), false);
    fresh.dispose();
  });
  test('demo route, elapsed time and distance agree', () {
    final trip = createDemoTrip();
    expect(trip.id, 'local-demo-only');
    expect(trip.route.length, greaterThan(100));
    expect(
      trip.endTime!.difference(trip.startTime),
      const Duration(minutes: 8),
    );
    expect(trip.route.last.timestamp, trip.endTime);
    var meters = 0.0;
    const distance = Distance();
    for (var i = 1; i < trip.route.length; i++) {
      final a = trip.route[i - 1];
      final b = trip.route[i];
      meters += distance(
        LatLng(a.latitude, a.longitude),
        LatLng(b.latitude, b.longitude),
      );
      expect(b.timestamp.isAfter(a.timestamp), isTrue);
    }
    expect(meters / 1000, closeTo(trip.distanceKm, 0.05));
    expect(
      trip.analytics!.avgSpeedKmh,
      closeTo(trip.distanceKm / (8 / 60), 0.01),
    );
    expect(
      const UnitState(
        system: UnitSystem.imperial,
      ).formatDistance(trip.distanceKm),
      '1.7 mi',
    );
    expect(() => trip.route.clear(), throwsUnsupportedError);
  });

  test(
    'createDemoTrips returns 5 distinct sample trips with valid analytics',
    () {
      final trips = createDemoTrips();
      expect(trips.length, 5);
      final score = createDemoScore();
      expect(score.totalTrips, 5);
      expect(score.overallScore, 90);
      expect(score.streak, 4);
      expect(
        score.totalDistanceKm,
        closeTo(
          trips.fold<double>(0, (sum, trip) => sum + trip.distanceKm),
          0.001,
        ),
      );

      final ids = <String>{};
      for (final t in trips) {
        expect(ids.add(t.id), isTrue, reason: 'Trip IDs must be unique');
        expect(t.route.length, greaterThan(10));
        expect(t.analytics, isNotNull);
        expect(t.analytics!.overallScore, greaterThan(80));
        expect(t.distanceKm, greaterThan(1.0));
        expect(t.duration.inMinutes, greaterThan(5));
        var routeMeters = 0.0;
        const measure = Distance();
        for (var i = 1; i < t.route.length; i++) {
          final a = t.route[i - 1];
          final b = t.route[i];
          routeMeters += measure(
            LatLng(a.latitude, a.longitude),
            LatLng(b.latitude, b.longitude),
          );
        }
        expect(routeMeters / 1000, closeTo(t.distanceKm, 0.05));
        expect(
          t.analytics!.avgSpeedKmh,
          closeTo(t.distanceKm / (t.duration.inMinutes / 60), 0.001),
        );
      }
    },
  );
}

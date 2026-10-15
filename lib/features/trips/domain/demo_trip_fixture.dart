import 'package:latlong2/latlong.dart';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/gps/models/gps_point.dart';
import 'package:trip_pulse_ai/features/driver_score/viewmodel/driver_score_viewmodel.dart';
import 'package:trip_pulse_ai/features/maps/domain/map_models.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'demo_road_routes.dart';

/// Road geometry retrieved from Mapbox Directions, not invented waypoints.
/// Timing and scores are sample values, not measurements from a real driver.
/// These fixtures stay in memory and never enter the user's trip repository.
abstract final class DemoTripFixture {
  static final DateTime latestDriveStart = DateTime(2026, 10, 10, 9);
  static Trip get defaultDemoTrip => createDemoTrip();
  static Trip createDemoTrip() => _buildTrip(0);
  static List<Trip> get sampleDrives =>
      List.unmodifiable(List.generate(5, _buildTrip));
  static DriverScoreState get demoScore => DriverScoreState(
    overallScore: 90,
    totalTrips: 5,
    totalDistanceKm: demoRoadDistancesKm.fold(0, (sum, value) => sum + value),
    streak: 4,
    isLoading: false,
  );
  static const _names = [
    'Market Street to Nob Hill',
    'Embarcadero to Marina',
    'Castro to Twin Peaks',
    'Pacific Heights to Presidio',
    'Mission to Financial District',
  ];
  static const _minutes = [8, 14, 21, 16, 12];
  static const _scores = [86.0, 92.0, 88.0, 94.0, 90.0];
  static Trip _buildTrip(int index) {
    final starts = [
      latestDriveStart,
      DateTime(2026, 10, 9, 17, 30),
      DateTime(2026, 10, 8, 14, 15),
      DateTime(2026, 10, 8, 8, 10),
      DateTime(2026, 10, 7, 18),
    ];
    final start = starts[index];
    final duration = Duration(minutes: _minutes[index]);
    final coords = demoRoadRoutes[index];
    final km = demoRoadDistancesKm[index];
    final speed = km / (_minutes[index] / 60);
    // Place sample timestamps by traveled distance, rather than vertex count.
    const measure = Distance();
    final cumulative = <double>[0];
    for (var i = 1; i < coords.length; i++) {
      cumulative.add(cumulative.last + measure(coords[i - 1], coords[i]));
    }
    final route = List<GpsPoint>.unmodifiable(
      List.generate(
        coords.length,
        (i) => GpsPoint(
          latitude: coords[i].latitude,
          longitude: coords[i].longitude,
          altitude: 0,
          speed: speed / 3.6,
          heading: 0,
          accuracy: 5,
          timestamp: start.add(
            Duration(
              microseconds:
                  (duration.inMicroseconds * cumulative[i] / cumulative.last)
                      .round(),
            ),
          ),
        ),
      ),
    );
    return Trip(
      id: index == 0 ? 'local-demo-only' : 'local-demo-${index + 1}',
      name: _names[index],
      startTime: start,
      endTime: start.add(duration),
      status: TripStatus.completed,
      route: route,
      events: const [],
      startAddress: _names[index].split(' to ').first,
      endAddress: _names[index].split(' to ').last,
      analytics: TripAnalytics.empty.copyWith(
        overallScore: _scores[index],
        totalDistanceKm: km,
        totalDuration: duration,
        avgSpeedKmh: speed,
        maxSpeedKmh: speed,
        grade: 'A',
      ),
    );
  }

  static List<MapCoordinate> extractRoute(Trip trip) => trip.route
      .where(
        (p) =>
            p.latitude.isFinite &&
            p.longitude.isFinite &&
            p.latitude.abs() <= 90 &&
            p.longitude.abs() <= 180,
      )
      .map((p) => MapCoordinate(p.latitude, p.longitude))
      .toList(growable: false);
}

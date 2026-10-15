import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';

class NightDrivingData {
  final int dayTrips;
  final int nightTrips;
  final double dayAvgScore;
  final double nightAvgScore;
  final double dayAvgDistance;
  final double nightAvgDistance;
  final int dayTotalEvents;
  final int nightTotalEvents;
  final Map<String, int> dayEventBreakdown;
  final Map<String, int> nightEventBreakdown;

  const NightDrivingData({
    required this.dayTrips,
    required this.nightTrips,
    required this.dayAvgScore,
    required this.nightAvgScore,
    required this.dayAvgDistance,
    required this.nightAvgDistance,
    required this.dayTotalEvents,
    required this.nightTotalEvents,
    required this.dayEventBreakdown,
    required this.nightEventBreakdown,
  });

  static const empty = NightDrivingData(
    dayTrips: 0,
    nightTrips: 0,
    dayAvgScore: 0,
    nightAvgScore: 0,
    dayAvgDistance: 0,
    nightAvgDistance: 0,
    dayTotalEvents: 0,
    nightTotalEvents: 0,
    dayEventBreakdown: {},
    nightEventBreakdown: {},
  );
}

class NightDrivingService {
  final TripRepository _repo;

  NightDrivingService(this._repo);

  /// Trips starting between 8PM-6AM are classified as "night".
  bool _isNightTrip(Trip trip) {
    final hour = trip.startTime.hour;
    return hour >= 20 || hour < 6;
  }

  Future<NightDrivingData> analyze() async {
    final trips = await _repo.getAllTrips();
    if (trips.isEmpty) return NightDrivingData.empty;

    final dayTrips = trips.where((t) => !_isNightTrip(t)).toList();
    final nightTrips = trips.where((t) => _isNightTrip(t)).toList();

    return NightDrivingData(
      dayTrips: dayTrips.length,
      nightTrips: nightTrips.length,
      dayAvgScore: _avgScore(dayTrips),
      nightAvgScore: _avgScore(nightTrips),
      dayAvgDistance: _avgDistance(dayTrips),
      nightAvgDistance: _avgDistance(nightTrips),
      dayTotalEvents: _totalEvents(dayTrips),
      nightTotalEvents: _totalEvents(nightTrips),
      dayEventBreakdown: _eventBreakdown(dayTrips),
      nightEventBreakdown: _eventBreakdown(nightTrips),
    );
  }

  double _avgScore(List<Trip> trips) {
    final scored = trips.where((t) => t.analytics != null).toList();
    if (scored.isEmpty) return 0;
    return scored
            .map((t) => t.analytics!.overallScore)
            .reduce((a, b) => a + b) /
        scored.length;
  }

  double _avgDistance(List<Trip> trips) {
    final scored = trips.where((t) => t.analytics != null).toList();
    if (scored.isEmpty) return 0;
    return scored
            .map((t) => t.analytics!.totalDistanceKm)
            .reduce((a, b) => a + b) /
        scored.length;
  }

  int _totalEvents(List<Trip> trips) {
    int total = 0;
    for (final t in trips) {
      if (t.analytics == null) continue;
      final a = t.analytics!;
      total +=
          a.harshBrakingCount +
          a.harshAccelerationCount +
          a.sharpTurnCount +
          a.speedingCount +
          a.phoneUsageCount;
    }
    return total;
  }

  Map<String, int> _eventBreakdown(List<Trip> trips) {
    final map = <String, int>{};
    for (final t in trips) {
      if (t.analytics == null) continue;
      final a = t.analytics!;
      _add(map, 'Harsh Braking', a.harshBrakingCount);
      _add(map, 'Hard Acceleration', a.harshAccelerationCount);
      _add(map, 'Sharp Turns', a.sharpTurnCount);
      _add(map, 'Speeding', a.speedingCount);
      _add(map, 'Phone Usage', a.phoneUsageCount);
    }
    return map;
  }

  void _add(Map<String, int> map, String key, int value) {
    if (value > 0) map[key] = (map[key] ?? 0) + value;
  }
}

final nightDrivingServiceProvider = Provider((ref) {
  return NightDrivingService(ref.watch(tripRepositoryProvider));
});

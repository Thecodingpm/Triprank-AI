import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class NightDrivingReport {
  final int totalNightTrips;
  final int totalDayTrips;
  final double nightAvgScore;
  final double dayAvgScore;
  final double nightTotalDistanceKm;
  final double dayTotalDistanceKm;
  final Duration nightTotalDuration;
  final Duration dayTotalDuration;
  final int nightEventCount;
  final int dayEventCount;
  final double nightEventsPerKm;
  final double dayEventsPerKm;
  final List<String> nightInsights;

  const NightDrivingReport({
    required this.totalNightTrips,
    required this.totalDayTrips,
    required this.nightAvgScore,
    required this.dayAvgScore,
    required this.nightTotalDistanceKm,
    required this.dayTotalDistanceKm,
    required this.nightTotalDuration,
    required this.dayTotalDuration,
    required this.nightEventCount,
    required this.dayEventCount,
    required this.nightEventsPerKm,
    required this.dayEventsPerKm,
    required this.nightInsights,
  });
}

class NightDrivingEngine {
  static const _nightStartHour = 20; // 8 PM
  static const _nightEndHour = 6; // 6 AM

  static bool _isNightTrip(Trip trip) {
    final hour = trip.startTime.hour;
    return hour >= _nightStartHour || hour < _nightEndHour;
  }

  NightDrivingReport analyze(List<Trip> trips) {
    final completed = trips
        .where((t) => t.status == TripStatus.completed && t.analytics != null)
        .toList();

    final nightTrips = completed.where(_isNightTrip).toList();
    final dayTrips = completed.where((t) => !_isNightTrip(t)).toList();

    final nightScores = nightTrips
        .map((t) => t.analytics!.overallScore)
        .toList();
    final dayScores = dayTrips.map((t) => t.analytics!.overallScore).toList();

    final nightAvg = nightScores.isEmpty
        ? 0.0
        : nightScores.reduce((a, b) => a + b) / nightScores.length;
    final dayAvg = dayScores.isEmpty
        ? 0.0
        : dayScores.reduce((a, b) => a + b) / dayScores.length;

    final nightDist = nightTrips.fold<double>(
      0,
      (s, t) => s + t.analytics!.totalDistanceKm,
    );
    final dayDist = dayTrips.fold<double>(
      0,
      (s, t) => s + t.analytics!.totalDistanceKm,
    );

    final nightDurMs = nightTrips.fold<int>(
      0,
      (s, t) => s + t.analytics!.totalDuration.inMilliseconds,
    );
    final dayDurMs = dayTrips.fold<int>(
      0,
      (s, t) => s + t.analytics!.totalDuration.inMilliseconds,
    );

    final nightEvents = nightTrips.fold<int>(0, (s, t) {
      final a = t.analytics!;
      return s +
          a.harshBrakingCount +
          a.harshAccelerationCount +
          a.sharpTurnCount +
          a.speedingCount;
    });
    final dayEvents = dayTrips.fold<int>(0, (s, t) {
      final a = t.analytics!;
      return s +
          a.harshBrakingCount +
          a.harshAccelerationCount +
          a.sharpTurnCount +
          a.speedingCount;
    });

    final nightPerKm = nightDist > 0 ? nightEvents / nightDist : 0.0;
    final dayPerKm = dayDist > 0 ? dayEvents / dayDist : 0.0;

    final insights = <String>[];
    if (nightTrips.isNotEmpty && dayTrips.isNotEmpty) {
      final diff = nightAvg - dayAvg;
      if (diff < -10) {
        insights.add(
          'Your night driving score is ${(-diff).toStringAsFixed(0)} points lower than daytime. Reduce speed at night for better visibility.',
        );
      } else if (diff > 5) {
        insights.add(
          'Great job! Your night driving is actually ${diff.toStringAsFixed(0)} points higher than daytime.',
        );
      } else {
        insights.add(
          'Your night and day driving scores are comparable. Consistent driving!',
        );
      }

      if (nightPerKm > dayPerKm * 1.5) {
        insights.add(
          'You have ${nightPerKm.toStringAsFixed(1)} events/km at night vs ${dayPerKm.toStringAsFixed(1)} during the day. Extra caution needed after dark.',
        );
      }
    }

    if (nightTrips.isEmpty) {
      insights.add(
        'No night trips recorded yet. Drive after 8 PM to see your night analytics.',
      );
    }

    if (nightTrips.length > dayTrips.length) {
      insights.add(
        'You drive more at night (${nightTrips.length} trips) than during the day (${dayTrips.length}). Consider your fatigue levels.',
      );
    }

    return NightDrivingReport(
      totalNightTrips: nightTrips.length,
      totalDayTrips: dayTrips.length,
      nightAvgScore: nightAvg,
      dayAvgScore: dayAvg,
      nightTotalDistanceKm: nightDist,
      dayTotalDistanceKm: dayDist,
      nightTotalDuration: Duration(milliseconds: nightDurMs),
      dayTotalDuration: Duration(milliseconds: dayDurMs),
      nightEventCount: nightEvents,
      dayEventCount: dayEvents,
      nightEventsPerKm: nightPerKm,
      dayEventsPerKm: dayPerKm,
      nightInsights: insights,
    );
  }
}

final nightDrivingEngineProvider = Provider<NightDrivingEngine>((ref) {
  return NightDrivingEngine();
});

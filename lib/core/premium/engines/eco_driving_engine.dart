import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class EcoDrivingReport {
  final double ecoScore; // 0-100
  final String ecoGrade;
  final double accelerationEcoScore;
  final double speedConsistencyScore;
  final double idleScore;
  final double brakingEfficiencyScore;
  final double estimatedCo2Saved; // kg compared to aggressive driving
  final int ecoFriendlyTrips; // trips scoring 80+ eco
  final int totalTrips;
  final List<EcoTrendPoint> trendData;
  final List<String> ecoTips;

  const EcoDrivingReport({
    required this.ecoScore,
    required this.ecoGrade,
    required this.accelerationEcoScore,
    required this.speedConsistencyScore,
    required this.idleScore,
    required this.brakingEfficiencyScore,
    required this.estimatedCo2Saved,
    required this.ecoFriendlyTrips,
    required this.totalTrips,
    required this.trendData,
    required this.ecoTips,
  });
}

class EcoTrendPoint {
  final DateTime date;
  final double ecoScore;

  const EcoTrendPoint({required this.date, required this.ecoScore});
}

class EcoDrivingEngine {
  // CO2 emission factor: ~2.3 kg CO2 per liter of gasoline
  static const _co2PerLiter = 2.3;
  // Aggressive driving baseline: ~12 L/100km
  static const _aggressiveBaseline = 12.0;

  EcoDrivingReport analyze(List<Trip> trips) {
    final completed =
        trips
            .where(
              (t) => t.status == TripStatus.completed && t.analytics != null,
            )
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));

    if (completed.isEmpty) {
      return const EcoDrivingReport(
        ecoScore: 0,
        ecoGrade: '-',
        accelerationEcoScore: 0,
        speedConsistencyScore: 0,
        idleScore: 0,
        brakingEfficiencyScore: 0,
        estimatedCo2Saved: 0,
        ecoFriendlyTrips: 0,
        totalTrips: 0,
        trendData: [],
        ecoTips: ['Start driving to track your eco score!'],
      );
    }

    // Per-trip eco scores
    final tripEcoScores = <double>[];
    final accelScores = <double>[];
    final speedScores = <double>[];
    final idleScores = <double>[];
    final brakeScores = <double>[];
    final trendData = <EcoTrendPoint>[];
    double totalDistKm = 0;
    double totalFuelEstimate = 0;

    for (final trip in completed) {
      final a = trip.analytics!;

      // Acceleration eco: penalize harsh accelerations
      final accelPenalty = (a.harshAccelerationCount * 8.0).clamp(0.0, 60.0);
      final accelEco = (100.0 - accelPenalty).clamp(0.0, 100.0);
      accelScores.add(accelEco);

      // Speed consistency: based on speed score from analytics
      speedScores.add(a.speedScore);

      // Idle score: derived from fuel efficiency vs distance ratio
      final idleEco = a.fuelEfficiencyEstimate > 0
          ? ((1 - (a.fuelEfficiencyEstimate - 5) / 15) * 100).clamp(0.0, 100.0)
          : 70.0;
      idleScores.add(idleEco);

      // Braking efficiency: fewer harsh brakes = more eco
      final brakePenalty = (a.harshBrakingCount * 6.0).clamp(0.0, 50.0);
      final brakeEco = (100.0 - brakePenalty).clamp(0.0, 100.0);
      brakeScores.add(brakeEco);

      // Composite eco score
      final tripEco =
          (accelEco * 0.3 +
                  a.speedScore * 0.25 +
                  idleEco * 0.2 +
                  brakeEco * 0.25)
              .clamp(0.0, 100.0);
      tripEcoScores.add(tripEco);

      trendData.add(EcoTrendPoint(date: trip.startTime, ecoScore: tripEco));

      totalDistKm += a.totalDistanceKm;
      totalFuelEstimate += a.fuelEfficiencyEstimate * a.totalDistanceKm / 100;
    }

    final avgEco = tripEcoScores.reduce((a, b) => a + b) / tripEcoScores.length;
    final avgAccel = accelScores.reduce((a, b) => a + b) / accelScores.length;
    final avgSpeed = speedScores.reduce((a, b) => a + b) / speedScores.length;
    final avgIdle = idleScores.reduce((a, b) => a + b) / idleScores.length;
    final avgBrake = brakeScores.reduce((a, b) => a + b) / brakeScores.length;

    // CO2 saved compared to aggressive driving baseline
    final aggressiveFuel = totalDistKm * _aggressiveBaseline / 100;
    final co2Saved = ((aggressiveFuel - totalFuelEstimate) * _co2PerLiter)
        .clamp(0.0, double.infinity);

    final ecoFriendly = tripEcoScores.where((s) => s >= 80).length;

    // Tips
    final tips = <String>[];
    if (avgAccel < 70) {
      tips.add(
        'Gentler acceleration can reduce emissions by up to 30%. Build speed gradually.',
      );
    }
    if (avgBrake < 70) {
      tips.add(
        'Anticipate stops to avoid hard braking. Coasting saves fuel and reduces wear.',
      );
    }
    if (avgSpeed < 70) {
      tips.add(
        'Maintain a consistent cruising speed. Use cruise control on highways.',
      );
    }
    if (avgIdle < 70) {
      tips.add(
        'Turn off your engine if stopped for more than 30 seconds to save fuel.',
      );
    }
    if (co2Saved > 0) {
      tips.add(
        'You\'ve saved an estimated ${co2Saved.toStringAsFixed(1)} kg of CO₂ vs aggressive driving!',
      );
    }
    if (tips.isEmpty) {
      tips.add(
        'Excellent eco driving! You\'re minimizing your carbon footprint.',
      );
    }

    return EcoDrivingReport(
      ecoScore: avgEco,
      ecoGrade: _gradeEco(avgEco),
      accelerationEcoScore: avgAccel,
      speedConsistencyScore: avgSpeed,
      idleScore: avgIdle,
      brakingEfficiencyScore: avgBrake,
      estimatedCo2Saved: co2Saved,
      ecoFriendlyTrips: ecoFriendly,
      totalTrips: completed.length,
      trendData: trendData,
      ecoTips: tips,
    );
  }

  String _gradeEco(double score) {
    if (score >= 90) return 'A+';
    if (score >= 80) return 'A';
    if (score >= 70) return 'B+';
    if (score >= 60) return 'B';
    if (score >= 50) return 'C';
    if (score >= 40) return 'D';
    return 'F';
  }
}

final ecoDrivingEngineProvider = Provider<EcoDrivingEngine>((ref) {
  return EcoDrivingEngine();
});

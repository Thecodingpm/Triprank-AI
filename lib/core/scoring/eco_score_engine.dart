import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

class EcoScoreData {
  final double ecoScore; // 0-100
  final String ecoGrade; // A+ to F
  final double smoothAccelScore;
  final double consistentSpeedScore;
  final double moderateSpeedScore;
  final double brakingEfficiencyScore;
  final double estimatedCO2SavedKg;
  final List<String> tips;
  final List<double> recentEcoScores;

  const EcoScoreData({
    required this.ecoScore,
    required this.ecoGrade,
    required this.smoothAccelScore,
    required this.consistentSpeedScore,
    required this.moderateSpeedScore,
    required this.brakingEfficiencyScore,
    required this.estimatedCO2SavedKg,
    required this.tips,
    required this.recentEcoScores,
  });

  static const empty = EcoScoreData(
    ecoScore: 0,
    ecoGrade: '-',
    smoothAccelScore: 0,
    consistentSpeedScore: 0,
    moderateSpeedScore: 0,
    brakingEfficiencyScore: 0,
    estimatedCO2SavedKg: 0,
    tips: [],
    recentEcoScores: [],
  );
}

class EcoScoreEngine {
  final TripRepository _repo;

  EcoScoreEngine(this._repo);

  Future<EcoScoreData> compute() async {
    final trips = await _repo.getAllTrips();
    if (trips.isEmpty) return EcoScoreData.empty;

    final scored = trips.where((t) => t.analytics != null).toList();
    if (scored.isEmpty) return EcoScoreData.empty;

    double totalSmooth = 0;
    double totalConsistent = 0;
    double totalModerate = 0;
    double totalBraking = 0;
    double totalCO2Saved = 0;
    final ecoScores = <double>[];

    for (final trip in scored) {
      final a = trip.analytics!;

      // Smooth acceleration: fewer harsh accels = better eco
      final smoothAccel = (100 - a.harshAccelerationCount * 8.0).clamp(
        0.0,
        100.0,
      );

      // Consistent speed: low speed variance = better eco
      // Use smoothness score as proxy
      final consistent = a.smoothnessScore;

      // Moderate speed: 40-80 km/h is optimal for fuel
      double moderateSpeed;
      if (a.avgSpeedKmh >= 40 && a.avgSpeedKmh <= 80) {
        moderateSpeed = 100.0;
      } else if (a.avgSpeedKmh < 40) {
        moderateSpeed = (a.avgSpeedKmh / 40 * 100).clamp(0.0, 100.0);
      } else {
        moderateSpeed = (100 - (a.avgSpeedKmh - 80) * 1.5).clamp(0.0, 100.0);
      }

      // Braking efficiency: fewer harsh brakes = smoother stops
      final brakingEff =
          (100 - a.harshBrakingCount * 6.0 - a.suddenStopCount * 10.0).clamp(
            0.0,
            100.0,
          );

      totalSmooth += smoothAccel;
      totalConsistent += consistent;
      totalModerate += moderateSpeed;
      totalBraking += brakingEff;

      // Eco score for this trip
      final tripEco =
          (smoothAccel * 0.3 +
                  consistent * 0.25 +
                  moderateSpeed * 0.25 +
                  brakingEff * 0.2)
              .clamp(0.0, 100.0);
      ecoScores.add(tripEco);

      // CO2 estimate: baseline car emits ~120g/km
      // Better eco score = less CO2 vs baseline
      final savedPerKm = (tripEco / 100) * 30; // g/km saved vs bad driving
      totalCO2Saved += (savedPerKm * a.totalDistanceKm) / 1000; // convert to kg
    }

    final n = scored.length.toDouble();
    final avgSmooth = totalSmooth / n;
    final avgConsistent = totalConsistent / n;
    final avgModerate = totalModerate / n;
    final avgBraking = totalBraking / n;
    final overallEco =
        (avgSmooth * 0.3 +
                avgConsistent * 0.25 +
                avgModerate * 0.25 +
                avgBraking * 0.2)
            .clamp(0.0, 100.0);

    return EcoScoreData(
      ecoScore: overallEco,
      ecoGrade: _toGrade(overallEco),
      smoothAccelScore: avgSmooth,
      consistentSpeedScore: avgConsistent,
      moderateSpeedScore: avgModerate,
      brakingEfficiencyScore: avgBraking,
      estimatedCO2SavedKg: totalCO2Saved,
      tips: _generateTips(avgSmooth, avgConsistent, avgModerate, avgBraking),
      recentEcoScores: ecoScores.length > 10
          ? ecoScores.sublist(ecoScores.length - 10)
          : ecoScores,
    );
  }

  List<String> _generateTips(
    double accel,
    double consistent,
    double moderate,
    double braking,
  ) {
    final tips = <String>[];
    if (accel < 70) {
      tips.add('Accelerate more gently — smooth starts save fuel');
    }
    if (consistent < 70) {
      tips.add('Maintain a steady speed — avoid frequent speed changes');
    }
    if (moderate < 70) {
      tips.add('Stay in the 40-80 km/h range for optimal efficiency');
    }
    if (braking < 70) {
      tips.add('Anticipate stops — gradual braking reduces waste');
    }
    if (tips.isEmpty) tips.add('Great eco-driving! Keep up the smooth habits');
    return tips;
  }

  String _toGrade(double score) {
    if (score >= 95) return 'A+';
    if (score >= 85) return 'A';
    if (score >= 78) return 'B+';
    if (score >= 70) return 'B';
    if (score >= 60) return 'C';
    if (score >= 50) return 'D';
    return 'F';
  }
}

final ecoScoreEngineProvider = Provider((ref) {
  return EcoScoreEngine(ref.watch(tripRepositoryProvider));
});

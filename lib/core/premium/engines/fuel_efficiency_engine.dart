import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

class FuelEfficiencyReport {
  final double averageFuelEfficiency; // L/100km
  final double bestFuelEfficiency;
  final double worstFuelEfficiency;
  final double totalEstimatedFuelUsed; // liters
  final double totalDistanceKm;
  final List<FuelTrendPoint> trendData;
  final double estimatedMonthlyCost;
  final List<String> savingTips;
  final String efficiencyGrade;

  const FuelEfficiencyReport({
    required this.averageFuelEfficiency,
    required this.bestFuelEfficiency,
    required this.worstFuelEfficiency,
    required this.totalEstimatedFuelUsed,
    required this.totalDistanceKm,
    required this.trendData,
    required this.estimatedMonthlyCost,
    required this.savingTips,
    required this.efficiencyGrade,
  });
}

class FuelTrendPoint {
  final DateTime date;
  final double fuelEfficiency;
  final double distanceKm;

  const FuelTrendPoint({
    required this.date,
    required this.fuelEfficiency,
    required this.distanceKm,
  });
}

class FuelEfficiencyEngine {
  static const _fuelPricePerLiter = 1.50; // default USD estimate

  FuelEfficiencyReport analyze(List<Trip> trips) {
    final completed =
        trips
            .where(
              (t) => t.status == TripStatus.completed && t.analytics != null,
            )
            .toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));

    if (completed.isEmpty) {
      return const FuelEfficiencyReport(
        averageFuelEfficiency: 0,
        bestFuelEfficiency: 0,
        worstFuelEfficiency: 0,
        totalEstimatedFuelUsed: 0,
        totalDistanceKm: 0,
        trendData: [],
        estimatedMonthlyCost: 0,
        savingTips: ['Start driving to track fuel efficiency!'],
        efficiencyGrade: '-',
      );
    }

    final efficiencies = completed
        .map((t) => t.analytics!.fuelEfficiencyEstimate)
        .where((e) => e > 0)
        .toList();

    if (efficiencies.isEmpty) {
      return const FuelEfficiencyReport(
        averageFuelEfficiency: 0,
        bestFuelEfficiency: 0,
        worstFuelEfficiency: 0,
        totalEstimatedFuelUsed: 0,
        totalDistanceKm: 0,
        trendData: [],
        estimatedMonthlyCost: 0,
        savingTips: ['More data needed for fuel analysis.'],
        efficiencyGrade: '-',
      );
    }

    efficiencies.sort();
    final avg = efficiencies.reduce((a, b) => a + b) / efficiencies.length;
    final best = efficiencies.first; // lower is better
    final worst = efficiencies.last;

    final totalDist = completed.fold<double>(
      0,
      (s, t) => s + t.analytics!.totalDistanceKm,
    );
    final totalFuel = totalDist > 0 ? (avg * totalDist / 100) : 0.0;

    // Monthly projection
    final daySpan = completed.last.startTime
        .difference(completed.first.startTime)
        .inDays
        .clamp(1, 365);
    final dailyDist = totalDist / daySpan;
    final monthlyDist = dailyDist * 30;
    final monthlyCost = (avg * monthlyDist / 100) * _fuelPricePerLiter;

    // Trend data
    final trendData = <FuelTrendPoint>[];
    for (final trip in completed) {
      final eff = trip.analytics!.fuelEfficiencyEstimate;
      if (eff > 0) {
        trendData.add(
          FuelTrendPoint(
            date: trip.startTime,
            fuelEfficiency: eff,
            distanceKm: trip.analytics!.totalDistanceKm,
          ),
        );
      }
    }

    // Saving tips
    final tips = <String>[];
    if (avg > 10) {
      tips.add(
        'Your average ${avg.toStringAsFixed(1)} L/100km is high. Avoid rapid acceleration to save up to 20% fuel.',
      );
    } else if (avg > 7) {
      tips.add(
        'Average efficiency: ${avg.toStringAsFixed(1)} L/100km. Maintaining steady speed can improve this further.',
      );
    } else {
      tips.add(
        'Excellent efficiency at ${avg.toStringAsFixed(1)} L/100km! Keep up the smooth driving.',
      );
    }

    if (worst > avg * 1.5) {
      tips.add(
        'Your worst trip used ${worst.toStringAsFixed(1)} L/100km. Check for aggressive driving patterns on those trips.',
      );
    }

    tips.add(
      'Estimated monthly fuel cost: \$${monthlyCost.toStringAsFixed(2)}. Improving by 1 L/100km saves \$${(monthlyDist / 100 * _fuelPricePerLiter).toStringAsFixed(2)}/month.',
    );

    final grade = _gradeEfficiency(avg);

    return FuelEfficiencyReport(
      averageFuelEfficiency: avg,
      bestFuelEfficiency: best,
      worstFuelEfficiency: worst,
      totalEstimatedFuelUsed: totalFuel,
      totalDistanceKm: totalDist,
      trendData: trendData,
      estimatedMonthlyCost: monthlyCost,
      savingTips: tips,
      efficiencyGrade: grade,
    );
  }

  String _gradeEfficiency(double lPer100km) {
    if (lPer100km <= 5) return 'A+';
    if (lPer100km <= 6) return 'A';
    if (lPer100km <= 7) return 'B+';
    if (lPer100km <= 8) return 'B';
    if (lPer100km <= 10) return 'C';
    if (lPer100km <= 12) return 'D';
    return 'F';
  }
}

final fuelEfficiencyEngineProvider = Provider<FuelEfficiencyEngine>((ref) {
  return FuelEfficiencyEngine();
});

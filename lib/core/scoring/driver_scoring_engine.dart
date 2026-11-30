import 'dart:math';
import 'package:trip_pulse_ai/core/analytics/models/trip_analytics.dart';
import 'package:trip_pulse_ai/core/scoring/models/driver_score.dart';

/// Computes driver scores using the weighted formula:
///
/// ```
/// DriverScore = SmoothDriving × 0.40
///             + SafeBraking   × 0.25
///             + SmoothAccel   × 0.20
///             + Stability     × 0.15
/// ```
///
/// Each component is a 0-100 value drawn from [TripAnalytics] sub-scores.
class DriverScoringEngine {
  // ── Weights (must sum to 1.0) ──
  static const double _wSmooth = 0.40;
  static const double _wBraking = 0.25;
  static const double _wAccel = 0.20;
  static const double _wStability = 0.15;

  // ── Recency bias for overall score ──
  // Recent trips count more than older ones (exponential decay).
  static const double _recencyDecay = 0.92;

  // ─────────────────────────────────────────────────────────
  // Trip Score
  // ─────────────────────────────────────────────────────────

  /// Compute a single-trip score from its analytics.
  static TripScore computeTripScore(TripAnalytics analytics) {
    // Map analytics sub-scores to the four scoring pillars
    final smoothDriving = _smoothDrivingComponent(analytics);
    final safeBraking = _safeBrakingComponent(analytics);
    final smoothAccel = _smoothAccelComponent(analytics);
    final stability = analytics.stabilityScore.clamp(0.0, 100.0);

    final overall =
        (smoothDriving * _wSmooth +
                safeBraking * _wBraking +
                smoothAccel * _wAccel +
                stability * _wStability)
            .clamp(0.0, 100.0);

    return TripScore(
      smoothDriving: smoothDriving,
      safeBraking: safeBraking,
      smoothAcceleration: smoothAccel,
      stability: stability,
      overall: overall,
      grade: _scoreToGrade(overall),
      level: DriverLevel.fromScore(overall),
    );
  }

  // ─────────────────────────────────────────────────────────
  // Overall Driver Score
  // ─────────────────────────────────────────────────────────

  /// Aggregate trip scores into an overall driver score.
  ///
  /// [tripScores] should be ordered oldest-first. More recent trips
  /// are weighted higher via exponential decay.
  static DriverScore computeDriverScore(List<TripScore> tripScores) {
    if (tripScores.isEmpty) return DriverScore.empty;

    final n = tripScores.length;

    // ── Weighted averages with recency bias ──
    double totalWeight = 0;
    double wSmooth = 0, wBraking = 0, wAccel = 0, wStability = 0;
    double wOverall = 0;
    double bestTrip = 0, worstTrip = 100;

    for (int i = 0; i < n; i++) {
      // Exponential weight: latest trip (index n-1) gets weight 1.0,
      // each older trip decays by _recencyDecay.
      final weight = pow(_recencyDecay, (n - 1 - i).toDouble()).toDouble();
      totalWeight += weight;

      final ts = tripScores[i];
      wSmooth += ts.smoothDriving * weight;
      wBraking += ts.safeBraking * weight;
      wAccel += ts.smoothAcceleration * weight;
      wStability += ts.stability * weight;
      wOverall += ts.overall * weight;

      if (ts.overall > bestTrip) bestTrip = ts.overall;
      if (ts.overall < worstTrip) worstTrip = ts.overall;
    }

    final avgSmooth = wSmooth / totalWeight;
    final avgBraking = wBraking / totalWeight;
    final avgAccel = wAccel / totalWeight;
    final avgStability = wStability / totalWeight;
    final overall = wOverall / totalWeight;

    // ── Trend: compare last 5 trips vs prior 5 trips ──
    final trend = _computeTrend(tripScores);

    return DriverScore(
      overall: overall.clamp(0.0, 100.0),
      avgSmoothDriving: avgSmooth.clamp(0.0, 100.0),
      avgSafeBraking: avgBraking.clamp(0.0, 100.0),
      avgSmoothAcceleration: avgAccel.clamp(0.0, 100.0),
      avgStability: avgStability.clamp(0.0, 100.0),
      level: DriverLevel.fromScore(overall),
      tripCount: n,
      bestTripScore: bestTrip,
      worstTripScore: worstTrip,
      trend: trend,
    );
  }

  /// Convenience: compute overall driver score directly from trip analytics or trips.
  static DriverScore computeFromAnalytics(dynamic analyticsList) {
    final list = <TripAnalytics>[];
    if (analyticsList is Iterable) {
      for (final item in analyticsList) {
        if (item is TripAnalytics) {
          list.add(item);
        } else if (item != null && item.runtimeType.toString() == 'Trip') {
          final a = (item as dynamic).analytics;
          if (a is TripAnalytics) list.add(a);
        }
      }
    }
    final tripScores = list.map((a) => computeTripScore(a)).toList();
    return computeDriverScore(tripScores);
  }

  // ─────────────────────────────────────────────────────────
  // Component Mapping
  // ─────────────────────────────────────────────────────────

  /// SmoothDriving = blend of smoothnessScore + corneringScore.
  /// smoothnessScore captures jerk variance, corneringScore captures
  /// lateral G-force events. Together they represent overall driving
  /// smoothness.
  static double _smoothDrivingComponent(TripAnalytics a) {
    return (a.smoothnessScore * 0.65 + a.corneringScore * 0.35).clamp(
      0.0,
      100.0,
    );
  }

  /// SafeBraking = blend of brakingScore with sudden-stop penalty.
  /// brakingScore already penalizes harsh braking + sudden stops.
  /// We further adjust based on the ratio of braking events to trip
  /// distance — shorter trips with many events score lower.
  static double _safeBrakingComponent(TripAnalytics a) {
    double base = a.brakingScore;

    // Distance-normalized penalty: more events per km = worse score
    if (a.totalDistanceKm > 0.5) {
      final eventsPerKm =
          (a.harshBrakingCount + a.suddenStopCount) / a.totalDistanceKm;
      // >2 events/km is very bad
      final distancePenalty = (eventsPerKm * 5).clamp(0.0, 20.0);
      base -= distancePenalty;
    }

    return base.clamp(0.0, 100.0);
  }

  /// SmoothAcceleration = accelerationScore adjusted by distance.
  static double _smoothAccelComponent(TripAnalytics a) {
    double base = a.accelerationScore;

    if (a.totalDistanceKm > 0.5) {
      final eventsPerKm = a.harshAccelerationCount / a.totalDistanceKm;
      final distancePenalty = (eventsPerKm * 4).clamp(0.0, 15.0);
      base -= distancePenalty;
    }

    return base.clamp(0.0, 100.0);
  }

  // ─────────────────────────────────────────────────────────
  // Trend Computation
  // ─────────────────────────────────────────────────────────

  /// Returns a trend value between -100 and +100.
  /// Positive = improving, negative = declining.
  static double _computeTrend(List<TripScore> scores) {
    if (scores.length < 4) return 0;

    final half = scores.length ~/ 2;
    final older = scores.sublist(0, half);
    final newer = scores.sublist(half);

    final olderAvg =
        older.map((s) => s.overall).reduce((a, b) => a + b) / older.length;
    final newerAvg =
        newer.map((s) => s.overall).reduce((a, b) => a + b) / newer.length;

    return (newerAvg - olderAvg).clamp(-100.0, 100.0);
  }

  // ─────────────────────────────────────────────────────────
  // Grade
  // ─────────────────────────────────────────────────────────

  static String _scoreToGrade(double score) {
    if (score >= 95) return 'A+';
    if (score >= 85) return 'A';
    if (score >= 78) return 'B+';
    if (score >= 70) return 'B';
    if (score >= 60) return 'C';
    if (score >= 50) return 'D';
    return 'F';
  }

  /// Public helper — converts a 0–100 score to a letter grade string.
  static String gradeForScore(double score) => _scoreToGrade(score);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

enum ImprovementArea {
  braking,
  acceleration,
  cornering,
  speed,
  focus,
  smoothness,
  stability,
}

class ImprovementGoal {
  final ImprovementArea area;
  final String title;
  final String description;
  final double currentScore;
  final double targetScore;
  final double progress; // 0-1
  final List<String> actionSteps;
  final String priority; // high, medium, low

  const ImprovementGoal({
    required this.area,
    required this.title,
    required this.description,
    required this.currentScore,
    required this.targetScore,
    required this.progress,
    required this.actionSteps,
    required this.priority,
  });
}

class DrivingImprovementPlan {
  final double currentOverallScore;
  final double targetOverallScore;
  final String currentGrade;
  final String targetGrade;
  final List<ImprovementGoal> goals;
  final List<String> weeklyMilestones;
  final int estimatedWeeksToTarget;
  final String motivationalMessage;

  const DrivingImprovementPlan({
    required this.currentOverallScore,
    required this.targetOverallScore,
    required this.currentGrade,
    required this.targetGrade,
    required this.goals,
    required this.weeklyMilestones,
    required this.estimatedWeeksToTarget,
    required this.motivationalMessage,
  });
}

class ImprovementPlanEngine {
  DrivingImprovementPlan generatePlan(List<Trip> trips) {
    final completed = trips
        .where((t) => t.status == TripStatus.completed && t.analytics != null)
        .toList();

    if (completed.isEmpty) {
      return const DrivingImprovementPlan(
        currentOverallScore: 0,
        targetOverallScore: 70,
        currentGrade: '-',
        targetGrade: 'B+',
        goals: [],
        weeklyMilestones: ['Complete your first trip to generate a plan.'],
        estimatedWeeksToTarget: 0,
        motivationalMessage: 'Start driving to unlock your personalized plan!',
      );
    }

    final analyticsList = completed.map((t) => t.analytics!).toList();

    // Average scores across all sub-categories
    final avgOverall = _avg(analyticsList.map((a) => a.overallScore));
    final avgBraking = _avg(analyticsList.map((a) => a.brakingScore));
    final avgAccel = _avg(analyticsList.map((a) => a.accelerationScore));
    final avgCornering = _avg(analyticsList.map((a) => a.corneringScore));
    final avgSpeed = _avg(analyticsList.map((a) => a.speedScore));
    final avgFocus = _avg(analyticsList.map((a) => a.focusScore));
    final avgSmoothness = _avg(analyticsList.map((a) => a.smoothnessScore));
    final avgStability = _avg(analyticsList.map((a) => a.stabilityScore));

    // Determine target
    final targetScore = _nextGradeTarget(avgOverall);
    final targetGrade = _scoreToGrade(targetScore);
    final currentGrade = _scoreToGrade(avgOverall);

    // Build goals sorted by weakness (lowest scores first)
    final scoreMap = {
      ImprovementArea.braking: avgBraking,
      ImprovementArea.acceleration: avgAccel,
      ImprovementArea.cornering: avgCornering,
      ImprovementArea.speed: avgSpeed,
      ImprovementArea.focus: avgFocus,
      ImprovementArea.smoothness: avgSmoothness,
      ImprovementArea.stability: avgStability,
    };

    final sortedAreas = scoreMap.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));

    final goals = <ImprovementGoal>[];
    for (int i = 0; i < sortedAreas.length; i++) {
      final entry = sortedAreas[i];
      final target = (entry.value + 15).clamp(0.0, 100.0);
      final progress = entry.value >= target
          ? 1.0
          : (entry.value / target).clamp(0.0, 1.0);
      final priority = i < 2 ? 'high' : (i < 4 ? 'medium' : 'low');

      goals.add(
        ImprovementGoal(
          area: entry.key,
          title: _areaTitle(entry.key),
          description: _areaDescription(entry.key, entry.value),
          currentScore: entry.value,
          targetScore: target,
          progress: progress,
          actionSteps: _areaActionSteps(entry.key, entry.value),
          priority: priority,
        ),
      );
    }

    // Weekly milestones
    final gap = targetScore - avgOverall;
    final weeksNeeded = (gap / 3).ceil().clamp(1, 12);
    final milestones = <String>[];
    for (int w = 1; w <= weeksNeeded && w <= 4; w++) {
      final weekTarget = avgOverall + (gap * w / weeksNeeded);
      milestones.add(
        'Week $w: Reach ${weekTarget.toStringAsFixed(0)}/100 overall score',
      );
    }
    if (weeksNeeded > 4) {
      milestones.add(
        'Weeks 5-$weeksNeeded: Maintain consistency to reach $targetGrade grade',
      );
    }

    final message = _motivationalMessage(avgOverall, currentGrade);

    return DrivingImprovementPlan(
      currentOverallScore: avgOverall,
      targetOverallScore: targetScore,
      currentGrade: currentGrade,
      targetGrade: targetGrade,
      goals: goals,
      weeklyMilestones: milestones,
      estimatedWeeksToTarget: weeksNeeded,
      motivationalMessage: message,
    );
  }

  double _avg(Iterable<double> values) {
    if (values.isEmpty) return 0;
    return values.reduce((a, b) => a + b) / values.length;
  }

  double _nextGradeTarget(double current) {
    if (current >= 90) return 95;
    if (current >= 80) return 90;
    if (current >= 70) return 80;
    if (current >= 60) return 70;
    if (current >= 50) return 60;
    return 50;
  }

  String _scoreToGrade(double score) {
    if (score >= 95) return 'A+';
    if (score >= 85) return 'A';
    if (score >= 75) return 'B+';
    if (score >= 65) return 'B';
    if (score >= 50) return 'C';
    if (score >= 35) return 'D';
    return 'F';
  }

  String _areaTitle(ImprovementArea area) {
    switch (area) {
      case ImprovementArea.braking:
        return 'Braking Control';
      case ImprovementArea.acceleration:
        return 'Acceleration Smoothness';
      case ImprovementArea.cornering:
        return 'Cornering Technique';
      case ImprovementArea.speed:
        return 'Speed Management';
      case ImprovementArea.focus:
        return 'Focus & Attention';
      case ImprovementArea.smoothness:
        return 'Overall Smoothness';
      case ImprovementArea.stability:
        return 'Vehicle Stability';
    }
  }

  String _areaDescription(ImprovementArea area, double score) {
    final level = score >= 80
        ? 'strong'
        : score >= 60
        ? 'moderate'
        : 'needs work';
    return '${_areaTitle(area)} is $level at ${score.toStringAsFixed(0)}/100.';
  }

  List<String> _areaActionSteps(ImprovementArea area, double score) {
    switch (area) {
      case ImprovementArea.braking:
        return [
          'Look 12-15 seconds ahead to anticipate stops',
          'Release the throttle before braking to coast',
          'Apply brakes progressively, not suddenly',
        ];
      case ImprovementArea.acceleration:
        return [
          'Take 5-8 seconds to reach cruising speed',
          'Imagine an egg under the pedal',
          'Use momentum on slight descents',
        ];
      case ImprovementArea.cornering:
        return [
          'Slow down before the curve, not during',
          'Use smooth, gradual steering inputs',
          'Look through the turn where you want to go',
        ];
      case ImprovementArea.speed:
        return [
          'Use cruise control on highways',
          'Stay 5 km/h under the speed limit',
          'Check your speedometer regularly',
        ];
      case ImprovementArea.focus:
        return [
          'Enable Do Not Disturb while driving',
          'Mount your phone securely before starting',
          'Set navigation and music before the trip',
        ];
      case ImprovementArea.smoothness:
        return [
          'Make small, progressive steering adjustments',
          'Transition between pedals smoothly',
          'Avoid sudden lane changes',
        ];
      case ImprovementArea.stability:
        return [
          'Keep both hands on the wheel',
          'Secure loose items in the vehicle',
          'Maintain proper tire pressure',
        ];
    }
  }

  String _motivationalMessage(double score, String grade) {
    if (score >= 85) {
      return 'You\'re already an excellent driver! Fine-tune the details to reach perfection.';
    }
    if (score >= 70) {
      return 'Great foundation! With focused practice, you\'ll reach the top tier quickly.';
    }
    if (score >= 50) {
      return 'You\'re building solid habits. Focus on your top 2 improvement areas each week.';
    }
    return 'Every expert was once a beginner. Follow your plan and watch your scores climb!';
  }
}

final improvementPlanEngineProvider = Provider<ImprovementPlanEngine>((ref) {
  return ImprovementPlanEngine();
});

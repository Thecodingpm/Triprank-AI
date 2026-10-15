import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/ui/widgets/premium_gate.dart';

class ImprovementArea {
  final String title;
  final String description;
  final double currentScore;
  final IconData icon;
  final Color color;
  final List<String> steps;

  const ImprovementArea({
    required this.title,
    required this.description,
    required this.currentScore,
    required this.icon,
    required this.color,
    required this.steps,
  });
}

final _improvementDataProvider = FutureProvider<List<ImprovementArea>>((
  ref,
) async {
  final repo = TripRepository();
  final trips = await repo.getAllTrips();
  return _computePlan(trips);
});

List<ImprovementArea> _computePlan(List<Trip> trips) {
  final scored = trips.where((t) => t.analytics != null).toList();
  if (scored.isEmpty) return [];

  final n = scored.length.toDouble();
  double avgBraking = 0, avgAccel = 0, avgCorner = 0;
  double avgSpeed = 0, avgFocus = 0, avgSmooth = 0;

  for (final t in scored) {
    final a = t.analytics!;
    avgBraking += a.brakingScore;
    avgAccel += a.accelerationScore;
    avgCorner += a.corneringScore;
    avgSpeed += a.speedScore;
    avgFocus += a.focusScore;
    avgSmooth += a.smoothnessScore;
  }

  avgBraking /= n;
  avgAccel /= n;
  avgCorner /= n;
  avgSpeed /= n;
  avgFocus /= n;
  avgSmooth /= n;

  final areas = <ImprovementArea>[
    ImprovementArea(
      title: 'Braking',
      description: 'Your braking behavior across all trips',
      currentScore: avgBraking,
      icon: Icons.pan_tool_alt,
      color: const Color(0xFFFF4757),
      steps: [
        'Look further ahead to anticipate stops',
        'Start braking earlier at traffic signals',
        'Use engine braking before foot brake',
      ],
    ),
    ImprovementArea(
      title: 'Acceleration',
      description: 'How smoothly you accelerate',
      currentScore: avgAccel,
      icon: Icons.speed,
      color: const Color(0xFFFFD166),
      steps: [
        'Accelerate gradually from stops',
        'Reach cruising speed steadily over 8-10 seconds',
        'Avoid flooring the gas at green lights',
      ],
    ),
    ImprovementArea(
      title: 'Cornering',
      description: 'How you handle turns and curves',
      currentScore: avgCorner,
      icon: Icons.turn_right,
      color: const Color(0xFF7C6FF7),
      steps: [
        'Slow down before entering the curve, not during',
        'Look through the turn, not at the road in front',
        'Maintain steady speed throughout the curve',
      ],
    ),
    ImprovementArea(
      title: 'Speed Control',
      description: 'Your speed management patterns',
      currentScore: avgSpeed,
      icon: Icons.timer,
      color: const Color(0xFF26D9D1),
      steps: [
        'Use cruise control on highways when safe',
        'Stay within 10 km/h of the speed limit',
        'Reduce speed in residential areas before signs',
      ],
    ),
    ImprovementArea(
      title: 'Focus',
      description: 'Phone usage and distraction patterns',
      currentScore: avgFocus,
      icon: Icons.phone_android,
      color: const Color(0xFFFF85A2),
      steps: [
        'Mount your phone securely before driving',
        'Enable Do Not Disturb mode while driving',
        'Pull over if you need to use your phone',
      ],
    ),
    ImprovementArea(
      title: 'Smoothness',
      description: 'Overall ride smoothness and comfort',
      currentScore: avgSmooth,
      icon: Icons.waves,
      color: const Color(0xFF2ED8A3),
      steps: [
        'Avoid sudden inputs — steer, brake, and accelerate gently',
        'Read traffic flow and adjust speed proactively',
        'Practice smooth gear changes',
      ],
    ),
  ];

  // Sort by worst score first (most room for improvement)
  areas.sort((a, b) => a.currentScore.compareTo(b.currentScore));
  return areas;
}

class ImprovementPlanScreen extends ConsumerWidget {
  const ImprovementPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataAsync = ref.watch(_improvementDataProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: PremiumGate(
        feature: PremiumFeature.personalizedImprovementPlan,
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: dataAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white24,
                      strokeWidth: 2,
                    ),
                  ),
                  error: (error, stackTrace) => const Center(
                    child: Text(
                      'Error loading plan',
                      style: TextStyle(color: Colors.white38),
                    ),
                  ),
                  data: (areas) => _buildContent(areas),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF222222)),
              ),
              child: const Icon(
                Icons.arrow_back_rounded,
                color: Colors.white54,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 16),
          const Text(
            'IMPROVEMENT PLAN',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
              color: Colors.white70,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(List<ImprovementArea> areas) {
    if (areas.isEmpty) {
      return Center(
        child: Text(
          'Complete trips to get your plan',
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.3),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top priority badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF222222)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'SORTED BY PRIORITY',
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
                color: Colors.white.withValues(alpha: 0.3),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ...areas.asMap().entries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildAreaCard(entry.key + 1, entry.value),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAreaCard(int priority, ImprovementArea area) {
    final scoreColor = area.currentScore >= 80
        ? const Color(0xFF2ED8A3)
        : area.currentScore >= 60
        ? const Color(0xFFFFD166)
        : const Color(0xFFFF4757);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF222222)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFF222222)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Center(
                  child: Text(
                    '#$priority',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: area.color,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  area.title.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.5,
                    color: Colors.white70,
                  ),
                ),
              ),
              Text(
                area.currentScore.toStringAsFixed(0),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: scoreColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            area.description,
            style: TextStyle(
              fontSize: 10,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 12),

          // Progress bar
          Container(
            height: 3,
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A1A),
              borderRadius: BorderRadius.circular(2),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: (area.currentScore / 100).clamp(0.05, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: scoreColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Steps
          ...area.steps.map(
            (step) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 4,
                    height: 4,
                    margin: const EdgeInsets.only(top: 6, right: 10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.2),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      step,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.45),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

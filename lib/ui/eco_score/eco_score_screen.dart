import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/scoring/eco_score_engine.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/ui/widgets/premium_gate.dart';

class EcoScoreScreen extends ConsumerStatefulWidget {
  const EcoScoreScreen({super.key});

  @override
  ConsumerState<EcoScoreScreen> createState() => _EcoScoreScreenState();
}

class _EcoScoreScreenState extends ConsumerState<EcoScoreScreen> {
  EcoScoreData? _data;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await ref.read(ecoScoreEngineProvider).compute();
    if (!mounted) return;
    setState(() {
      _data = data;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: PremiumGate(
        feature: PremiumFeature.ecoDrivingScore,
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white24,
                          strokeWidth: 2,
                        ),
                      )
                    : _buildContent(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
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
            'ECO SCORE',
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

  Widget _buildContent() {
    final d = _data;
    if (d == null || d.ecoGrade == '-') {
      return Center(
        child: Text(
          'Complete trips to see your eco score',
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.3),
          ),
        ),
      );
    }

    final leafColor = d.ecoScore >= 70
        ? const Color(0xFF2ED8A3)
        : d.ecoScore >= 50
        ? const Color(0xFFFFD166)
        : const Color(0xFFFF4757);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Column(
        children: [
          // Main eco score
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF222222)),
            ),
            child: Column(
              children: [
                Icon(Icons.eco_rounded, size: 40, color: leafColor),
                const SizedBox(height: 12),
                Text(
                  d.ecoScore.toStringAsFixed(0),
                  style: TextStyle(
                    fontSize: 56,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    color: leafColor,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  d.ecoGrade,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 4,
                    color: leafColor.withValues(alpha: 0.6),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF222222)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '🌿 ${d.estimatedCO2SavedKg.toStringAsFixed(1)} kg CO₂ saved',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Sub-scores
          Row(
            children: [
              Expanded(
                child: _buildSubScore('ACCEL', d.smoothAccelScore, Icons.speed),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSubScore(
                  'CONSISTENCY',
                  d.consistentSpeedScore,
                  Icons.trending_flat,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildSubScore(
                  'SPEED',
                  d.moderateSpeedScore,
                  Icons.timer,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildSubScore(
                  'BRAKING',
                  d.brakingEfficiencyScore,
                  Icons.pan_tool,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Tips
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF111111),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF222222)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ECO TIPS',
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                    color: Colors.white.withValues(alpha: 0.3),
                  ),
                ),
                const SizedBox(height: 12),
                ...d.tips.map(
                  (tip) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('🌱 ', style: TextStyle(fontSize: 12)),
                        Expanded(
                          child: Text(
                            tip,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.5),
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
          ),
        ],
      ),
    );
  }

  Widget _buildSubScore(String label, double score, IconData icon) {
    final color = score >= 70
        ? const Color(0xFF2ED8A3)
        : score >= 50
        ? const Color(0xFFFFD166)
        : const Color(0xFFFF4757);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF222222)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: Colors.white24),
          const SizedBox(height: 8),
          Text(
            score.toStringAsFixed(0),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 7,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.5,
              color: Colors.white.withValues(alpha: 0.25),
            ),
          ),
        ],
      ),
    );
  }
}

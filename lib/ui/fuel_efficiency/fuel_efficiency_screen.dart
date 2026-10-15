import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/repository/trip_repository.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/ui/widgets/premium_gate.dart';

final _fuelDataProvider = FutureProvider<_FuelData>((ref) async {
  final repo = TripRepository();
  final trips = await repo.getAllTrips();
  return _FuelData.fromTrips(trips);
});

class _FuelData {
  final double avgEfficiency;
  final double bestEfficiency;
  final double worstEfficiency;
  final double estimatedMonthlyCostUsd;
  final List<double> recentEfficiencies;
  final List<String> tips;

  const _FuelData({
    required this.avgEfficiency,
    required this.bestEfficiency,
    required this.worstEfficiency,
    required this.estimatedMonthlyCostUsd,
    required this.recentEfficiencies,
    required this.tips,
  });

  factory _FuelData.fromTrips(List<Trip> trips) {
    final scored = trips
        .where(
          (t) => t.analytics != null && t.analytics!.fuelEfficiencyEstimate > 0,
        )
        .toList();

    if (scored.isEmpty) {
      return const _FuelData(
        avgEfficiency: 0,
        bestEfficiency: 0,
        worstEfficiency: 0,
        estimatedMonthlyCostUsd: 0,
        recentEfficiencies: [],
        tips: [],
      );
    }

    final vals = scored
        .map((t) => t.analytics!.fuelEfficiencyEstimate)
        .toList();
    final avg = vals.reduce((a, b) => a + b) / vals.length;
    final best = vals.reduce((a, b) => a < b ? a : b);
    final worst = vals.reduce((a, b) => a > b ? a : b);

    // Estimate monthly cost: assume 1000km/month, $1.50/L
    final monthlyCost = (avg / 100) * 1000 * 1.5;

    final tips = <String>[];
    if (avg > 9) {
      tips.add('Your fuel consumption is high — try gentler acceleration');
    }
    if (avg > 8) tips.add('Reduce highway speed to 100-110 km/h to save fuel');
    if (worst - best > 3) {
      tips.add('Your efficiency varies a lot — aim for consistency');
    }
    if (avg <= 7) {
      tips.add('Excellent efficiency! Your driving habits save fuel');
    }

    final recent = vals.length > 10 ? vals.sublist(vals.length - 10) : vals;

    return _FuelData(
      avgEfficiency: avg,
      bestEfficiency: best,
      worstEfficiency: worst,
      estimatedMonthlyCostUsd: monthlyCost,
      recentEfficiencies: recent.reversed.toList(),
      tips: tips,
    );
  }
}

class FuelEfficiencyScreen extends ConsumerWidget {
  const FuelEfficiencyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fuelAsync = ref.watch(_fuelDataProvider);

    return Scaffold(
      backgroundColor: Colors.black,
      body: PremiumGate(
        feature: PremiumFeature.fuelEfficiencyAnalysis,
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),
              Expanded(
                child: fuelAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white24,
                      strokeWidth: 2,
                    ),
                  ),
                  error: (error, stackTrace) => const Center(
                    child: Text(
                      'Error loading data',
                      style: TextStyle(color: Colors.white38),
                    ),
                  ),
                  data: (data) => _buildContent(data),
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
            'FUEL EFFICIENCY',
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

  Widget _buildContent(_FuelData data) {
    if (data.avgEfficiency <= 0) {
      return Center(
        child: Text(
          'Complete trips to see fuel analysis',
          style: TextStyle(
            fontSize: 12,
            color: Colors.white.withValues(alpha: 0.3),
          ),
        ),
      );
    }

    final effColor = data.avgEfficiency <= 7
        ? const Color(0xFF2ED8A3)
        : data.avgEfficiency <= 9
        ? const Color(0xFFFFD166)
        : const Color(0xFFFF4757);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Column(
        children: [
          // Main gauge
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
                Icon(
                  Icons.local_gas_station_rounded,
                  size: 36,
                  color: effColor,
                ),
                const SizedBox(height: 12),
                Text(
                  data.avgEfficiency.toStringAsFixed(1),
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.w900,
                    fontStyle: FontStyle.italic,
                    color: effColor,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'L/100KM',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3,
                    color: effColor.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildMiniBadge(
                      'BEST',
                      data.bestEfficiency.toStringAsFixed(1),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: const Color(0xFF222222),
                    ),
                    _buildMiniBadge(
                      'WORST',
                      data.worstEfficiency.toStringAsFixed(1),
                    ),
                    Container(
                      width: 1,
                      height: 30,
                      color: const Color(0xFF222222),
                    ),
                    _buildMiniBadge(
                      '~MONTHLY',
                      '\$${data.estimatedMonthlyCostUsd.toStringAsFixed(0)}',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Trend chart
          if (data.recentEfficiencies.length >= 2)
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
                    'CONSUMPTION TREND',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 60,
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _FuelChartPainter(data.recentEfficiencies),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),

          // Tips
          if (data.tips.isNotEmpty)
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
                    'FUEL SAVING TIPS',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: Colors.white.withValues(alpha: 0.3),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...data.tips.map(
                    (tip) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('⛽ ', style: TextStyle(fontSize: 12)),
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

  Widget _buildMiniBadge(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 7,
            fontWeight: FontWeight.w900,
            letterSpacing: 1,
            color: Colors.white.withValues(alpha: 0.2),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

class _FuelChartPainter extends CustomPainter {
  final List<double> values;
  _FuelChartPainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final paint = Paint()
      ..color = const Color(0xFFFFD166).withValues(alpha: 0.6)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    final maxVal = values.reduce((a, b) => a > b ? a : b) + 1;
    final minVal = (values.reduce((a, b) => a < b ? a : b) - 1).clamp(
      0.0,
      double.infinity,
    );
    final range = maxVal - minVal;

    final path = Path();
    for (int i = 0; i < values.length; i++) {
      final x = i / (values.length - 1) * size.width;
      final y = size.height - ((values[i] - minVal) / range) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);

    // Dots
    final dotPaint = Paint()
      ..color = const Color(0xFFFFD166)
      ..style = PaintingStyle.fill;
    for (int i = 0; i < values.length; i++) {
      final x = i / (values.length - 1) * size.width;
      final y = size.height - ((values[i] - minVal) / range) * size.height;
      canvas.drawCircle(Offset(x, y), 2.5, dotPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

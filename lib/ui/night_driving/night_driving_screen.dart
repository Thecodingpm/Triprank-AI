import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/services/analytics/night_driving_service.dart';
import 'package:trip_pulse_ai/core/premium/premium_feature.dart';
import 'package:trip_pulse_ai/ui/widgets/premium_gate.dart';

class NightDrivingScreen extends ConsumerStatefulWidget {
  const NightDrivingScreen({super.key});

  @override
  ConsumerState<NightDrivingScreen> createState() => _NightDrivingScreenState();
}

class _NightDrivingScreenState extends ConsumerState<NightDrivingScreen> {
  NightDrivingData? _data;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await ref.read(nightDrivingServiceProvider).analyze();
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
        feature: PremiumFeature.nightDrivingAnalytics,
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
            'NIGHT DRIVING',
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
    final data = _data;
    if (data == null || (data.dayTrips == 0 && data.nightTrips == 0)) {
      return Center(
        child: Text(
          'Complete some trips to see analysis',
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
        children: [
          _buildComparisonCard(data),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildPeriodCard(
                  'DAY',
                  data.dayTrips,
                  data.dayAvgScore,
                  Icons.wb_sunny_rounded,
                  const Color(0xFFFFD166),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildPeriodCard(
                  'NIGHT',
                  data.nightTrips,
                  data.nightAvgScore,
                  Icons.nightlight_round,
                  const Color(0xFF7C6FF7),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInsightCard(data),
          const SizedBox(height: 12),
          _buildEventComparison(data),
        ],
      ),
    );
  }

  Widget _buildComparisonCard(NightDrivingData data) {
    final diff = data.nightAvgScore - data.dayAvgScore;
    final betterAt = diff >= 0 ? 'night' : 'day';

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF111111),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF222222)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.compare_arrows_rounded,
            color: Colors.white24,
            size: 28,
          ),
          const SizedBox(height: 12),
          Text(
            'You drive ${diff.abs().toStringAsFixed(0)} points better at $betterAt',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _buildScoreBadge(
                'DAY',
                data.dayAvgScore,
                const Color(0xFFFFD166),
              ),
              Container(width: 1, height: 40, color: const Color(0xFF222222)),
              _buildScoreBadge(
                'NIGHT',
                data.nightAvgScore,
                const Color(0xFF7C6FF7),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScoreBadge(String label, double score, Color color) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 8,
            fontWeight: FontWeight.w900,
            letterSpacing: 2,
            color: color.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          score.toStringAsFixed(0),
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w900,
            fontStyle: FontStyle.italic,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodCard(
    String label,
    int trips,
    double avgScore,
    IconData icon,
    Color color,
  ) {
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
          Icon(icon, size: 18, color: color.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          Text(
            '$trips TRIPS',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: Colors.white,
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

  Widget _buildInsightCard(NightDrivingData data) {
    final insights = <String>[];

    if (data.nightAvgScore > data.dayAvgScore) {
      insights.add('🌙 You perform better during nighttime drives');
    } else if (data.dayAvgScore > data.nightAvgScore) {
      insights.add('☀️ Your daytime driving is stronger');
    }

    if (data.nightTotalEvents > data.dayTotalEvents && data.nightTrips > 0) {
      insights.add('⚠️ More driving events occur at night — stay alert');
    }

    if (data.nightTrips == 0) {
      insights.add('🌙 No night trips recorded yet');
    }

    if (insights.isEmpty) {
      insights.add('📊 Keep driving to unlock more insights');
    }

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
          Text(
            'INSIGHTS',
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 12),
          ...insights.map(
            (i) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                i,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.6),
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEventComparison(NightDrivingData data) {
    final allKeys = <String>{
      ...data.dayEventBreakdown.keys,
      ...data.nightEventBreakdown.keys,
    };
    if (allKeys.isEmpty) return const SizedBox.shrink();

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
          Text(
            'EVENT COMPARISON',
            style: TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              color: Colors.white.withValues(alpha: 0.3),
            ),
          ),
          const SizedBox(height: 14),
          ...allKeys.map((key) {
            final day = data.dayEventBreakdown[key] ?? 0;
            final night = data.nightEventBreakdown[key] ?? 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      key.toUpperCase(),
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1,
                        color: Colors.white.withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '$day',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFD166),
                      ),
                    ),
                  ),
                  Text(
                    '/',
                    style: TextStyle(
                      fontSize: 10,
                      color: Colors.white.withValues(alpha: 0.15),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      '$night',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF7C6FF7),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 4),
          Row(
            children: [
              const Expanded(flex: 3, child: SizedBox()),
              Expanded(
                child: Text(
                  'DAY',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    color: const Color(0xFFFFD166).withValues(alpha: 0.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'NIGHT',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 7,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    color: const Color(0xFF7C6FF7).withValues(alpha: 0.5),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

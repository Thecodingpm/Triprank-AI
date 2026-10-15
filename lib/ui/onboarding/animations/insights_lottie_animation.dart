import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'analytics_animation.dart';

/// Lottie-based animation for the Smart Insights onboarding screen.
/// Falls back to the custom AnalyticsAnimation if the asset fails to load.
class InsightsLottieAnimation extends StatelessWidget {
  const InsightsLottieAnimation({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 300,
      height: 300,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.black,
          child: Lottie.asset(
            'assets/animations/chart_and_data.json',
            frameRate: FrameRate.max,
            filterQuality: FilterQuality.high,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return const AnalyticsAnimation();
            },
          ),
        ),
      ),
    );
  }
}

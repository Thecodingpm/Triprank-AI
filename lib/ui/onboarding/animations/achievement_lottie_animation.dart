import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'achievement_animation.dart';

/// Lottie-based trophy animation for the achievements onboarding page.
/// Falls back to the existing custom painter if load fails.
class AchievementLottieAnimation extends StatelessWidget {
  const AchievementLottieAnimation({super.key});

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
            'assets/animations/trophy.json',
            frameRate: FrameRate.max,
            filterQuality: FilterQuality.high,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return const AchievementAnimation();
            },
          ),
        ),
      ),
    );
  }
}

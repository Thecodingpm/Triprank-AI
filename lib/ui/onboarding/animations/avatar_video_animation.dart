import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// Earth connections Lottie animation for the onboarding screen.
/// Replaces the previous video-based avatar intro.
class AvatarVideoAnimation extends StatelessWidget {
  const AvatarVideoAnimation({super.key});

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
            'assets/animations/earth_connections.json',
            frameRate: FrameRate.max,
            filterQuality: FilterQuality.high,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return Center(
                child: Icon(
                  Icons.public_rounded,
                  color: Colors.white.withValues(alpha: 0.3),
                  size: 36,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

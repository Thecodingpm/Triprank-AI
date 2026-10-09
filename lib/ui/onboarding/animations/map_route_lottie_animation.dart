import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'map_route_animation.dart';

/// Lottie-based map route animation for the "Replay every trip" onboarding page.
/// Falls back to the custom painter animation if the asset fails to load.
class MapRouteLottieAnimation extends StatelessWidget {
  const MapRouteLottieAnimation({super.key});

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
            'assets/animations/map_route_points.json',
            frameRate: FrameRate.max,
            filterQuality: FilterQuality.high,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return const MapRouteAnimation();
            },
          ),
        ),
      ),
    );
  }
}

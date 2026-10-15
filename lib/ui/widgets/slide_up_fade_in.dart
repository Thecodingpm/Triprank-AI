import 'package:flutter/material.dart';

class SlideUpFadeIn extends StatelessWidget {
  final int index;
  final Widget child;
  final Duration delay;
  final Duration duration;

  const SlideUpFadeIn({
    super.key,
    required this.index,
    required this.child,
    this.delay = const Duration(milliseconds: 80),
    this.duration = const Duration(milliseconds: 500),
  });

  @override
  Widget build(BuildContext context) {
    final totalDelay = Duration(milliseconds: delay.inMilliseconds * index);

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration + totalDelay,
      curve: Curves.easeOutCubic,
      builder: (context, value, _) {
        // Account for staggered delay
        final delayFraction =
            totalDelay.inMilliseconds / (duration + totalDelay).inMilliseconds;
        final adjusted = ((value - delayFraction) / (1 - delayFraction)).clamp(
          0.0,
          1.0,
        );

        return Opacity(
          opacity: adjusted,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - adjusted)),
            child: child,
          ),
        );
      },
    );
  }
}

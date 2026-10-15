import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

/// Tesla Cybertruck Lottie for the intro splash.
class WelcomeLottieAnimation extends StatelessWidget {
  const WelcomeLottieAnimation({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      height: 260,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(color: Colors.black, child: _TeslaLottie()),
      ),
    );
  }
}

class _TeslaLottie extends StatefulWidget {
  @override
  State<_TeslaLottie> createState() => _TeslaLottieState();
}

class _TeslaLottieState extends State<_TeslaLottie> {
  bool _useNetwork = false;

  @override
  Widget build(BuildContext context) {
    if (_useNetwork) {
      return Lottie.network(
        'https://lottie.host/2428efe3-b2a2-4ad2-bb8c-eca7ebfdfc8d/kx2vhyPb0N.lottie',
        frameRate: FrameRate.max,
        filterQuality: FilterQuality.high,
        fit: BoxFit.contain,
        errorBuilder: _errorIcon,
        onLoaded: (_) => debugPrint('[welcome_lottie] loaded network'),
      );
    }

    return Lottie.asset(
      'assets/animations/tesla_cybertruck.json',
      frameRate: FrameRate.max,
      filterQuality: FilterQuality.high,
      fit: BoxFit.contain,
      onLoaded: (_) => debugPrint('[welcome_lottie] loaded local tesla'),
      errorBuilder: (context, error, stackTrace) {
        debugPrint(
          '[welcome_lottie] local load failed, switching to network: $error',
        );
        setState(() => _useNetwork = true);
        return const SizedBox();
      },
    );
  }

  Widget _errorIcon(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
  ) {
    debugPrint('[welcome_lottie] network load failed: $error');
    return Center(
      child: Icon(
        Icons.wifi_off_rounded,
        color: Colors.white.withValues(alpha: 0.35),
        size: 36,
      ),
    );
  }
}

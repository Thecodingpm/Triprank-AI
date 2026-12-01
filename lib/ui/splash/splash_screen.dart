import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/core/analytics/driving_analytics_engine.dart';
import 'package:trip_pulse_ai/features/trip_recording/data/active_trip_checkpoint_service.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Splash Screen — minimal mark-and-glow ignition
//
// The app icon fades/scales in with a soft glow, holds for a beat, then fades
// straight into the app — a brief flash of brand identity, not a performance.
// ─────────────────────────────────────────────────────────────────────────────

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final Animation<double> _markOpacity;
  late final Animation<double> _markScale;
  late final Animation<double> _glowOpacity;
  late final Animation<double> _needleAngleDeg;
  late final Animation<double> _outroFade;

  // Needle rest angle, clockwise from straight up (12 o'clock) — measured
  // directly off the original artwork's own (now-removed) baked-in needle,
  // including its pivot, which sits below the icon's geometric center.
  static const double _needleRestDeg = 44.4;
  static const double _needleStartDeg = 260.0; // dial's "zero" (open) end
  static const double _needleOvershootDeg = _needleRestDeg + 360 + 10;
  static const double _needleSettledDeg = _needleRestDeg + 360;

  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    );

    // 1. Mark scales/fades in with a gentle overshoot (0 - 38%)
    _markOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.33, curve: Curves.easeOut),
    );
    _markScale = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.38, curve: Curves.easeOutBack),
      ),
    );

    // 2. Glow blooms slightly after the mark, then settles (0.10 - 0.62)
    _glowOpacity =
        TweenSequence<double>([
          TweenSequenceItem(
            tween: Tween<double>(
              begin: 0.0,
              end: 1.0,
            ).chain(CurveTween(curve: Curves.easeOut)),
            weight: 45,
          ),
          TweenSequenceItem(
            tween: Tween<double>(
              begin: 1.0,
              end: 0.55,
            ).chain(CurveTween(curve: Curves.easeInOut)),
            weight: 55,
          ),
        ]).animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.10, 0.62),
          ),
        );

    // 2b. Needle ignition sweep: rises from the dial's zero, overshoots the
    // resting reading slightly, then settles — a quick, mechanical flick
    // rather than a slow performance.
    _needleAngleDeg =
        TweenSequence<double>([
          TweenSequenceItem(
            tween: Tween<double>(
              begin: _needleStartDeg,
              end: _needleOvershootDeg,
            ).chain(CurveTween(curve: Curves.easeOutCubic)),
            weight: 40,
          ),
          TweenSequenceItem(
            tween: Tween<double>(
              begin: _needleOvershootDeg,
              end: _needleSettledDeg,
            ).chain(CurveTween(curve: Curves.easeInOut)),
            weight: 15,
          ),
          TweenSequenceItem(
            tween: ConstantTween<double>(_needleSettledDeg),
            weight: 45,
          ),
        ]).animate(
          CurvedAnimation(parent: _controller, curve: const Interval(0.0, 1.0)),
        );

    // 3. Quick fade out into the app (0.72 - 1.0)
    _outroFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.72, 1.0, curve: Curves.easeIn),
      ),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _navigate();
      }
    });

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _navigate() async {
    if (_hasNavigated || !mounted) return;
    _hasNavigated = true;

    // Check if triggered from Settings to replay onboarding
    bool isReplay = false;
    try {
      final queryParams = GoRouterState.of(context).uri.queryParameters;
      isReplay = queryParams['replay'] == 'true';
    } catch (_) {}

    if (isReplay) {
      context.go('/onboarding?replay=true');
      return;
    }

    final container = ProviderScope.containerOf(context);
    final profileService = container.read(userProfileServiceProvider);

    bool setupDone = await profileService.isSetupDone();
    if (!setupDone) {
      setupDone = await profileService.restoreSessionIfNeeded();
    }

    if (!mounted) return;

    // ── Crash Recovery ────────────────────────────────────────────────────
    // If the app was killed mid-trip (iOS memory pressure, swipe-kill, etc.)
    // a checkpoint was periodically saved to disk. Recover it now and save
    // the partial trip so the user's data isn't lost.
    if (setupDone) {
      try {
        final checkpointService = ActiveTripCheckpointService();
        final checkpoint = await checkpointService.loadCheckpoint();
        if (checkpoint != null && mounted) {
          final age = DateTime.now().difference(checkpoint.startTime);
          // Only recover if the trip started within the last 2 hours
          // (matches the watchdog ceiling) and has at least 2 route points.
          if (age <= const Duration(hours: 2) &&
              checkpoint.routePoints.length >= 2 &&
              checkpoint.totalDistanceMeters >=
                  TripRecordingViewModel.minTripDistanceMeters) {
            final repo = container.read(tripRepositoryProvider);
            // Check the trip isn't already saved (e.g. a stale checkpoint)
            final existing = await repo.getTripById(checkpoint.tripId);
            if (existing == null) {
              // Recompute analytics from the saved route points so the
              // recovered trip shows correct distance and score in history.
              final engine = DrivingAnalyticsEngine();
              for (final pt in checkpoint.routePoints) {
                engine.addGpsPoint(pt);
              }
              final analytics = engine.computeAnalytics();

              final recovered = Trip(
                id: checkpoint.tripId,
                startTime: checkpoint.startTime,
                endTime: DateTime.now(),
                status: TripStatus.completed,
                startSource: checkpoint.startSource,
                route: checkpoint.routePoints,
                events: const [],
                analytics: analytics,
              );
              await repo.insertTrip(recovered);
            }
          }
          // Clear the checkpoint whether we recovered it or it was stale
          await checkpointService.clearCheckpoint();
        }
      } catch (_) {
        // Recovery is best-effort — never block the user from reaching the app
      }
    }

    if (!mounted) return;
    if (setupDone) {
      context.go('/');
    } else {
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final markSize = (screenWidth * 0.22).clamp(76.0, 108.0);

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _navigate, // Instant tap-to-skip
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            return FadeTransition(
              opacity: _outroFade,
              child: Center(
                child: SizedBox(
                  width: markSize * 2.6,
                  height: markSize * 2.6,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Soft ambient glow bloom behind the mark
                      Container(
                        width: markSize * 2.6,
                        height: markSize * 2.6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(
                                alpha: 0.10 * _glowOpacity.value,
                              ),
                              Colors.white.withValues(
                                alpha: 0.03 * _glowOpacity.value,
                              ),
                              Colors.transparent,
                            ],
                            stops: const [0.0, 0.45, 1.0],
                          ),
                        ),
                      ),

                      // The mark itself: static dial artwork + a separately
                      // animated needle sweeping to its resting reading.
                      Opacity(
                        opacity: _markOpacity.value,
                        child: Transform.scale(
                          scale: _markScale.value,
                          child: SizedBox(
                            width: markSize,
                            height: markSize,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Image.asset(
                                  'assets/icons/app_icon_dial_only.png',
                                  width: markSize,
                                  height: markSize,
                                ),
                                CustomPaint(
                                  size: Size.square(markSize),
                                  painter: _NeedlePainter(
                                    angleDeg: _needleAngleDeg.value,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Needle — a small tapered pointer + hub, drawn separately from the static
// dial artwork so it can be animated. Proportions (hub/length relative to
// icon width) are measured off the original baked-in needle in app_icon.png
// so it reads as the same mark, just alive.
// ─────────────────────────────────────────────────────────────────────────────

class _NeedlePainter extends CustomPainter {
  final double angleDeg;

  const _NeedlePainter({required this.angleDeg});

  @override
  void paint(Canvas canvas, Size size) {
    // Pivot sits below the icon's geometric center — measured directly off
    // the original artwork, not centered in the square canvas.
    final center = Offset(
      size.width / 2,
      size.height / 2 + size.height * 0.0801,
    );
    final angle = (angleDeg % 360) * math.pi / 180.0;

    const hubOuterFraction = 0.038;
    const hubHoleFraction = 0.016;
    const needleLengthFraction = 0.24;
    const needleBaseHalfWidthFraction = 0.021;

    final needleLength = size.width * needleLengthFraction;
    final baseHalfWidth = size.width * needleBaseHalfWidthFraction;

    final tip = Offset(
      center.dx + math.sin(angle) * needleLength,
      center.dy - math.cos(angle) * needleLength,
    );
    final baseOffset = math.pi / 2;
    final baseLeft = Offset(
      center.dx + math.sin(angle - baseOffset) * baseHalfWidth,
      center.dy - math.cos(angle - baseOffset) * baseHalfWidth,
    );
    final baseRight = Offset(
      center.dx + math.sin(angle + baseOffset) * baseHalfWidth,
      center.dy - math.cos(angle + baseOffset) * baseHalfWidth,
    );

    final needlePath = Path()
      ..moveTo(baseLeft.dx, baseLeft.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(baseRight.dx, baseRight.dy)
      ..close();

    canvas.drawPath(needlePath, Paint()..color = Colors.white);

    // Hub is a thin ring (hole in the middle), not a filled dot — matches
    // the original artwork's pivot.
    final hubOuter = size.width * hubOuterFraction;
    final hubHole = size.width * hubHoleFraction;
    canvas.drawCircle(
      center,
      (hubOuter + hubHole) / 2,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = hubOuter - hubHole,
    );
  }

  @override
  bool shouldRepaint(covariant _NeedlePainter oldDelegate) =>
      oldDelegate.angleDeg != angleDeg;
}

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Splash Screen — Porsche / Supercar Instrument Cluster Gauge Ignition
//
// 120Hz native vector startup sequence:
// - Ambient radial gauge backlighting warms up
// - Precision tachometer arc segments & outer tick marks ignite
// - Needle sweeps with realistic cockpit inertia from rest to redline peak,
//   then cushions back to idle readiness (75% / app icon angle)
// - Digital speed/telemetry readout counts in tandem
// - TRIPRANK logotype and "SYSTEM READY" telemetry pill lock in
// ─────────────────────────────────────────────────────────────────────────────

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  // Animation sequences
  late final Animation<double> _dialFade;
  late final Animation<double> _needleAngle;
  late final Animation<double> _ambientGlow;
  late final Animation<double> _brandFade;
  late final Animation<double> _brandSlide;
  late final Animation<double> _brandTracking;
  late final Animation<double> _statusFade;
  late final Animation<double> _outroFade;
  late final Animation<double> _outroScale;

  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1850),
    );

    // 1. Dial & Tick illumination (0.0 to 0.22 -> 0ms to 400ms)
    _dialFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.22, curve: Curves.easeOut),
    );

    // 2. Needle ignition sweep (0.15 to 0.75 -> 280ms to 1380ms)
    // Starts at -pi (0%), sweeps smoothly to -0.14*pi (~86% redline),
    // then gently cushions and locks into -0.25*pi (75% idle ready position)
    _needleAngle = TweenSequence<double>([
      TweenSequenceItem(
        tween: ConstantTween<double>(-math.pi),
        weight: 15,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: -math.pi,
          end: -math.pi * 0.14,
        ).chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 42,
      ),
      TweenSequenceItem(
        tween: Tween<double>(
          begin: -math.pi * 0.14,
          end: -math.pi * 0.25,
        ).chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 23,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(-math.pi * 0.25),
        weight: 20,
      ),
    ]).animate(_controller);

    // 3. Ambient backlight glow pulses during sweep, then stabilizes
    _ambientGlow = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 0.08)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 25,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.08, end: 0.18)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.18, end: 0.10)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 40,
      ),
    ]).animate(_controller);

    // 4. Brand Typography reveal (0.50 to 0.80 -> 925ms to 1480ms)
    _brandFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.50, 0.78, curve: Curves.easeOut),
    );
    _brandSlide = Tween<double>(begin: 14.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.50, 0.78, curve: Curves.easeOutCubic),
      ),
    );
    _brandTracking = Tween<double>(begin: 8.0, end: 4.5).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.50, 0.85, curve: Curves.easeOutCubic),
      ),
    );

    // 5. System Ready status pill reveal (0.72 to 0.90 -> 1330ms to 1665ms)
    _statusFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.72, 0.88, curve: Curves.easeOut),
    );

    // 6. Smooth outro transition into dashboard/onboarding (0.92 to 1.0)
    _outroFade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.92, 1.0, curve: Curves.easeInOut),
      ),
    );
    _outroScale = Tween<double>(begin: 1.0, end: 1.04).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.92, 1.0, curve: Curves.easeInOut),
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
    if (setupDone) {
      context.go('/');
    } else {
      context.go('/onboarding');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final gaugeSize = (screenWidth * 0.68).clamp(220.0, 320.0);

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _navigate, // Instant tap-to-skip
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final angle = _needleAngle.value;
            // Sweep progress: 0.0 at -pi to 1.0 at 0.0
            final sweepProgress =
                ((angle - (-math.pi)) / math.pi).clamp(0.0, 1.0);
            final activeSegments = (sweepProgress * 5.0).clamp(0.0, 5.0);

            // Telemetry readout computation
            final isSettled = _controller.value >= 0.75;
            final digitalSpeed =
                isSettled ? 0 : (sweepProgress * 180).round();

            return FadeTransition(
              opacity: _outroFade,
              child: ScaleTransition(
                scale: _outroScale,
                child: SizedBox.expand(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Ambient Radial Glow Backdrop
                      Positioned(
                        top: MediaQuery.of(context).size.height * 0.32 -
                            gaugeSize * 0.4,
                        child: Container(
                          width: gaugeSize * 1.5,
                          height: gaugeSize * 1.5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(
                              colors: [
                                Colors.white.withValues(
                                  alpha: _ambientGlow.value,
                                ),
                                Colors.white.withValues(
                                  alpha: _ambientGlow.value * 0.25,
                                ),
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.45, 1.0],
                            ),
                          ),
                        ),
                      ),

                      // Main Gauge Dial & Telemetry Center
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // ── Supercar Tachometer Dial ──
                          SizedBox(
                            width: gaugeSize,
                            height: gaugeSize * 0.76,
                            child: CustomPaint(
                              painter: _PorscheInstrumentPainter(
                                needleAngle: angle,
                                activeSegments: activeSegments,
                                dialOpacity: _dialFade.value,
                                primaryColor: Colors.white,
                                trackColor: const Color(0xFF1E1E1E),
                                tickColor: const Color(0xFF282828),
                                activeTickColor: const Color(0xFFD4D4D4),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // ── Real-Time Cockpit Telemetry Readout ──
                          Opacity(
                            opacity: _dialFade.value,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  isSettled
                                      ? 'READY'
                                      : digitalSpeed.toString().padLeft(3, '0'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 2.5,
                                    fontFamily: 'monospace',
                                    color: isSettled
                                        ? const Color(0xFF4ADE80)
                                        : Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isSettled ? 'IGNITION OK' : 'RPM TELEMETRY',
                                  style: TextStyle(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.8,
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 48),

                          // ── Brand Identity & Lock-In ──
                          Transform.translate(
                            offset: Offset(0, _brandSlide.value),
                            child: Opacity(
                              opacity: _brandFade.value,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'TRIPRANK',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: _brandTracking.value,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'AI DRIVING TELEMETRY',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 3.2,
                                      color: Colors.white.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 32),

                          // ── Status Capsule ──
                          Opacity(
                            opacity: _statusFade.value,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF111111),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: const Color(0xFF262626),
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Color(0xFF4ADE80),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color(0xFF4ADE80),
                                          blurRadius: 6,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'SYSTEM READY',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1.5,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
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
// Supercar Precision Instrument CustomPainter
// Renders vector tachometer arc, gauge ticks, needle, and brushed hub at 120Hz.
// ─────────────────────────────────────────────────────────────────────────────

class _PorscheInstrumentPainter extends CustomPainter {
  final double needleAngle;
  final double activeSegments;
  final double dialOpacity;
  final Color primaryColor;
  final Color trackColor;
  final Color tickColor;
  final Color activeTickColor;

  _PorscheInstrumentPainter({
    required this.needleAngle,
    required this.activeSegments,
    required this.dialOpacity,
    required this.primaryColor,
    required this.trackColor,
    required this.tickColor,
    required this.activeTickColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (dialOpacity <= 0) return;

    final cx = size.width / 2;
    final cy = size.height * 0.68;
    final radius = size.width * 0.36;
    final strokeWidth = size.width * 0.056;

    const totalSegments = 5;
    const gapAngle = 0.13;
    const totalSweep = math.pi;
    final segmentSweep =
        (totalSweep - (gapAngle * (totalSegments - 1))) / totalSegments;

    // ── 1. Outer Gauge Precision Tick Marks ──
    const totalTicks = 25;
    final tickInnerR = radius + strokeWidth * 0.45;
    final tickOuterR = radius + strokeWidth * 0.85;
    final sweepProgress =
        ((needleAngle - (-math.pi)) / math.pi).clamp(0.0, 1.0);

    for (int t = 0; t <= totalTicks; t++) {
      final tAngle = -math.pi + (t / totalTicks) * math.pi;
      final isMajor = t % 5 == 0;
      final extraLen = isMajor ? strokeWidth * 0.35 : 0.0;
      final currentOuterR = tickOuterR + extraLen;

      final isLit = (t / totalTicks) <= sweepProgress;

      final x1 = cx + math.cos(tAngle) * tickInnerR;
      final y1 = cy + math.sin(tAngle) * tickInnerR;
      final x2 = cx + math.cos(tAngle) * currentOuterR;
      final y2 = cy + math.sin(tAngle) * currentOuterR;

      final tickPaint = Paint()
        ..color = (isLit ? activeTickColor : tickColor).withValues(
          alpha: dialOpacity * (isLit ? 0.9 : 0.45),
        )
        ..strokeWidth = isMajor ? 1.5 : 1.0
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), tickPaint);
    }

    final arcRect = Rect.fromCircle(
      center: Offset(cx, cy),
      radius: radius - strokeWidth / 2,
    );

    // ── 2. Five Tachometer Arc Segments ──
    for (int i = 0; i < totalSegments; i++) {
      final startAngle = -math.pi + (i * (segmentSweep + gapAngle));

      // Dark baseline track segment
      final trackPaint = Paint()
        ..color = trackColor.withValues(alpha: dialOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(arcRect, startAngle, segmentSweep, false, trackPaint);

      // Active illuminated segment
      if (i < activeSegments) {
        final segProgress = (activeSegments - i).clamp(0.0, 1.0);
        final currentSweep = segmentSweep * segProgress;
        if (currentSweep > 0) {
          // Soft bloom glow behind segment
          final bloomPaint = Paint()
            ..color = primaryColor.withValues(alpha: 0.28 * dialOpacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth * 1.5
            ..strokeCap = StrokeCap.butt
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
          canvas.drawArc(arcRect, startAngle, currentSweep, false, bloomPaint);

          // Crisp core white segment
          final activePaint = Paint()
            ..color = primaryColor.withValues(alpha: dialOpacity)
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.butt;
          canvas.drawArc(arcRect, startAngle, currentSweep, false, activePaint);
        }
      }
    }

    // ── 3. Supercar Tapered Aerodynamic Needle ──
    final needleBaseR = size.width * 0.038;
    final needleLen = radius * 0.86;

    final tipX = cx + math.cos(needleAngle) * needleLen;
    final tipY = cy + math.sin(needleAngle) * needleLen;

    final bDx = math.cos(needleAngle + math.pi / 2) * needleBaseR;
    final bDy = math.sin(needleAngle + math.pi / 2) * needleBaseR;

    final needlePath = Path()
      ..moveTo(cx - bDx, cy - bDy)
      ..lineTo(tipX, tipY)
      ..lineTo(cx + bDx, cy + bDy)
      ..close();

    // Dark ambient shadow under needle
    final needleShadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.7 * dialOpacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawPath(needlePath.shift(const Offset(0, 3)), needleShadowPaint);

    // Subtle needle neon glow
    final needleGlowPaint = Paint()
      ..color = primaryColor.withValues(alpha: 0.22 * dialOpacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    canvas.drawPath(needlePath, needleGlowPaint);

    // Crisp white needle blade
    final needlePaint = Paint()
      ..color = primaryColor.withValues(alpha: dialOpacity)
      ..style = PaintingStyle.fill;
    canvas.drawPath(needlePath, needlePaint);

    // ── 4. Multi-Tier Brushed Center Hub ──
    // Tier 1: Outer dark ring
    final hubBezelPaint = Paint()
      ..color = const Color(0xFF181818).withValues(alpha: dialOpacity)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), needleBaseR * 1.15, hubBezelPaint);

    // Tier 2: Outer white core ring
    final hubOuterPaint = Paint()
      ..color = primaryColor.withValues(alpha: dialOpacity)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), needleBaseR, hubOuterPaint);

    // Tier 3: Inner precision black hole
    final hubInnerPaint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(cx, cy), needleBaseR * 0.42, hubInnerPaint);
  }

  @override
  bool shouldRepaint(covariant _PorscheInstrumentPainter oldDelegate) {
    return oldDelegate.needleAngle != needleAngle ||
        oldDelegate.activeSegments != activeSegments ||
        oldDelegate.dialOpacity != dialOpacity ||
        oldDelegate.primaryColor != primaryColor;
  }
}

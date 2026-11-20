import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/ui/onboarding/sample_route.dart';

// ─────────────────────────────────────────────────────────────────────────────
// "See every drive clearly" screen's hero visual — decided deliberately,
// not guessed: no score here (the dedicated "Your projected score" step
// later owns that moment), no invented factors like "smooth braking" that
// don't correspond to anything the user has done yet, and no real map
// (the free tile provider needs a paid API key this app doesn't have, so
// every map attempt was quietly rendering its "key required" watermark).
//
// What's left, and what nothing else in onboarding shows yet: what one
// finished drive actually looks like — distance, time, avg speed — with
// the Miles/Kilometres choice living right inside this same card and
// visibly changing those numbers when tapped, instead of floating
// underneath disconnected from anything.
// ─────────────────────────────────────────────────────────────────────────────

class TripCardPreview extends ConsumerStatefulWidget {
  final bool active;
  final String? countryCode;

  const TripCardPreview({super.key, this.active = true, this.countryCode});

  @override
  ConsumerState<TripCardPreview> createState() => _TripCardPreviewState();
}

class _TripCardPreviewState extends ConsumerState<TripCardPreview>
    with TickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  // A one-shot light sweep across the skyline, fired whenever the unit
  // toggle is tapped — so the backdrop isn't just static decoration, it's
  // the card's own visual confirmation that something changed.
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    if (!mounted || !widget.active) return;
    if (MediaQuery.of(context).disableAnimations) {
      _reveal.value = 1;
    } else {
      _reveal.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(TripCardPreview old) {
    super.didUpdateWidget(old);
    if (!old.active && widget.active) _start();
  }

  @override
  void dispose() {
    _reveal.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(unitProvider);
    final sampleDrive = sampleDriveForCountry(widget.countryCode);
    return AnimatedBuilder(
      animation: Listenable.merge([_reveal, _pulse]),
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_reveal.value);
        final pulseT = Curves.easeOut.transform(_pulse.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - t)),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF181818), Color(0xFF101010)],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF2A2A2A)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                children: [
                  ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    child: SizedBox(
                      height: 128,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _SkylinePainter(reveal: t, pulse: pulseT),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            _stat(
                              unit.formatDistance(sampleDrive.distanceKm),
                              'DISTANCE',
                            ),
                            _stat(
                              '${sampleDrive.durationMinutes} min',
                              'TIME',
                            ),
                            _stat(
                              unit.formatSpeed(sampleDrive.averageSpeedKmh),
                              'AVG SPEED',
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Divider(color: Color(0xFF262626), height: 1),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _unitPill(
                              'Miles',
                              UnitSystem.imperial,
                              unit.system,
                            ),
                            const SizedBox(width: 10),
                            _unitPill(
                              'Kilometres',
                              UnitSystem.metric,
                              unit.system,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _stat(String value, String label) => Expanded(
    child: Column(
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          transitionBuilder: (child, animation) => ScaleTransition(
            scale: Tween(begin: 0.8, end: 1.0).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: Text(
            value,
            key: ValueKey(value),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8A8A8A),
            fontSize: 10,
            letterSpacing: 1,
          ),
        ),
      ],
    ),
  );

  Widget _unitPill(String label, UnitSystem value, UnitSystem selected) {
    final isSelected = value == selected;
    return InkWell(
      onTap: () {
        ref.read(unitProvider.notifier).setUnit(value);
        _pulse.forward(from: 0);
      },
      borderRadius: BorderRadius.circular(24),
      child: Semantics(
        selected: isSelected,
        button: true,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isSelected ? Colors.white : const Color(0xFF3A3A3A),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: isSelected ? Colors.black : Colors.white70,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// A light, static night-skyline strip — the same visual language as the
/// hero welcome screen (dark gradient, building silhouettes, a soft
/// horizon glow), scaled down to a card header instead of a full-screen
/// scene, so this card doesn't read as an empty box.
class _SkylinePainter extends CustomPainter {
  final double reveal;
  final double pulse;

  _SkylinePainter({required this.reveal, this.pulse = 0});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C0C0E), Color(0xFF060607)],
        ).createShader(Offset.zero & size),
    );

    final horizon = Offset(w * 0.5, h * 0.72);
    canvas.drawOval(
      Rect.fromCenter(center: horizon, width: w * 1.3, height: h * 0.5),
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.08 * reveal),
            Colors.transparent,
          ],
        ).createShader(
          Rect.fromCenter(center: horizon, width: w * 1.3, height: h * 0.5),
        ),
    );

    // A bell curve over the pulse — windows brighten then settle back,
    // instead of a beam sweeping across the card. The skyline's own
    // existing detail (lit windows) is what reacts, rather than adding a
    // new effect on top of it.
    final flicker = pulse <= 0 || pulse >= 1
        ? 0.0
        : (1 - (pulse - 0.45).abs() / 0.45).clamp(0.0, 1.0);

    final rand = math.Random(7);
    final skyline = Paint()..color = const Color(0xFF151517).withValues(alpha: reveal);
    var buildingIndex = 0;
    var x = -w * 0.02;
    while (x < w * 1.02) {
      final bw = w * (0.05 + rand.nextDouble() * 0.05);
      final bh = h * (0.14 + rand.nextDouble() * 0.22);
      canvas.drawRect(
        Rect.fromLTWH(x, horizon.dy - bh, bw, h - horizon.dy + bh),
        skyline,
      );
      // A couple of lit windows per building — a handful of them flare up
      // on every toggle, so the toggle reads as "the city reacted".
      if (rand.nextDouble() > 0.4) {
        final reacts = buildingIndex % 3 == 0;
        final windowAlpha = reveal * (0.5 + (reacts ? flicker * 0.9 : 0));
        canvas.drawCircle(
          Offset(x + bw * 0.3, horizon.dy - bh * 0.6),
          reacts ? 1.1 + flicker * 0.8 : 1.1,
          Paint()..color = Colors.white.withValues(alpha: windowAlpha.clamp(0.0, 1.0)),
        );
      }
      buildingIndex++;
      x += bw + w * 0.012;
    }

    // Fine grain for texture.
    final grain = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.03 * reveal);
    final grainRand = math.Random(3);
    canvas.drawPoints(
      ui.PointMode.points,
      [
        for (var i = 0; i < 80; i++)
          Offset(grainRand.nextDouble() * w, grainRand.nextDouble() * h),
      ],
      grain,
    );
  }

  @override
  bool shouldRepaint(covariant _SkylinePainter oldDelegate) =>
      oldDelegate.reveal != reveal || oldDelegate.pulse != pulse;
}

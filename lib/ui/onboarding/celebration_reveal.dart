import 'dart:math' as math;
import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// The "{name}, you're ready." screen's celebration treatment — the one
// deliberately "crazy" moment in this onboarding, reserved for the actual
// payoff after everything else (ported from an earlier onboarding
// prototype's own celebration screen, built studying SocialLite's real
// behavior): embers rising in the background, a headline that reveals word
// by word instead of appearing flat, an icon that pops in with an elastic
// bounce, and a white flash that the screen reveals out of instead of just
// fading in.
// ─────────────────────────────────────────────────────────────────────────────

/// A one-shot white flash that fades out as soon as this screen appears —
/// the screen reveals out of it, rather than just cross-fading in.
class FlashOverlay extends StatefulWidget {
  const FlashOverlay({super.key});

  @override
  State<FlashOverlay> createState() => _FlashOverlayState();
}

class _FlashOverlayState extends State<FlashOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final alpha = 1 - Curves.easeOut.transform(_controller.value);
        if (alpha <= 0) return const SizedBox.shrink();
        return IgnorePointer(
          child: Container(color: Colors.white.withValues(alpha: alpha)),
        );
      },
    );
  }
}

/// Small embers rising and fading — a long, finite run rather than a true
/// repeat(). A genuinely infinite animation never stops scheduling frames,
/// which hangs anything (tests, tooling) that waits for animations to
/// settle; this covers several minutes of normal use, which is as good as
/// forever for a screen nobody lingers on, then rests.
class EmbersLayer extends StatefulWidget {
  const EmbersLayer({super.key});

  @override
  State<EmbersLayer> createState() => _EmbersLayerState();
}

class _EmbersLayerState extends State<EmbersLayer>
    with SingleTickerProviderStateMixin {
  static const _loopMs = 6000;
  static const _cycles = 12;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _loopMs * _cycles),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!MediaQuery.of(context).disableAnimations) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _EmbersPainter(loop: (_controller.value * _cycles) % 1),
        ),
      ),
    );
  }
}

class _EmbersPainter extends CustomPainter {
  _EmbersPainter({required this.loop});

  final double loop;
  static final _seeds = List.generate(36, (i) {
    final r = math.Random(i * 31 + 7);
    return (
      r.nextDouble(),
      r.nextDouble(),
      0.5 + r.nextDouble(),
      1 + r.nextDouble() * 2.2,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final (x, phase, speed, radius) in _seeds) {
      final t = (loop * speed + phase) % 1;
      final pos = Offset(
        x * size.width + math.sin((t + phase) * math.pi * 4) * 12,
        size.height * (1.05 - t * 1.1),
      );
      final fade = math.sin(t * math.pi);
      canvas.drawCircle(
        pos,
        radius,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5 * fade)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EmbersPainter oldDelegate) =>
      oldDelegate.loop != loop;
}

/// Reveals [text] word by word — each word fades and slides up on its own
/// stagger — instead of the title just appearing flat.
class CelebrationHeadline extends StatefulWidget {
  final String text;
  final TextStyle style;

  const CelebrationHeadline({
    super.key,
    required this.text,
    required this.style,
  });

  @override
  State<CelebrationHeadline> createState() => _CelebrationHeadlineState();
}

class _CelebrationHeadlineState extends State<CelebrationHeadline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _controller.value = 1;
      } else {
        _controller.forward();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.text.split(' ');
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // Splitting the headline into separate per-word Text widgets for
        // the stagger would otherwise announce it as fragmented words to
        // screen readers; this collapses it back into one label.
        return Semantics(
          label: widget.text,
          container: true,
          child: ExcludeSemantics(
            child: Wrap(
              children: [
                for (final (i, word) in words.indexed)
                  Builder(
                    builder: (context) {
                      final delay = i * 0.12;
                      final raw = ((_controller.value - delay) / (1 - delay))
                          .clamp(0.0, 1.0);
                      final t = Curves.easeOutCubic.transform(raw);
                      return Opacity(
                        opacity: t,
                        child: Transform.translate(
                          offset: Offset(0, 14 * (1 - t)),
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Text(word, style: widget.style),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A badge icon that pops in with an elastic bounce, once.
class PopInIcon extends StatefulWidget {
  final IconData icon;
  final double size;
  final double iconSize;

  const PopInIcon({
    super.key,
    required this.icon,
    this.size = 64,
    this.iconSize = 30,
  });

  @override
  State<PopInIcon> createState() => _PopInIconState();
}

class _PopInIconState extends State<PopInIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _controller.value = 1;
      } else {
        Future.delayed(const Duration(milliseconds: 250), () {
          if (mounted) _controller.forward();
        });
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Transform.scale(
        scale: Curves.elasticOut.transform(_controller.value),
        child: child,
      ),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: const BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
        ),
        child: Icon(widget.icon, color: Colors.black, size: widget.iconSize),
      ),
    );
  }
}

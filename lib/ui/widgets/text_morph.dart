import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Cycles through [words]: each new word's letters rise in one after another
/// from a slight blur, while the outgoing word drifts up and fades. With
/// reduced motion it just shows the first word.
class TextMorph extends StatefulWidget {
  final List<String> words;
  final Duration interval;
  final TextStyle style;

  /// Painted over the glyphs (e.g. a metallic gradient); null keeps
  /// [style]'s own color.
  final Gradient? gradient;

  const TextMorph({
    super.key,
    required this.words,
    required this.style,
    this.interval = const Duration(milliseconds: 2500),
    this.gradient,
  });

  @override
  State<TextMorph> createState() => _TextMorphState();
}

class _TextMorphState extends State<TextMorph> with TickerProviderStateMixin {
  static const _charDuration = 300;
  static const _charStagger = 30;

  // Starts settled so the first word shows immediately, without animating in.
  late final AnimationController _in = AnimationController(
    vsync: this,
    value: 1,
  );
  late final AnimationController _out = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  Timer? _timer;
  int _index = 0;
  int? _previous;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion || widget.words.length < 2) {
      _timer?.cancel();
      _timer = null;
      _in.value = 1;
      _out.value = 1;
      if (reduceMotion && _index != 0) setState(() => _index = 0);
    } else {
      _timer ??= Timer.periodic(widget.interval, (_) => _advance());
    }
  }

  void _advance() {
    if (!mounted) return;
    setState(() {
      _previous = _index;
      _index = (_index + 1) % widget.words.length;
    });
    final chars = widget.words[_index].characters.length;
    _in.duration = Duration(
      milliseconds: _charDuration + _charStagger * (chars - 1).clamp(0, 99),
    );
    _in.forward(from: 0);
    _out.forward(from: 0).whenComplete(() {
      if (mounted) setState(() => _previous = null);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  Widget _paint(Widget child) {
    final gradient = widget.gradient;
    if (gradient == null) return child;
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: gradient.createShader,
      child: child,
    );
  }

  Widget _blurred(double sigma, Widget child) => sigma <= 0.01
      ? child
      : ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: child,
        );

  Widget _incoming() {
    final chars = widget.words[_index].characters.toList();
    return AnimatedBuilder(
      animation: _in,
      builder: (context, _) {
        final elapsed = _in.value * (_in.duration?.inMilliseconds ?? 0);
        final settled = _in.value >= 1;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < chars.length; i++)
              Builder(
                builder: (context) {
                  final t = settled
                      ? 1.0
                      : Curves.easeOut.transform(
                          ((elapsed - i * _charStagger) / _charDuration).clamp(
                            0.0,
                            1.0,
                          ),
                        );
                  return Opacity(
                    opacity: t,
                    child: Transform.translate(
                      offset: Offset(0, 5 * (1 - t)),
                      child: _blurred(
                        2.5 * (1 - t),
                        Text(chars[i], style: widget.style),
                      ),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _outgoing(int index) {
    return AnimatedBuilder(
      animation: _out,
      builder: (context, child) {
        final t = Curves.easeIn.transform(_out.value);
        return Opacity(
          opacity: 1 - t,
          child: Transform.translate(
            offset: Offset(0, -5 * t),
            child: _blurred(2.5 * t, child!),
          ),
        );
      },
      child: Text(widget.words[index], style: widget.style),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.words.isEmpty) return const SizedBox.shrink();
    final previous = _previous;
    return ExcludeSemantics(
      child: _paint(
        // Both words un-positioned so the box (and the gradient's bounds)
        // fits whichever is wider while they overlap.
        Stack(
          alignment: AlignmentDirectional.topStart,
          children: [if (previous != null) _outgoing(previous), _incoming()],
        ),
      ),
    );
  }
}

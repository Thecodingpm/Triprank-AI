import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Animated circle-to-checkmark indicator: toggling [active] smoothly draws
/// the stroke from a plain ring into a checkmark, with the color
/// cross-fading between [inactiveColor] and [activeColor] at the same time.
///
/// Vendored (not a pub.dev dependency) from the MIT-licensed `checkmark`
/// package by sourcemain (https://github.com/sourcemain/checkmark), to avoid
/// depending on a near-unmaintained package for a small, self-contained
/// widget. Original license (MIT) preserved in spirit; this is a derivative
/// copy kept in-repo.
class AnimatedCheckmark extends ImplicitlyAnimatedWidget {
  const AnimatedCheckmark({
    super.key,
    super.duration = const Duration(milliseconds: 300),
    super.curve = Curves.linear,
    super.onEnd,
    this.active = false,
    this.activeColor = const Color(0xff4fffad),
    this.inactiveColor = const Color(0xffe3e8ed),
    this.strokeWidth = 5,
    this.strokeJoin = StrokeJoin.round,
    this.strokeCap = StrokeCap.round,
  });

  /// Whether to show the checkmark or the plain ring. Changing this value
  /// triggers the draw animation.
  final bool active;

  /// Stroke color once fully drawn as a checkmark.
  final Color activeColor;

  /// Stroke color for the plain (inactive) ring.
  final Color inactiveColor;

  final double strokeWidth;
  final StrokeJoin strokeJoin;
  final StrokeCap strokeCap;

  @override
  AnimatedWidgetBaseState<AnimatedCheckmark> createState() =>
      _AnimatedCheckmarkState();
}

class _AnimatedCheckmarkState
    extends AnimatedWidgetBaseState<AnimatedCheckmark> {
  Tween<double>? _progress;

  @override
  void forEachTween(TweenVisitor<dynamic> visitor) {
    final checkState = widget.active ? 1 : 0;
    _progress = visitor(
          _progress,
          checkState.toDouble(),
          (dynamic value) => Tween<double>(begin: value as double),
        )
        as Tween<double>;
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _AnimatedCheckmarkPainter(
        progress: _progress!.evaluate(animation),
        activeColor: widget.activeColor,
        inactiveColor: widget.inactiveColor,
        strokeWidth: widget.strokeWidth,
        strokeJoin: widget.strokeJoin,
        strokeCap: widget.strokeCap,
      ),
    );
  }
}

class _AnimatedCheckmarkPainter extends CustomPainter {
  _AnimatedCheckmarkPainter({
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
    required this.strokeWidth,
    required this.strokeJoin,
    required this.strokeCap,
  });

  final double progress;
  final Color activeColor;
  final Color inactiveColor;
  final double strokeWidth;
  final StrokeJoin strokeJoin;
  final StrokeCap strokeCap;

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.width, size.height);
    final radius = side / 2;
    const angle1 = 290.0;
    const angle2 = 45.0;

    final origin = math.Point<double>(
      radius + radius * math.sin(angle1),
      radius - radius * math.cos(angle1),
    );
    final vertex = math.Point<double>(side * 0.3, side * 0.7);
    final terminus = math.Point<double>(
      radius + radius * math.sin(angle2),
      radius - radius * math.cos(angle2),
    );

    final colorTween = ColorTween(begin: inactiveColor, end: activeColor);

    final paint = Paint()
      ..color = colorTween.lerp(progress)!
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeJoin = strokeJoin
      ..strokeCap = strokeCap;

    final path = Path()
      ..moveTo(origin.x, origin.y)
      ..addArc(
        Rect.fromCircle(center: Offset(radius, radius), radius: radius),
        (angle1 - 90) / 180 * math.pi,
        2 * math.pi,
      )
      ..lineTo(vertex.x, vertex.y)
      ..lineTo(terminus.x, terminus.y);

    final circumference = 2 * math.pi * radius;
    final checkLength = origin.distanceTo(vertex) + vertex.distanceTo(terminus);

    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      final extract = metric.extractPath(
        circumference * progress,
        circumference + checkLength * progress,
      );
      canvas.drawPath(extract, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedCheckmarkPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

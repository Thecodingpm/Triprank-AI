import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Vehicle choice card — onboarding "What do you drive most?"
//
// The vehicle is line art drawn in code, standing in a soft spotlight with a
// faint floor reflection. While unselected, a highlight glides along the
// outline every few seconds, like light catching paint in a showroom.
//
// Selecting it traces the outline in white, spins the wheels with speed
// streaks and road dashes sliding past, then the vehicle settles on its
// suspension and the headlight catches. Deselecting rewinds it gently.
// ─────────────────────────────────────────────────────────────────────────────

/// Vehicle preview that reveals itself as a Make/Model/Year form fills in,
/// instead of just swapping a label: the body outline lights up once a
/// make is confirmed, the wheel rims once a model is set, and the headlight
/// once a year is picked. Completing all three plays a one-shot light sweep
/// across it, like the vehicle switching on.
class ReactiveVehiclePreview extends StatefulWidget {
  final bool isCar;
  final bool makeDone;
  final bool modelDone;
  final bool yearDone;

  const ReactiveVehiclePreview({
    super.key,
    required this.isCar,
    required this.makeDone,
    required this.modelDone,
    required this.yearDone,
  });

  @override
  State<ReactiveVehiclePreview> createState() => _ReactiveVehiclePreviewState();
}

class _ReactiveVehiclePreviewState extends State<ReactiveVehiclePreview>
    with TickerProviderStateMixin {
  late final AnimationController _body = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: widget.makeDone ? 1 : 0,
  );
  late final AnimationController _wheels = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 500),
    value: widget.modelDone ? 1 : 0,
  );
  late final AnimationController _headlight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
    value: widget.yearDone ? 1 : 0,
  );
  late final AnimationController _ignite = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
    value: _isComplete(widget) ? 1 : 0,
  );

  static bool _isComplete(ReactiveVehiclePreview w) =>
      w.makeDone && w.modelDone && w.yearDone;

  @override
  void didUpdateWidget(ReactiveVehiclePreview old) {
    super.didUpdateWidget(old);
    _sync(_body, old.makeDone, widget.makeDone);
    _sync(_wheels, old.modelDone, widget.modelDone);
    _sync(_headlight, old.yearDone, widget.yearDone);

    final wasComplete = _isComplete(old);
    final isComplete = _isComplete(widget);
    if (isComplete && !wasComplete) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _ignite.value = 1;
      } else {
        HapticFeedback.mediumImpact();
        _ignite.forward(from: 0);
      }
    } else if (!isComplete && wasComplete) {
      _ignite.value = 0;
    }
  }

  void _sync(AnimationController controller, bool was, bool now) {
    if (now == was) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.value = now ? 1 : 0;
    } else {
      now ? controller.forward() : controller.reverse();
    }
  }

  @override
  void dispose() {
    _body.dispose();
    _wheels.dispose();
    _headlight.dispose();
    _ignite.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: Listenable.merge([_body, _wheels, _headlight, _ignite]),
      builder: (context, _) => CustomPaint(
        size: Size.infinite,
        painter: _ReactiveVehiclePainter(
          isCar: widget.isCar,
          body: _body.value,
          wheels: _wheels.value,
          headlight: _headlight.value,
          ignite: _ignite.value,
        ),
      ),
    ),
  );
}

class _ReactiveVehiclePainter extends CustomPainter {
  final bool isCar;
  final double body;
  final double wheels;
  final double headlight;
  final double ignite;

  const _ReactiveVehiclePainter({
    required this.isCar,
    required this.body,
    required this.wheels,
    required this.headlight,
    required this.ignite,
  });

  // No floor reflection here — this is a compact preview, not the showroom
  // card, so the box is just tall enough for the vehicle itself.
  static const _box = Size(200, 100);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / _box.width, size.height / _box.height);
    canvas
      ..save()
      ..translate(
        (size.width - _box.width * scale) / 2,
        (size.height - _box.height * scale) / 2,
      )
      ..scale(scale);

    final art = isCar
        ? _VehicleArtPainter._carArt()
        : _VehicleArtPainter._bikeArt();

    final dim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF5A5A5A);
    final litWidth = 1.7 / scale;

    // Body: a faint ghost from the start, traced bright once a make is set.
    // A soft fill under the outline (the closed body contour only — not the
    // window/crease detail lines) gives it some weight instead of reading
    // as bare wireframe.
    final bodyT = Curves.easeOutCubic.transform(body);
    if (bodyT > 0) {
      canvas.drawPath(
        art.lines.first,
        Paint()
          ..style = PaintingStyle.fill
          ..color = Colors.white.withValues(alpha: 0.05 * bodyT),
      );
    }
    final bodyPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = litWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;
    for (final path in art.lines) {
      canvas.drawPath(path, dim);
      if (bodyT > 0) {
        for (final metric in path.computeMetrics()) {
          canvas.drawPath(
            metric.extractPath(0, metric.length * bodyT),
            bodyPaint,
          );
        }
      }
    }

    // Wheels: dim rims by default, lit with spokes once a model is set.
    final wheelPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = litWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white.withValues(alpha: wheels.clamp(0, 1));
    for (final (c, r) in art.wheels) {
      canvas.drawCircle(c, r, dim);
      canvas.drawCircle(c, r * 0.32, dim);
      if (wheels > 0) {
        final grow = Curves.easeOutBack.transform(wheels).clamp(0.0, 1.15);
        canvas.drawCircle(c, r, wheelPaint);
        canvas.drawCircle(c, r * 0.32, wheelPaint);
        for (var i = 0; i < 5; i++) {
          final a = i * 2 * math.pi / 5;
          canvas.drawLine(
            c + Offset(math.cos(a), math.sin(a)) * r * 0.32,
            c + Offset(math.cos(a), math.sin(a)) * r * 0.82 * grow,
            wheelPaint,
          );
        }
      }
    }

    // Headlight: a dim dot by default, flickers on with a beam once a year
    // is set — the same catch-and-settle pattern as the vehicle-type cards.
    final flicker = _flicker(headlight);
    canvas.drawCircle(
      art.headlight,
      2.6,
      Paint()
        ..color = Color.lerp(const Color(0xFF5A5A5A), Colors.white, flicker)!,
    );
    if (flicker > 0) {
      canvas.drawCircle(
        art.headlight,
        8,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.4 * flicker)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      final beamPath = Path()
        ..moveTo(art.headlight.dx, art.headlight.dy - 1.5)
        ..lineTo(_box.width, art.headlight.dy - 12)
        ..lineTo(_box.width, art.headlight.dy + 18)
        ..close();
      canvas.drawPath(
        beamPath,
        Paint()
          ..shader = ui.Gradient.linear(
            art.headlight,
            Offset(_box.width, art.headlight.dy),
            [
              Colors.white.withValues(alpha: 0.3 * flicker),
              Colors.white.withValues(alpha: 0),
            ],
          )
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }

    // Ignition: once Make, Model and Year are all set, a soft glow blooms
    // from the vehicle and settles — a brief lift in brightness, not a hard
    // bar crossing the frame.
    if (ignite > 0) {
      final rise = Curves.easeOutCubic.transform(
        (ignite / 0.4).clamp(0.0, 1.0),
      );
      final fall =
          1 - Curves.easeIn.transform(((ignite - 0.4) / 0.6).clamp(0.0, 1.0));
      final bloom = math.min(rise, fall);
      if (bloom > 0.01) {
        final center = Offset(_box.width * 0.52, _box.height * 0.46);
        canvas.drawCircle(
          center,
          _box.width * 0.5,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.14 * bloom)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
        );
      }
    }

    canvas.restore();
  }

  /// On, off, dim, on — a lamp catching, same shape as the vehicle cards'.
  double _flicker(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    if (t < 0.3) return t / 0.3;
    if (t < 0.45) return 0.2;
    if (t < 0.6) return 0.85;
    if (t < 0.7) return 0.3;
    return 0.3 + (t - 0.7) / 0.3 * 0.7;
  }

  @override
  bool shouldRepaint(covariant _ReactiveVehiclePainter old) =>
      old.body != body ||
      old.wheels != wheels ||
      old.headlight != headlight ||
      old.ignite != ignite ||
      old.isCar != isCar;
}

class VehicleCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final bool isCar;
  final bool selected;
  final VoidCallback onTap;

  const VehicleCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.isCar,
    required this.selected,
    required this.onTap,
  });

  @override
  State<VehicleCard> createState() => _VehicleCardState();
}

class _VehicleCardState extends State<VehicleCard>
    with TickerProviderStateMixin {
  late final AnimationController _light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    reverseDuration: const Duration(milliseconds: 450),
    // Already chosen (e.g. coming back to this step): show it lit, no replay.
    value: widget.selected ? 1 : 0,
  );
  // Showroom shimmer. A few sweeps, then it rests, so the screen goes still.
  late final AnimationController _idle = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3000),
  );
  bool _started = false;
  bool _reduceMotion = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) return;
    // Stagger the two cards so their sweeps don't move in lockstep.
    Future.delayed(Duration(milliseconds: widget.isCar ? 500 : 1300), () {
      if (mounted) _idle.repeat(count: 4);
    });
  }

  @override
  void didUpdateWidget(VehicleCard old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) {
      _reduceMotion ? _light.value = 1 : _light.forward(from: 0);
    } else if (!widget.selected && old.selected) {
      _reduceMotion ? _light.value = 0 : _light.reverse();
    }
  }

  @override
  void dispose() {
    _light.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    return Semantics(
      label: '${widget.title}. ${widget.subtitle}',
      selected: selected,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: AnimatedScale(
          scale: selected ? 1.0 : 0.975,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutBack,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOut,
            height: 300,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: selected
                    ? const [Color(0xFF1E1E1E), Color(0xFF111111)]
                    : const [Color(0xFF151515), Color(0xFF0B0B0B)],
              ),
              border: Border.all(
                color: selected
                    ? Colors.white.withValues(alpha: 0.9)
                    : const Color(0xFF2A2A2A),
                width: selected ? 1.5 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: selected ? 0.09 : 0),
                  blurRadius: 32,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: Stack(
                children: [
                  // Soft top highlight, like light on the card's edge.
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 1,
                    child: ColoredBox(
                      color: Colors.white.withValues(
                        alpha: selected ? 0 : 0.08,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(alignment: Alignment.topRight, child: _check()),
                        Expanded(
                          child: ExcludeSemantics(
                            child: AnimatedBuilder(
                              animation: Listenable.merge([_light, _idle]),
                              builder: (context, _) => CustomPaint(
                                size: Size.infinite,
                                painter: _VehicleArtPainter(
                                  isCar: widget.isCar,
                                  light: _light.value,
                                  selected: selected,
                                  shimmer: _idle.isAnimating && !selected
                                      ? _idle.value
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 250),
                          style: TextStyle(
                            color: selected
                                ? Colors.white
                                : const Color(0xFFBDBDBD),
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                          child: Text(widget.title),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected
                                ? const Color(0xFFB4B4B4)
                                : const Color(0xFF808080),
                            fontSize: 13,
                            height: 1.3,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _check() => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: widget.selected ? Colors.white : Colors.transparent,
      border: widget.selected
          ? null
          : Border.all(color: const Color(0xFF4A4A4A), width: 1.5),
    ),
    child: AnimatedScale(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutBack,
      scale: widget.selected ? 1 : 0,
      child: const Icon(Icons.check_rounded, color: Colors.black, size: 16),
    ),
  );
}

/// Line art in a 200×100 design box, scaled to fit the available space.
class _VehicleArtPainter extends CustomPainter {
  final bool isCar;
  final double light;
  final bool selected;

  /// Idle sweep progress 0–1, or null when not sweeping.
  final double? shimmer;

  const _VehicleArtPainter({
    required this.isCar,
    required this.light,
    required this.selected,
    required this.shimmer,
  });

  // Extra room under the ground line holds the floor reflection.
  static const _box = Size(200, 118);
  static const _ground = 92.0;
  static const _reflectionDepth = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / _box.width, size.height / _box.height);
    canvas
      ..save()
      ..translate(
        (size.width - _box.width * scale) / 2,
        (size.height - _box.height * scale) / 2,
      )
      ..scale(scale);

    final art = isCar ? _carArt() : _bikeArt();
    // Outline traces itself during the first part of the animation.
    final trace = Curves.easeInOut.transform((light / 0.55).clamp(0.0, 1.0));
    // Wheels spin and the road runs while the outline traces, then ease off.
    final roll = Curves.easeOutCubic.transform((light / 0.75).clamp(0.0, 1.0));
    // How fast it's "moving" right now: up, then down to a stop.
    final speed = light <= 0 || light >= 0.75
        ? 0.0
        : math.sin(light / 0.75 * math.pi);
    final beam = selected
        ? _flicker(((light - 0.6) / 0.35).clamp(0.0, 1.0))
        : 0.0;
    // Settling on the suspension once it stops: a small damped bounce.
    final settle = ((light - 0.72) / 0.28).clamp(0.0, 1.0);
    final bounce = light <= 0.72
        ? 0.0
        : math.sin(settle * math.pi * 2.5) * (1 - settle) * 1.8;

    _spotlight(canvas, light);
    _floor(canvas, art, light);
    _road(canvas, roll, light);
    if (speed > 0) _speedStreaks(canvas, art, speed);
    if (beam > 0) {
      _headlightBeam(canvas, art.headlight.translate(0, bounce), beam);
    }

    final stroke = 1.2 / scale;
    final dim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF7A7A7A);
    // Showroom shimmer: a bright band gliding along the outline.
    final sweep = shimmer == null ? null : shimmer! / 0.55;
    if (sweep != null && sweep < 1) {
      final x = -60 + 320 * Curves.easeInOut.transform(sweep);
      dim.shader = ui.Gradient.linear(
        Offset(x - 45, 0),
        Offset(x + 45, 20),
        const [Color(0xFF6A6A6A), Color(0xFFE8E8E8), Color(0xFF6A6A6A)],
        const [0, 0.5, 1],
      );
    }
    final lit = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.white;

    _reflection(canvas, art, bounce, roll, trace, dim, lit);
    _vehicle(canvas, art, bounce, roll, trace, dim, lit);

    // Lamps: headlight glows white with a soft lens bloom; taillight grey.
    if (trace > 0) {
      final head = art.headlight.translate(0, bounce);
      if (beam > 0) {
        canvas.drawCircle(
          head,
          9,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.45 * beam)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
      canvas.drawCircle(
        head,
        2.8,
        Paint()..color = Colors.white.withValues(alpha: 0.3 + 0.7 * beam),
      );
      if (art.taillight != null) {
        canvas.drawCircle(
          art.taillight!.translate(0, bounce),
          2.2,
          Paint()..color = Colors.white.withValues(alpha: 0.5 * trace),
        );
      }
    }
    canvas.restore();
  }

  void _vehicle(
    Canvas canvas,
    _Art art,
    double bounce,
    double roll,
    double trace,
    Paint dim,
    Paint lit,
  ) {
    canvas
      ..save()
      ..translate(0, bounce);
    // A soft fill under the body contour gives the silhouette some weight,
    // instead of reading as a bare wireframe.
    if (trace > 0) {
      canvas.drawPath(
        art.lines.first,
        Paint()
          ..style = PaintingStyle.fill
          ..color = Colors.white.withValues(alpha: 0.05 * trace),
      );
    }
    for (final path in art.lines) {
      canvas.drawPath(path, dim);
      if (trace > 0) {
        for (final metric in path.computeMetrics()) {
          canvas.drawPath(metric.extractPath(0, metric.length * trace), lit);
        }
      }
    }
    canvas.restore();
    for (final (center, radius) in art.wheels) {
      _wheel(canvas, center, radius, roll, trace, dim, lit);
    }
  }

  /// Faint mirror image on the floor, fading out with depth, as on a
  /// polished showroom floor.
  void _reflection(
    Canvas canvas,
    _Art art,
    double bounce,
    double roll,
    double trace,
    Paint dim,
    Paint lit,
  ) {
    const area = Rect.fromLTWH(0, _ground, 200, _reflectionDepth);
    canvas
      ..save()
      ..clipRect(area)
      ..saveLayer(area, Paint())
      ..save()
      ..translate(0, _ground * 2)
      ..scale(1, -1);
    _vehicle(canvas, art, -bounce, roll, trace, dim, lit);
    canvas.restore();
    canvas.drawRect(
      area,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          const Offset(0, _ground),
          const Offset(0, _ground + _reflectionDepth),
          [
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0),
          ],
        ),
    );
    canvas
      ..restore()
      ..restore();
  }

  /// On, off, dim, on: a lamp catching.
  double _flicker(double t) {
    if (t <= 0) return 0;
    if (t < 0.2) return t / 0.2;
    if (t < 0.32) return 0.15;
    if (t < 0.5) return 0.8;
    if (t < 0.6) return 0.3;
    return math.min(1, 0.3 + (t - 0.6) / 0.4 * 0.7);
  }

  /// Soft pool of light the vehicle stands in.
  void _spotlight(Canvas canvas, double light) {
    const c = Offset(100, 52);
    const r = 95.0;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.05 + 0.05 * light),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  /// Floor line plus a glow under the vehicle, as on a polished floor.
  void _floor(Canvas canvas, _Art art, double light) {
    final left = art.wheels.first.$1.dx - 30;
    final right = art.wheels.last.$1.dx + 30;
    final rect = Rect.fromLTRB(left, _ground - 5, right, _ground + 5);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.07 + 0.13 * light),
            Colors.transparent,
          ],
        ).createShader(rect),
    );
    canvas.drawLine(
      const Offset(8, _ground),
      const Offset(192, _ground),
      Paint()
        ..strokeWidth = 0.8
        ..shader = ui.Gradient.linear(
          const Offset(8, 0),
          const Offset(192, 0),
          [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.18 + 0.1 * light),
            Colors.transparent,
          ],
          const [0, 0.5, 1],
        ),
    );
  }

  void _road(Canvas canvas, double roll, double light) {
    if (light <= 0) return;
    // Lane dashes sliding backwards, as if the vehicle is moving forwards.
    final dash = Paint()
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.3 * light);
    final shift = (roll * 200) % 40;
    for (var x = -40.0 - shift; x < 200; x += 40) {
      final a = x.clamp(10.0, 190.0);
      final b = (x + 16).clamp(10.0, 190.0);
      if (b > a) {
        canvas.drawLine(Offset(a, _ground + 4), Offset(b, _ground + 4), dash);
      }
    }
  }

  /// Horizontal streaks trailing behind the vehicle while it's moving.
  void _speedStreaks(Canvas canvas, _Art art, double speed) {
    final tail = art.wheels.first.$1.dx - art.wheels.first.$2 + 4;
    const rows = [(40.0, 0.7), (54.0, 1.0), (66.0, 0.55), (78.0, 0.8)];
    for (final (y, len) in rows) {
      final length = 46 * len * speed;
      canvas.drawLine(
        Offset(tail - 4 - length, y),
        Offset(tail - 4, y),
        Paint()
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..shader = ui.Gradient.linear(
            Offset(tail - 4 - length, y),
            Offset(tail - 4, y),
            [Colors.transparent, Colors.white.withValues(alpha: 0.5 * speed)],
          ),
      );
    }
  }

  void _headlightBeam(Canvas canvas, Offset from, double v) {
    final path = Path()
      ..moveTo(from.dx, from.dy - 1.5)
      ..lineTo(200, from.dy - 12)
      ..lineTo(200, from.dy + 18)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(from, Offset(200, from.dy), [
          Colors.white.withValues(alpha: 0.3 * v),
          Colors.white.withValues(alpha: 0),
        ])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
  }

  void _wheel(
    Canvas canvas,
    Offset c,
    double r,
    double roll,
    double trace,
    Paint dim,
    Paint lit,
  ) {
    final rim = trace > 0.98 ? lit : dim;
    canvas.drawCircle(c, r, rim);
    if (trace > 0 && trace <= 0.98) {
      // Rims trace in with the body.
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        math.pi * 2 * trace,
        false,
        lit,
      );
    }
    canvas.drawCircle(c, r * 0.32, rim);
    // Spokes rotate with the roll (three turns in total).
    final angle = roll * math.pi * 6;
    for (var i = 0; i < 5; i++) {
      final a = angle + i * 2 * math.pi / 5;
      canvas.drawLine(
        c + Offset(math.cos(a), math.sin(a)) * r * 0.32,
        c + Offset(math.cos(a), math.sin(a)) * r * 0.82,
        rim,
      );
    }
  }

  static _Art _carArt() {
    // Low fastback coupe, facing right. The rocker line carries two shallow
    // wheel-arch notches (quadratic, not a full-radius semicircle) that sit
    // just clear of each wheel's own rim — the previous version's arches
    // were nearly as deep as the car is tall and swallowed the beltline.
    final body = Path()
      ..moveTo(10, 72)
      ..lineTo(10, 60)
      ..quadraticBezierTo(12, 52, 26, 50)
      ..lineTo(48, 47)
      ..quadraticBezierTo(64, 32, 86, 26)
      ..quadraticBezierTo(104, 22, 122, 25)
      ..quadraticBezierTo(136, 27, 146, 38)
      ..quadraticBezierTo(152, 44, 168, 48)
      ..lineTo(180, 51)
      ..quadraticBezierTo(192, 54, 192, 63)
      ..lineTo(192, 72)
      // Front wheel arch (wheel centred on x=152, r=14 — top edge y=62):
      // peaks at y=60, just 2px clear of the tyre.
      ..lineTo(170, 72)
      ..quadraticBezierTo(166, 60, 152, 60)
      ..quadraticBezierTo(138, 60, 134, 72)
      ..lineTo(66, 72)
      // Rear wheel arch (wheel centred on x=48): same shallow shape.
      ..quadraticBezierTo(62, 60, 48, 60)
      ..quadraticBezierTo(34, 60, 30, 72)
      ..close();
    final windows = Path()
      ..moveTo(56, 47)
      ..quadraticBezierTo(70, 33, 88, 29)
      ..quadraticBezierTo(104, 26, 118, 29)
      ..quadraticBezierTo(128, 32, 134, 40)
      ..close()
      ..moveTo(92, 28)
      ..lineTo(94, 40);
    // Character line sits above both arches (y=50-54), so it reads as its
    // own beltline crease instead of overlapping them.
    final crease = Path()
      ..moveTo(40, 54)
      ..lineTo(160, 50);
    return _Art(
      lines: [body, windows, crease],
      wheels: [(const Offset(48, 76), 14), (const Offset(152, 76), 14)],
      headlight: const Offset(184, 56),
      taillight: const Offset(14, 56),
    );
  }

  static _Art _bikeArt() {
    // Sport bike, facing right. Frame and fork lines stop a few pixels
    // clear of each wheel's rim (checked by distance from its centre, not
    // just eyeballed) instead of running into the hub, which is what made
    // the previous version look like a tangle at both axles.
    final frame = Path()
      ..moveTo(100, 47)
      ..lineTo(78, 58)
      ..lineTo(58, 54); // ~21.6px from the rear wheel's centre (r=20)
    final body = Path()
      ..moveTo(60, 46)
      ..quadraticBezierTo(76, 38, 96, 36)
      ..quadraticBezierTo(110, 28, 126, 31)
      ..quadraticBezierTo(136, 33, 140, 39)
      ..quadraticBezierTo(132, 44, 120, 47)
      ..quadraticBezierTo(108, 50, 94, 50)
      ..quadraticBezierTo(80, 50, 70, 48)
      ..quadraticBezierTo(62, 47, 60, 46)
      ..close();
    final fork = Path()
      ..moveTo(136, 28)
      ..lineTo(150, 50) // ~22.8px from the front wheel's centre
      ..moveTo(130, 23)
      ..lineTo(144, 25);
    final engine = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(86, 52, 26, 14),
          const Radius.circular(5),
        ),
      );
    // Sits between the wheels, clear of both (closest point ~26px from the
    // rear wheel's centre).
    final exhaust = Path()
      ..moveTo(70, 62)
      ..lineTo(100, 66)
      ..moveTo(70, 66)
      ..lineTo(98, 69);
    return _Art(
      lines: [body, frame, fork, engine, exhaust],
      wheels: [(const Offset(46, 72), 20), (const Offset(156, 72), 20)],
      headlight: const Offset(140, 33),
      taillight: const Offset(62, 47),
    );
  }

  @override
  bool shouldRepaint(covariant _VehicleArtPainter old) =>
      old.light != light ||
      old.selected != selected ||
      old.isCar != isCar ||
      old.shimmer != shimmer;
}

class _Art {
  final List<Path> lines;
  final List<(Offset, double)> wheels;
  final Offset headlight;
  final Offset? taillight;

  const _Art({
    required this.lines,
    required this.wheels,
    required this.headlight,
    this.taillight,
  });
}

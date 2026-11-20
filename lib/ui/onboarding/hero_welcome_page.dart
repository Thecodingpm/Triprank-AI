import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:trip_pulse_ai/core/locale/locale_provider.dart';
import 'package:trip_pulse_ai/l10n/app_localizations.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Hero Welcome Page — first onboarding screen
//
// A long-exposure night highway, drawn in code: headlight and taillight
// streaks flow along a curving road towards a distant skyline, with soft fog
// and fine grain for depth. The mark glides in from the splash's centre
// position and the headline lands word by word. Monochrome only, to match the
// onboarding. A language switcher sits top right; picking a language swaps
// the text at once and replays the headline reveal.
//
// Terms and Privacy live on the paywall and in the profile, where the App
// Store requires them, so they're not repeated here.
//
// With Reduce Motion on, a still frame of the scene and the text are shown.
// ─────────────────────────────────────────────────────────────────────────────

const _logoSize = 40.0;

class HeroWelcomePage extends ConsumerStatefulWidget {
  final VoidCallback onGetStarted;
  final VoidCallback onSignInTap;

  const HeroWelcomePage({
    super.key,
    required this.onGetStarted,
    required this.onSignInTap,
  });

  @override
  ConsumerState<HeroWelcomePage> createState() => _HeroWelcomePageState();
}

class _HeroWelcomePageState extends ConsumerState<HeroWelcomePage>
    with TickerProviderStateMixin {
  static const _introMs = 2400;
  static const _relabelMs = 1100;

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _introMs),
  );
  // Replays the headline reveal after the language changes. Starts finished
  // so it has no effect until then.
  late final AnimationController _relabel = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: _relabelMs),
    value: 1,
  );
  // Clock for the highway. Runs for a while, then rests on a still frame
  // that reads like a long-exposure photo.
  late final AnimationController _scene = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 40),
  );

  final _tilt = ValueNotifier(Offset.zero);
  StreamSubscription<AccelerometerEvent>? _tiltSub;
  Offset? _tiltBase;

  Timer? _lineTimer;
  int _line = 0;
  bool _started = false;
  bool _reduceMotion = false;
  Locale? _shownLocale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final locale = Localizations.maybeLocaleOf(context);
    if (_shownLocale != null && locale != _shownLocale && !_reduceMotion) {
      _relabel.forward(from: 0);
    }
    _shownLocale = locale;

    if (_started) return;
    _started = true;

    _lineTimer = Timer(const Duration(milliseconds: 1700), () {
      _lineTimer = Timer.periodic(const Duration(milliseconds: 2600), (_) {
        if (mounted) setState(() => _line++);
      });
    });

    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _intro.value = 1;
      _scene.value = 0.3;
      return;
    }
    _intro.forward();
    _scene.forward();
    _listenForTilt();
  }

  @override
  void dispose() {
    _lineTimer?.cancel();
    _tiltSub?.cancel();
    _intro.dispose();
    _relabel.dispose();
    _scene.dispose();
    _tilt.dispose();
    super.dispose();
  }

  /// Small parallax from how the phone is held, relative to the first reading.
  void _listenForTilt() {
    try {
      _tiltSub =
          accelerometerEventStream(
            samplingPeriod: SensorInterval.uiInterval,
          ).listen((e) {
            final reading = Offset(e.x, e.y);
            _tiltBase ??= reading;
            final d = reading - _tiltBase!;
            final target = Offset(
              (d.dx / 4).clamp(-1.0, 1.0),
              (d.dy / 4).clamp(-1.0, 1.0),
            );
            _tilt.value = Offset.lerp(_tilt.value, target, 0.12)!;
          }, onError: (_) {});
    } catch (_) {
      // No accelerometer (e.g. simulator): the scene just stays put.
    }
  }

  /// Translations, falling back to English where none are set up (tests).
  AppLocalizations get _l10n =>
      AppLocalizations.of(context) ??
      lookupAppLocalizations(const Locale('en'));

  /// Progress of the intro between two timestamps, eased.
  double _at(int startMs, int endMs, [Curve curve = Curves.easeOutCubic]) {
    final t = ((_intro.value * _introMs - startMs) / (endMs - startMs)).clamp(
      0.0,
      1.0,
    );
    return curve.transform(t);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    body: LayoutBuilder(
      builder: (context, box) => AnimatedBuilder(
        animation: Listenable.merge([_intro, _relabel]),
        builder: (context, _) => Stack(
          fit: StackFit.expand,
          children: [
            _sceneLayer(),
            // Keep the text readable over the scene.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xCC000000),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xF2000000),
                  ],
                  stops: [0, 0.32, 0.55, 0.88],
                ),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.95,
                  colors: [Colors.transparent, Color(0x99000000)],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                child: Column(
                  children: [
                    // Room for the mark, which is positioned separately so it
                    // can glide in from the splash's centre.
                    const SizedBox(height: _logoSize + 28),
                    _headline(),
                    const SizedBox(height: 12),
                    _rotatingLine(),
                    const Spacer(),
                    _actions(),
                  ],
                ),
              ),
            ),
            _mark(box.biggest),
            _languageButton(),
          ],
        ),
      ),
    ),
  );

  Widget _sceneLayer() => AnimatedBuilder(
    animation: Listenable.merge([_scene, _tilt]),
    builder: (context, _) {
      final t = _scene.value;
      final tilt = _tilt.value;
      return ClipRect(
        child: Transform.translate(
          // A touch of parallax from the tilt.
          offset: Offset(-tilt.dx * 10, tilt.dy * 8),
          child: Transform.scale(
            // Slow push towards the horizon, with overscan for the parallax.
            scale: 1.04 + 0.04 * t,
            alignment: const Alignment(0, -0.1),
            child: CustomPaint(
              size: Size.infinite,
              painter: _NightDrivePainter(
                seconds: t * _scene.duration!.inMilliseconds / 1000,
                reveal: _at(0, 1100, Curves.easeOut),
              ),
            ),
          ),
        ),
      );
    },
  );

  /// The mark starts exactly where the splash left it, then glides up and
  /// shrinks into the header.
  Widget _mark(Size screen) {
    final pad = MediaQuery.paddingOf(context);
    final startSize = (screen.width * 0.22).clamp(76.0, 108.0);
    final t = _at(250, 1050, Curves.easeInOutCubic);
    final size = ui.lerpDouble(startSize, _logoSize, t)!;
    final center = Offset.lerp(
      Offset(screen.width / 2, screen.height / 2),
      Offset(screen.width / 2, pad.top + 24 + _logoSize / 2),
      t,
    )!;
    return Positioned(
      left: center.dx - size / 2,
      top: center.dy - size / 2,
      width: size,
      height: size,
      child: Opacity(
        opacity: _at(0, 220),
        child: Semantics(
          label: 'TripRank',
          child: const Image(
            image: AssetImage('assets/icons/app_icon_glyph.png'),
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }

  /// Small globe + language code in the top-right corner, level with the
  /// mark. No background, so it doesn't compete with the scene; the padding
  /// keeps the tap target comfortably large.
  Widget _languageButton() {
    final pad = MediaQuery.paddingOf(context);
    final code = (Localizations.maybeLocaleOf(context)?.languageCode ?? 'en')
        .toUpperCase();
    final name = _nameFor(Localizations.maybeLocaleOf(context));
    const tapHeight = 44.0;
    return Positioned(
      top: pad.top + 24 + (_logoSize - tapHeight) / 2,
      right: 12,
      child: Opacity(
        opacity: _at(1500, 1900),
        child: Semantics(
          button: true,
          label: '${_l10n.languageTitle}: $name',
          child: ExcludeSemantics(
            child: GestureDetector(
              onTap: _openLanguagePicker,
              behavior: HitTestBehavior.opaque,
              child: SizedBox(
                height: tapHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.language_rounded,
                        size: 14,
                        color: Colors.white60,
                      ),
                      const SizedBox(width: 4),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Text(
                          code,
                          key: ValueKey(code),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _nameFor(Locale? locale) {
    for (final (l, name) in appLanguages) {
      if (l.languageCode == locale?.languageCode) return name;
    }
    return 'English';
  }

  void _openLanguagePicker() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, ref, _) {
          final picked = ref.watch(localeProvider);
          final l10n =
              AppLocalizations.of(sheetContext) ??
              lookupAppLocalizations(const Locale('en'));

          Future<void> choose(Locale? locale) async {
            HapticFeedback.selectionClick();
            await ref.read(localeProvider.notifier).setLocale(locale);
            // Let the checkmark land before the sheet slides away.
            await Future<void>.delayed(const Duration(milliseconds: 220));
            if (sheetContext.mounted) Navigator.of(sheetContext).pop();
          }

          Widget option(String label, bool selected, VoidCallback onTap) =>
              ListTile(
                onTap: onTap,
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 16,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
                trailing: AnimatedOpacity(
                  opacity: selected ? 1 : 0,
                  duration: const Duration(milliseconds: 180),
                  child: const Icon(Icons.check_rounded, color: Colors.white),
                ),
              );

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.75,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        l10n.languageTitle,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        option(
                          l10n.languageAutomatic,
                          picked == null,
                          () => choose(null),
                        ),
                        for (final (locale, name) in appLanguages)
                          option(
                            name,
                            picked?.languageCode == locale.languageCode,
                            () => choose(locale),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _headline() {
    final text = _l10n.welcomeHeadline;
    // Languages without spaces between words reveal character by character.
    final spaced = text.contains(' ');
    final units = spaced ? text.split(' ') : text.characters.toList();
    return Semantics(
      header: true,
      label: text,
      child: ExcludeSemantics(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: spaced ? 10 : 0,
          children: [
            for (final (i, unit) in units.indexed) _word(unit, i, units.length),
          ],
        ),
      ),
    );
  }

  /// Each word rises and un-blurs in turn, on the intro and again after a
  /// language change.
  Widget _word(String word, int index, int count) {
    final step = math.min(110.0, 600.0 / count);
    final start = 1000 + index * step;
    final intro = Curves.easeOutCubic.transform(
      ((_intro.value * _introMs - start) / 520).clamp(0.0, 1.0),
    );
    final relabel = Curves.easeOutCubic.transform(
      ((_relabel.value * _relabelMs - index * step) / 520).clamp(0.0, 1.0),
    );
    final t = math.min(intro, relabel);
    final blur = (1 - t) * 10;
    Widget text = Text(
      word,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 36,
        height: 1.15,
        fontWeight: FontWeight.w600,
        letterSpacing: -1,
      ),
    );
    if (blur > 0.3) {
      text = ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: text,
      );
    }
    return Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 18 * (1 - t)), child: text),
    );
  }

  Widget _rotatingLine() {
    final lines = [
      _l10n.welcomeTaglineScore,
      _l10n.welcomeTaglineLeaderboard,
      _l10n.welcomeTaglineReplay,
    ];
    final text = lines[_line % lines.length];
    return Opacity(
      opacity: _at(1600, 2000),
      child: SizedBox(
        height: 24,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, 0.5),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: Text(
            text,
            key: ValueKey(text),
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _actions() {
    final buttonIn = _at(1300, 1800, Curves.easeOutBack);
    return Column(
      children: [
        Opacity(
          opacity: _at(1300, 1700),
          child: Transform.translate(
            offset: Offset(0, 30 * (1 - buttonIn)),
            child: SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  shape: const StadiumBorder(),
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  widget.onGetStarted();
                },
                child: Text(
                  _l10n.welcomeGetStarted,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Opacity(
          opacity: _at(1500, 1900),
          child: TextButton(
            onPressed: widget.onSignInTap,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white70,
              minimumSize: const Size(44, 44),
            ),
            child: Text(
              _l10n.welcomeSignIn,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }
}

/// Fixed random details (skyline, windows, grain) so the scene is the same
/// on every launch. Positions are in 0–1 of the screen.
class _SceneDetails {
  final List<Rect> buildings;
  final List<Offset> windows;
  final List<Offset> grain;

  const _SceneDetails(this.buildings, this.windows, this.grain);

  static final instance = _generate();

  static _SceneDetails _generate() {
    final rnd = math.Random(5);
    final buildings = <Rect>[];
    final windows = <Offset>[];
    var x = -0.02;
    while (x < 1.02) {
      final w = 0.025 + rnd.nextDouble() * 0.06;
      // Taller towers towards the middle, where the road meets the horizon.
      final centre = 1 - ((x + w / 2) - 0.5).abs() * 1.4;
      final h = (0.015 + rnd.nextDouble() * 0.075) * (0.45 + 0.55 * centre);
      buildings.add(Rect.fromLTWH(x, -h, w, h));
      for (var i = 0; i < (w * h * 9000).round(); i++) {
        if (rnd.nextDouble() < 0.35) {
          windows.add(
            Offset(x + rnd.nextDouble() * w, -rnd.nextDouble() * h * 0.92),
          );
        }
      }
      x += w + rnd.nextDouble() * 0.006;
    }
    final grain = [
      for (var i = 0; i < 2400; i++) Offset(rnd.nextDouble(), rnd.nextDouble()),
    ];
    return _SceneDetails(buildings, windows, grain);
  }
}

/// Night highway towards a skyline. Lanes curve out from the vanishing point;
/// oncoming headlights rush towards the viewer and taillights drift away.
class _NightDrivePainter extends CustomPainter {
  final double seconds;
  final double reveal;

  const _NightDrivePainter({required this.seconds, required this.reveal});

  // Vanishing point, as a fraction of the screen.
  static const _vx = 0.5;
  static const _vy = 0.46;
  static const _lanes = 8;
  static const _streaksPerLane = 4;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final horizon = Offset(w * _vx, h * _vy);
    final details = _SceneDetails.instance;

    // Sky to road: several dark levels rather than one flat black.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          const [
            Color(0xFF000000),
            Color(0xFF0B0B0C),
            Color(0xFF060606),
            Color(0xFF020202),
          ],
          const [0, 0.46, 0.62, 1],
        ),
    );

    // Slow-drifting fog banks.
    for (var i = 0; i < 3; i++) {
      final drift = math.sin(seconds * 0.12 + i * 2.1) * 0.06;
      final c = Offset(
        w * (0.2 + 0.3 * i + drift),
        h * (0.4 + 0.07 * math.sin(i * 1.7)),
      );
      final r = w * (0.55 + 0.1 * i);
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.045 * reveal),
              Colors.transparent,
            ],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }

    // Glow where the city light meets the horizon.
    canvas.drawOval(
      Rect.fromCenter(center: horizon, width: w * 1.6, height: h * 0.22),
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                Colors.white.withValues(alpha: 0.11 * reveal),
                Colors.transparent,
              ],
            ).createShader(
              Rect.fromCenter(
                center: horizon,
                width: w * 1.6,
                height: h * 0.22,
              ),
            ),
    );

    // Skyline silhouette with a scatter of lit windows.
    final skyline = Paint()
      ..color = const Color(0xFF0E0E10).withValues(alpha: reveal);
    for (final b in details.buildings) {
      canvas.drawRect(
        Rect.fromLTWH(
          b.left * w,
          horizon.dy + b.top * h,
          b.width * w,
          b.height * h,
        ),
        skyline,
      );
    }
    final window = Paint()..strokeWidth = 1.4;
    for (final (i, p) in details.windows.indexed) {
      // A few windows slowly switch on and off.
      final twinkle = i % 7 == 0
          ? 0.5 + 0.5 * math.sin(seconds * 0.8 + i)
          : 1.0;
      window.color = Colors.white.withValues(
        alpha: (0.10 + (i % 5) * 0.04) * twinkle * reveal,
      );
      canvas.drawPoints(ui.PointMode.points, [
        Offset(p.dx * w, horizon.dy + p.dy * h),
      ], window);
    }

    // Light trails.
    for (var lane = 0; lane < _lanes; lane++) {
      final oncoming = lane < _lanes / 2;
      final speed = 0.09 + (lane % 3) * 0.022;
      for (var k = 0; k < _streaksPerLane; k++) {
        final phase = (k / _streaksPerLane + lane * 0.137) % 1;
        var u = (phase + seconds * speed) % 1;
        if (!oncoming) u = 1 - u;
        _streak(canvas, size, lane, u, oncoming);
      }
    }

    // Fine grain over everything to avoid banding and add texture.
    final grain = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.035 * reveal);
    canvas.drawPoints(ui.PointMode.points, [
      for (final g in details.grain) Offset(g.dx * w, g.dy * h),
    ], grain);
  }

  /// Point on a lane's curve. [s] runs 0 at the horizon to 1 off-screen.
  Offset _lanePoint(Size size, int lane, double s) {
    final w = size.width;
    final h = size.height;
    final spread = lane - (_lanes - 1) / 2;
    final start = Offset(w * _vx + spread * w * 0.004, h * _vy + 2);
    final end = Offset(w * (0.5 + spread * 0.24), h * 1.12);
    // The road bends right on its way out, then straightens.
    final control = Offset(
      ui.lerpDouble(start.dx, end.dx, 0.15)! + w * 0.22,
      ui.lerpDouble(start.dy, end.dy, 0.5)!,
    );
    final a = (1 - s) * (1 - s);
    final b = 2 * (1 - s) * s;
    final c = s * s;
    return start * a + control * b + end * c;
  }

  /// One streak whose head is at [u] (0 horizon → 1 viewer).
  void _streak(Canvas canvas, Size size, int lane, double u, bool oncoming) {
    // Perspective: things near the horizon move and grow slowly.
    double s(double v) => v * v;
    const length = 0.16;
    final head = u.clamp(0.0, 1.0);
    final tail = (u - length).clamp(0.0, 1.0);
    if (head - tail < 0.01) return;

    final fadeIn = (s(head) / 0.04).clamp(0.0, 1.0);
    final fadeOut = ((1 - head) / 0.12).clamp(0.0, 1.0);
    final alpha = fadeIn * fadeOut * reveal * (oncoming ? 1.0 : 0.55);
    if (alpha <= 0) return;

    final path = Path();
    for (var i = 0; i <= 10; i++) {
      final v = ui.lerpDouble(tail, head, i / 10)!;
      final p = _lanePoint(size, lane, s(v));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    final width = ui.lerpDouble(0.6, 5.0, s(head))!;
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width * 3
        ..color = Colors.white.withValues(alpha: 0.22 * alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 1.6 + 1),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = width
        ..color = (oncoming ? Colors.white : const Color(0xFFBDBDBD))
            .withValues(alpha: 0.9 * alpha),
    );
  }

  @override
  bool shouldRepaint(covariant _NightDrivePainter old) =>
      old.seconds != seconds || old.reveal != reveal;
}

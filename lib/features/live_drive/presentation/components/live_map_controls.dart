import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/maps/domain/heading_fusion.dart';
import 'package:trip_pulse_ai/features/maps/presentation/live_heading_controller.dart';

/// Floating map controls for Live Drive cockpit.
///
/// Provides quick access to recenter/follow and a live compass.
///
/// The compass is driven by real data: the dial rotates with the actual map
/// camera bearing, and the readout beneath it shows the phone's true-north
/// heading from the device magnetometer (fused with GPS course at speed).
/// Tapping it resets the map to north-up.
class LiveMapControls extends StatelessWidget {
  final bool isFollowing;
  final VoidCallback onRecenter;
  final VoidCallback? onToggleOrientation;
  final VoidCallback? onOpenHud;

  /// Static map bearing, used only when [headingController] is not supplied.
  final double mapBearing;

  /// Live source of camera bearing, device heading and calibration state.
  final LiveHeadingController? headingController;
  final VoidCallback? onResetNorth;

  const LiveMapControls({
    super.key,
    required this.isFollowing,
    required this.onRecenter,
    this.onToggleOrientation,
    this.onOpenHud,
    this.mapBearing = 0,
    this.headingController,
    this.onResetNorth,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Recenter / Follow Button
        Semantics(
          label: isFollowing
              ? 'Camera following vehicle'
              : 'Recenter map on vehicle',
          button: true,
          child: _ControlButton(
            icon: Icons.near_me_rounded,
            color: isFollowing ? Colors.white : Colors.white60,
            backgroundColor: const Color(0xEE111111),
            borderColor: isFollowing
                ? const Color(0xFF4A4A4A)
                : const Color(0xFF262626),
            onTap: onRecenter,
          ),
        ),
        if (onResetNorth != null) ...[
          const SizedBox(height: 8),
          Semantics(
            label: 'Compass. Tap to reset map to north.',
            button: true,
            child: LiveCompass(
              controller: headingController,
              fallbackBearing: mapBearing,
              onTap: onResetNorth!,
            ),
          ),
        ],
        if (onToggleOrientation != null) ...[
          const SizedBox(height: 8),
          _ControlButton(
            icon: Icons.explore_rounded,
            color: Colors.white70,
            onTap: onToggleOrientation!,
          ),
        ],
        if (onOpenHud != null) ...[
          const SizedBox(height: 8),
          _ControlButton(
            icon: Icons.view_in_ar_rounded,
            color: Colors.white70,
            borderColor: const Color(0xFF262626),
            onTap: onOpenHud!,
          ),
        ],
      ],
    );
  }
}

/// Compass dial with N/E/S/W markers plus a live heading readout.
class LiveCompass extends StatelessWidget {
  final LiveHeadingController? controller;
  final double fallbackBearing;
  final VoidCallback onTap;

  const LiveCompass({
    super.key,
    required this.controller,
    required this.onTap,
    this.fallbackBearing = 0,
  });

  static const double _dialSize = 50;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _dialSize,
            height: _dialSize,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: c == null
                      ? CustomPaint(
                          painter: CompassRosePainter(bearing: fallbackBearing),
                        )
                      : ValueListenableBuilder<double>(
                          valueListenable: c.cameraBearing,
                          builder: (context, bearing, _) => CustomPaint(
                            painter: CompassRosePainter(bearing: bearing),
                          ),
                        ),
                ),
                if (c != null)
                  Positioned(
                    top: -1,
                    right: -1,
                    child: ValueListenableBuilder<bool>(
                      valueListenable: c.needsCalibration,
                      builder: (context, needs, _) => needs
                          ? Tooltip(
                              message:
                                  'Compass needs calibration. Move your phone in a figure 8.',
                              child: Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFF9F0A),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF111111),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
              ],
            ),
          ),
          if (c != null)
            ValueListenableBuilder<bool>(
              valueListenable: c.hasCompass,
              builder: (context, available, _) {
                if (!available) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: _HeadingReadout(heading: c.heading),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _HeadingReadout extends StatelessWidget {
  final ValueListenable<double> heading;

  const _HeadingReadout({required this.heading});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: heading,
      builder: (context, value, _) {
        final deg = normalizeDegrees(value).round() % 360;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xEE111111),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF303030), width: 0.8),
          ),
          child: Text(
            '$deg° ${cardinalLabel(value)}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        );
      },
    );
  }
}

/// Paints a compass dial that rotates with the map.
///
/// [bearing] is the map camera bearing (degrees clockwise from true north).
/// North therefore always points at true north, the way a physical compass
/// does. Cardinal letters stay upright so they remain readable.
class CompassRosePainter extends CustomPainter {
  final double bearing;

  const CompassRosePainter({required this.bearing});

  static const Color _north = Color(0xFFFF453A);
  static const Color _ink = Color(0xFFFFFFFF);

  static final Map<String, TextPainter> _letters = {};

  static TextPainter _letter(String text, Color color, double size) {
    final key = '$text-${color.toARGB32()}-$size';
    return _letters.putIfAbsent(key, () {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: size,
            fontWeight: FontWeight.w900,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      return tp;
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final rad = -bearing * math.pi / 180;

    // Glass base + rim.
    canvas.drawShadow(
      Path()..addOval(Rect.fromCircle(center: center, radius: r - 1)),
      const Color(0xFF000000),
      4,
      true,
    );
    canvas.drawCircle(center, r - 1, Paint()..color = const Color(0xEE111111));
    canvas.drawCircle(
      center,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF303030),
    );

    // Rotating dial: tick marks and needle.
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rad);

    final tickPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1;
    for (var i = 0; i < 36; i++) {
      if (i % 9 == 0) continue; // cardinals get letters instead of ticks
      final long = i % 3 == 0;
      tickPaint.color = _ink.withValues(alpha: long ? 0.55 : 0.28);
      final outer = r - 3.5;
      final inner = outer - (long ? 4.5 : 2.5);
      canvas.save();
      canvas.rotate(i * 10 * math.pi / 180);
      canvas.drawLine(Offset(0, -outer), Offset(0, -inner), tickPaint);
      canvas.restore();
    }

    const needleLen = 9.0;
    const needleHalfWidth = 2.8;
    canvas.drawPath(
      Path()
        ..moveTo(0, -needleLen)
        ..lineTo(needleHalfWidth, 0)
        ..lineTo(-needleHalfWidth, 0)
        ..close(),
      Paint()..color = _north,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, needleLen)
        ..lineTo(needleHalfWidth, 0)
        ..lineTo(-needleHalfWidth, 0)
        ..close(),
      Paint()..color = _ink.withValues(alpha: 0.5),
    );
    canvas.restore();

    canvas.drawCircle(center, 1.6, Paint()..color = const Color(0xFF111111));

    // Cardinal letters ride the rotating circle but stay upright.
    const letterRadius = 15.5;
    const cardinals = ['N', 'E', 'S', 'W'];
    for (var i = 0; i < 4; i++) {
      final theta = rad + i * math.pi / 2;
      final isNorth = i == 0;
      final tp = _letter(
        cardinals[i],
        isNorth ? _north : _ink.withValues(alpha: 0.78),
        isNorth ? 10.5 : 8.5,
      );
      final pos =
          center +
          Offset(math.sin(theta), -math.cos(theta)) * letterRadius -
          Offset(tp.width / 2, tp.height / 2);
      tp.paint(canvas, pos);
    }

    // Fixed marker showing where "up" on the screen is.
    canvas.drawPath(
      Path()
        ..moveTo(center.dx - 3, 1.5)
        ..lineTo(center.dx + 3, 1.5)
        ..lineTo(center.dx, 6)
        ..close(),
      Paint()..color = _ink,
    );
  }

  @override
  bool shouldRepaint(covariant CompassRosePainter oldDelegate) =>
      oldDelegate.bearing != bearing;
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color backgroundColor;
  final Color borderColor;
  final VoidCallback onTap;

  const _ControlButton({
    required this.icon,
    required this.color,
    this.backgroundColor = const Color(0xEE111111),
    this.borderColor = const Color(0xFF222222),
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: backgroundColor,
          shape: BoxShape.circle,
          border: Border.all(color: borderColor, width: 0.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0xCC000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}

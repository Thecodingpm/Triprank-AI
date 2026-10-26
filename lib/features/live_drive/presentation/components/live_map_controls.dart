import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/maps/presentation/live_heading_controller.dart';

import 'live_drive_palette.dart';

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
        if (onResetNorth != null) ...[
          Semantics(
            label: 'Compass. Tap to reset map to north.',
            button: true,
            child: LiveCompass(
              controller: headingController,
              fallbackBearing: mapBearing,
              onTap: onResetNorth!,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Semantics(
          label: isFollowing
              ? 'Camera following vehicle'
              : 'Recenter map on vehicle',
          button: true,
          child: _ControlButton(
            icon: Icons.near_me_rounded,
            color: isFollowing ? Colors.white : Colors.white60,
            onTap: onRecenter,
          ),
        ),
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

  static const double _dialSize = 44;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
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
                top: 1,
                right: 1,
                child: ValueListenableBuilder<bool>(
                  valueListenable: c.needsCalibration,
                  builder: (context, needs, _) => needs
                      ? Tooltip(
                          message:
                              'Compass needs calibration. Move your phone in a figure 8.',
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF9F0A),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: LiveDrivePalette.card,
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
    );
  }
}

/// Paints a compass that rotates with the map: N/E/S/W (north in red) around
/// a red/white needle on a round glass button.
///
/// [bearing] is the map camera bearing (degrees clockwise from true north),
/// so the needle always points at true north. Letters stay upright.
class CompassRosePainter extends CustomPainter {
  final double bearing;

  const CompassRosePainter({required this.bearing});

  static const Color _north = Color(0xFFFF453A);
  static final List<TextPainter> _letters = [
    for (final (text, color) in const [
      ('N', _north),
      ('E', Color(0xD9FFFFFF)),
      ('S', Color(0xD9FFFFFF)),
      ('W', Color(0xD9FFFFFF)),
    ])
      TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: text == 'N' ? 9 : 7.5,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final rad = -bearing * math.pi / 180;

    canvas.drawShadow(
      Path()..addOval(Rect.fromCircle(center: center, radius: r - 1)),
      const Color(0xFF000000),
      5,
      true,
    );
    canvas.drawCircle(center, r - 1, Paint()..color = LiveDrivePalette.glass);
    canvas.drawCircle(
      center,
      r - 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = LiveDrivePalette.glassBorder,
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rad);
    const needleLen = 7.0;
    const halfWidth = 2.8;
    canvas.drawPath(
      Path()
        ..moveTo(0, -needleLen)
        ..lineTo(halfWidth, 0)
        ..lineTo(-halfWidth, 0)
        ..close(),
      Paint()..color = _north,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, needleLen)
        ..lineTo(halfWidth, 0)
        ..lineTo(-halfWidth, 0)
        ..close(),
      Paint()..color = Colors.white,
    );
    canvas.restore();

    // Cardinal letters ride the rotating dial but stay upright.
    final letterRadius = r - 7.5;
    for (var i = 0; i < 4; i++) {
      final letter = _letters[i];
      final theta = rad + i * math.pi / 2;
      final letterCenter =
          center + Offset(math.sin(theta), -math.cos(theta)) * letterRadius;
      letter.paint(
        canvas,
        letterCenter - Offset(letter.width / 2, letter.height / 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CompassRosePainter oldDelegate) =>
      oldDelegate.bearing != bearing;
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color borderColor;
  final VoidCallback onTap;

  const _ControlButton({
    required this.icon,
    required this.color,
    this.borderColor = LiveDrivePalette.glassBorder,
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
          color: LiveDrivePalette.glass,
          shape: BoxShape.circle,
          border: Border.all(color: borderColor),
          boxShadow: LiveDrivePalette.floatingShadow,
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}

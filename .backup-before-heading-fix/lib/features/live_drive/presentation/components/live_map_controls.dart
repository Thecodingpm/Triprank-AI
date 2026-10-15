import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Floating map controls for Live Drive cockpit.
///
/// Provides quick access to recenter/follow and north-up orientation.
class LiveMapControls extends StatelessWidget {
  final bool isFollowing;
  final VoidCallback onRecenter;
  final VoidCallback? onToggleOrientation;
  final VoidCallback? onOpenHud;
  final double mapBearing;
  final VoidCallback? onResetNorth;

  const LiveMapControls({
    super.key,
    required this.isFollowing,
    required this.onRecenter,
    this.onToggleOrientation,
    this.onOpenHud,
    this.mapBearing = 0,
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
            child: _CompassButton(bearing: mapBearing, onTap: onResetNorth!),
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

class _CompassButton extends StatelessWidget {
  final double bearing;
  final VoidCallback onTap;

  const _CompassButton({required this.bearing, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: const Color(0xEE111111),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF303030)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x99000000),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Positioned(
              top: 4,
              child: Text(
                'N',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Transform.rotate(
              angle: -bearing * math.pi / 180,
              child: const Icon(
                Icons.navigation_rounded,
                size: 22,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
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

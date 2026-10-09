import 'package:flutter/material.dart';

/// Floating map controls for Live Drive cockpit.
///
/// Provides quick access to recenter/follow, orientation, and Windshield HUD.
class LiveMapControls extends StatelessWidget {
  final bool isFollowing;
  final VoidCallback onRecenter;
  final VoidCallback? onToggleOrientation;
  final VoidCallback? onOpenHud;

  const LiveMapControls({
    super.key,
    required this.isFollowing,
    required this.onRecenter,
    this.onToggleOrientation,
    this.onOpenHud,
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
            color: isFollowing ? const Color(0xFFFFB800) : Colors.white60,
            backgroundColor: isFollowing
                ? const Color(0x33FFB800)
                : const Color(0xEE111111),
            borderColor: isFollowing
                ? const Color(0xFFFFB800).withValues(alpha: 0.6)
                : const Color(0xFF222222),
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
            color: const Color(0xFFFFB800),
            borderColor: const Color(0xFFFFB800).withValues(alpha: 0.4),
            onTap: onOpenHud!,
          ),
        ],
      ],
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
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: borderColor, width: 0.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0xCC000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }
}

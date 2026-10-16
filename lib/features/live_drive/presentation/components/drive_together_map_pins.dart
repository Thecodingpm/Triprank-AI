import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_progress.dart';
import 'package:trip_pulse_ai/ui/widgets/avatune_avatar.dart';

/// Destination map beacon for shared Drive Together sessions.
class DestinationMapPin extends StatelessWidget {
  final DriveTogetherDestination destination;
  final VoidCallback? onTap;

  const DestinationMapPin({super.key, required this.destination, this.onTap});

  @override
  Widget build(BuildContext context) {
    final title = destination.name.split(',').first.trim();

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF0F1218).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF4DB8FF), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4DB8FF).withValues(alpha: 0.35),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.flag_rounded,
                  color: Color(0xFF4DB8FF),
                  size: 14,
                ),
                const SizedBox(width: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 130),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          // Downward pointer tip
          CustomPaint(
            size: const Size(10, 6),
            painter: _PinTipPainter(color: const Color(0xFF4DB8FF)),
          ),
        ],
      ),
    );
  }
}

class _PinTipPainter extends CustomPainter {
  final Color color;
  const _PinTipPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _PinTipPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Live map pin for a Drive Together participant.
class GroupParticipantPin extends StatelessWidget {
  final String name;
  final String avatarId;
  final DriveTogetherParticipantState state;
  final PresenceFreshness freshness;
  final double? speedKmh;
  final VoidCallback? onTap;

  const GroupParticipantPin({
    super.key,
    required this.name,
    required this.avatarId,
    required this.state,
    required this.freshness,
    this.speedKmh,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isArrived = state == DriveTogetherParticipantState.arrived;
    final isStale = freshness == PresenceFreshness.stale;

    final borderColor = isArrived
        ? const Color(0xFF34C759) // Emerald
        : (isStale ? const Color(0xFF5A6275) : const Color(0xFFFF9500)); // Amber / orange

    final statusText = isArrived
        ? '✓ ARRIVED'
        : (isStale
            ? 'Offline'
            : (speedKmh != null ? '${speedKmh!.round()} km/h' : 'Active'));

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF12151D).withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor, width: 1),
              boxShadow: [
                BoxShadow(
                  color: borderColor.withValues(alpha: 0.25),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipOval(
                  child: Opacity(
                    opacity: isStale ? 0.5 : 1,
                    child: AvatarImage(avatarId: avatarId, size: 16),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color: isStale ? Colors.white60 : Colors.white,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '· $statusText',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    color: borderColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: borderColor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

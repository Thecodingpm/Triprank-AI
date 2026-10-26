import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_progress.dart';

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

typedef ParticipantPinStyle = ({Color accent, String statusText, bool dimmed});

/// Visual state of a Drive Together participant's live map pin.
ParticipantPinStyle participantPinStyle({
  required DriveTogetherParticipantState state,
  required PresenceFreshness freshness,
  double? speedKmh,
}) {
  final isArrived = state == DriveTogetherParticipantState.arrived;
  final isStale = freshness == PresenceFreshness.stale;
  return (
    accent: isArrived
        ? const Color(0xFF34C759)
        : (isStale ? const Color(0xFF5A6275) : const Color(0xFFFF9500)),
    statusText: isArrived
        ? '✓ ARRIVED'
        : (isStale
              ? 'Offline'
              : (speedKmh != null ? '${speedKmh.round()} km/h' : 'Active')),
    dimmed: isStale,
  );
}

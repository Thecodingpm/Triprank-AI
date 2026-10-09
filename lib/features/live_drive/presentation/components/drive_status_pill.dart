import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

/// Top floating status pill indicating active driving mode.
class DriveStatusPill extends StatelessWidget {
  final RecordingState recordingState;
  final bool isAutoDetected;
  final bool isTemporaryStop;

  const DriveStatusPill({
    super.key,
    required this.recordingState,
    this.isAutoDetected = false,
    this.isTemporaryStop = false,
  });

  @override
  Widget build(BuildContext context) {
    Color dotColor;
    String label;
    Color borderColor;

    if (recordingState == RecordingState.idle) {
      dotColor = const Color(0xFF6B7280);
      label = 'READY TO DRIVE';
      borderColor = const Color(0xFF1E2538);
    } else if (isTemporaryStop || recordingState == RecordingState.paused) {
      dotColor = const Color(0xFFFFB800);
      label = 'STOPPED TEMPORARILY';
      borderColor = const Color(0xFFFFB800).withValues(alpha: 0.4);
    } else if (recordingState == RecordingState.recording) {
      dotColor = const Color(0xFFFFB800);
      label = isAutoDetected ? 'AUTO DRIVE' : 'ACTIVE DRIVE';
      borderColor = const Color(0xFFFFB800).withValues(alpha: 0.5);
    } else {
      dotColor = const Color(0xFF9E9E9E);
      label = 'FINALIZING...';
      borderColor = const Color(0xFF222222);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xEE111111),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: dotColor.withValues(alpha: 0.6),
                  blurRadius: 4,
                  spreadRadius: 0.5,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

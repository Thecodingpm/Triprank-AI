import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';

/// Modal/card presenting an immediate summary preview upon trip completion.
class TripCompletePreview extends StatelessWidget {
  final Trip trip;
  final String formattedDistance;
  final String formattedDuration;
  final String formattedTopSpeed;
  final double scoreValue;
  final String scoreGrade;
  final VoidCallback onViewRecap;
  final VoidCallback onDismiss;

  const TripCompletePreview({
    super.key,
    required this.trip,
    required this.formattedDistance,
    required this.formattedDuration,
    required this.formattedTopSpeed,
    required this.scoreValue,
    required this.scoreGrade,
    required this.onViewRecap,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xF70D111A),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: const Color(0xFF00F0FF).withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: const Color(0xFF00F0FF).withValues(alpha: 0.12),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00F0FF).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_rounded,
                      color: Color(0xFF00F0FF),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'DRIVE COMPLETE',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.5,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white54,
                  size: 20,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Core Summary Grid
          Row(
            children: [
              Expanded(
                child: _PreviewStat(
                  label: 'DISTANCE',
                  value: formattedDistance,
                  accentColor: const Color(0xFF00F0FF),
                ),
              ),
              Container(width: 1, height: 36, color: const Color(0xFF1E2538)),
              Expanded(
                child: _PreviewStat(
                  label: 'DURATION',
                  value: formattedDuration,
                ),
              ),
              Container(width: 1, height: 36, color: const Color(0xFF1E2538)),
              Expanded(
                child: _PreviewStat(
                  label: 'DRIVER INDEX',
                  value: '${scoreValue.toStringAsFixed(0)} ($scoreGrade)',
                  accentColor: const Color(0xFF00F0FF),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Primary Button: View Full Recap
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: onViewRecap,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00F0FF),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'VIEW FULL RECAP',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(Icons.arrow_forward_rounded, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? accentColor;

  const _PreviewStat({
    required this.label,
    required this.value,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.2,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w900,
            color: accentColor ?? Colors.white,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

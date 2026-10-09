import 'package:flutter/material.dart';

/// Automotive digital live speed display.
///
/// Designed to be readable at a glance in < 1 second.
/// Uses large tabular typography, subtle frosted background, and clear unit indication.
class LiveSpeedDisplay extends StatelessWidget {
  final double speedKmh;
  final String formattedSpeed;
  final String speedUnitLabel;
  final VoidCallback? onToggleUnit;
  final bool isRecording;

  const LiveSpeedDisplay({
    super.key,
    required this.speedKmh,
    required this.formattedSpeed,
    required this.speedUnitLabel,
    this.onToggleUnit,
    this.isRecording = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Current speed: $formattedSpeed $speedUnitLabel',
      button: onToggleUnit != null,
      onTap: onToggleUnit,
      child: GestureDetector(
        onTap: onToggleUnit,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: const Color(0xEE111111),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF222222), width: 0.8),
            boxShadow: const [
              BoxShadow(
                color: Color(0xCC000000),
                blurRadius: 12,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formattedSpeed,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 40,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  letterSpacing: -1,
                  color: Colors.white,
                  height: 1.0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1A1A),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: const Color(0xFF333333),
                    width: 0.8,
                  ),
                ),
                child: Text(
                  speedUnitLabel.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                    color: Color(0xFFFFB800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

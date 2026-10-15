import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';

/// Compact floating bottom telemetry panel with expandable secondary metrics.
class TripTelemetryBar extends StatelessWidget {
  final String formattedDistance;
  final String formattedDuration;
  final String formattedAvgSpeed;
  final String formattedTopSpeed;
  final double scoreValue;
  final String scoreGrade;
  final double longitudinalG;
  final double lateralG;
  final CalibrationState calibrationState;
  final int eventCount;
  final bool isExpanded;
  final VoidCallback onToggleExpand;

  const TripTelemetryBar({
    super.key,
    required this.formattedDistance,
    required this.formattedDuration,
    required this.formattedAvgSpeed,
    required this.formattedTopSpeed,
    required this.scoreValue,
    required this.scoreGrade,
    required this.longitudinalG,
    required this.lateralG,
    this.calibrationState = CalibrationState.calibrated,
    this.eventCount = 0,
    required this.isExpanded,
    required this.onToggleExpand,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xEE111111),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF222222), width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0xCC000000),
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Primary row: Distance | Time | Avg Speed | Expand
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: _MetricCell(
                    label: 'DISTANCE',
                    value: formattedDistance,
                  ),
                ),
                _VerticalDivider(),
                Expanded(
                  child: _MetricCell(
                    label: 'DURATION',
                    value: formattedDuration,
                  ),
                ),
                _VerticalDivider(),
                Expanded(
                  child: _MetricCell(
                    label: 'AVG SPEED',
                    value: formattedAvgSpeed,
                  ),
                ),
                const SizedBox(width: 2),
                IconButton(
                  onPressed: onToggleExpand,
                  icon: Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                    color: Colors.white54,
                    size: 20,
                  ),
                  tooltip: isExpanded
                      ? 'Collapse telemetry'
                      : 'Expand telemetry',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                ),
              ],
            ),
          ),

          // Secondary row: keep optional details useful and non-technical.
          if (isExpanded) ...[
            Container(height: 1, color: const Color(0xFF222222)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.speed_rounded,
                    size: 18,
                    color: Colors.white54,
                  ),
                  const SizedBox(width: 9),
                  const Text(
                    'Top speed',
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    formattedTopSpeed,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  final String label;
  final String value;

  const _MetricCell({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 8.0,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.0,
            color: Colors.white.withValues(alpha: 0.4),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: const Color(0xFF222222),
    );
  }
}

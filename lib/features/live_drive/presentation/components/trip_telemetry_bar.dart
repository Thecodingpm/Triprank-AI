import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';
import 'g_force_indicator.dart';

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
                    accentColor: const Color(0xFFFFB800),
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

          // Secondary row (expanded state)
          if (isExpanded) ...[
            Container(height: 1, color: const Color(0xFF222222)),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Driver Index Pill
                      _DriverIndexBadge(
                        scoreValue: scoreValue,
                        scoreGrade: scoreGrade,
                      ),
                      // Top Speed (clean presentation, non-racing)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'PEAK SPEED',
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.5,
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formattedTopSpeed,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  // G-Force Indicator & Event Count
                  Row(
                    children: [
                      Expanded(
                        child: GForceIndicator(
                          longitudinalG: longitudinalG,
                          lateralG: lateralG,
                          calibrationState: calibrationState,
                        ),
                      ),
                      if (eventCount > 0) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xCC131824),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: const Color(0xFF283248),
                              width: 0.8,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                'EVENTS',
                                style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.2,
                                  color: Colors.white.withValues(alpha: 0.4),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$eventCount',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF00F0FF),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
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
  final Color? accentColor;

  const _MetricCell({
    required this.label,
    required this.value,
    this.accentColor,
  });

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

class _DriverIndexBadge extends StatelessWidget {
  final double scoreValue;
  final String scoreGrade;

  const _DriverIndexBadge({required this.scoreValue, required this.scoreGrade});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF333333), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFFFB800),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              scoreGrade,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w900,
                color: Colors.black,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            scoreValue.toStringAsFixed(0),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: Color(0xFFFFB800),
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'INDEX',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:trip_pulse_ai/features/tracking/domain/vehicle_motion_config.dart';

import 'live_drive_palette.dart';

/// Live trip stats for the bottom sheet: a drag handle (tap or swipe up to
/// reveal average and top speed) above a card of distance, duration and
/// current speed.
class TripTelemetryBar extends StatefulWidget {
  final String formattedDistance;
  final String formattedDuration;
  final String formattedSpeed;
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
    required this.formattedSpeed,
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
  State<TripTelemetryBar> createState() => _TripTelemetryBarState();
}

class _TripTelemetryBarState extends State<TripTelemetryBar>
    with SingleTickerProviderStateMixin {
  // Approximate height of the extra row; only used to turn finger travel
  // into open/closed progress, so it doesn't need to be exact.
  static const double _extraHeight = 70;
  static const SpringDescription _spring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 36,
  );

  // 0 = collapsed, 1 = expanded. Follows the finger during a drag.
  late final AnimationController _open = AnimationController.unbounded(
    vsync: this,
    value: widget.isExpanded ? 1 : 0,
  );

  @override
  void didUpdateWidget(TripTelemetryBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isExpanded != widget.isExpanded) {
      _settle(widget.isExpanded ? 1 : 0);
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _settle(double to, {double velocity = 0}) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _open.value = to;
      return;
    }
    _open.animateWith(SpringSimulation(_spring, _open.value, to, velocity));
  }

  void _onDragUpdate(DragUpdateDetails details) {
    _open.stop();
    _open.value = (_open.value - details.delta.dy / _extraHeight).clamp(
      0.0,
      1.0,
    );
  }

  void _onDragEnd(DragEndDetails details) {
    // Upward fling = negative dy; convert to progress units per second.
    final velocity = -(details.primaryVelocity ?? 0) / _extraHeight;
    final bool expand;
    if (velocity.abs() > 2) {
      expand = velocity > 0;
    } else {
      // A third of the way toward the other state is enough to commit.
      expand = widget.isExpanded ? _open.value > 0.65 : _open.value > 0.35;
    }
    if (expand != widget.isExpanded) {
      widget.onToggleExpand();
    }
    _settle(expand ? 1 : 0, velocity: velocity);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: w.isExpanded ? 'Collapse telemetry' : 'Expand telemetry',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: w.onToggleExpand,
            onVerticalDragUpdate: _onDragUpdate,
            onVerticalDragEnd: _onDragEnd,
            child: SizedBox(
              height: 26,
              width: double.infinity,
              child: Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: LiveDrivePalette.handle,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: LiveDrivePalette.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: LiveDrivePalette.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: _MetricCell(
                        icon: Icons.route_rounded,
                        label: 'Distance',
                        value: w.formattedDistance,
                      ),
                    ),
                    const _VerticalDivider(),
                    Expanded(
                      child: _MetricCell(
                        icon: Icons.schedule_rounded,
                        label: 'Duration',
                        value: w.formattedDuration,
                      ),
                    ),
                    const _VerticalDivider(),
                    Expanded(
                      child: _MetricCell(
                        icon: Icons.speed_rounded,
                        label: 'Speed',
                        value: w.formattedSpeed,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedBuilder(
                animation: _open,
                builder: (context, child) {
                  final t = _open.value.clamp(0.0, 1.0);
                  if (t == 0) return const SizedBox.shrink();
                  return ClipRect(
                    child: Align(
                      alignment: Alignment.topCenter,
                      heightFactor: t,
                      child: Opacity(opacity: t, child: child),
                    ),
                  );
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 12),
                    Container(height: 1, color: LiveDrivePalette.divider),
                    const SizedBox(height: 12),
                    IntrinsicHeight(
                      child: Row(
                        children: [
                          Expanded(
                            child: _MetricCell(
                              icon: Icons.av_timer_rounded,
                              label: 'Avg speed',
                              value: w.formattedAvgSpeed,
                            ),
                          ),
                          const _VerticalDivider(),
                          Expanded(
                            child: _MetricCell(
                              icon: Icons.trending_up_rounded,
                              label: 'Top speed',
                              value: w.formattedTopSpeed,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MetricCell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _MetricCell({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 22, color: LiveDrivePalette.icon),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: LiveDrivePalette.label,
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  const _VerticalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: LiveDrivePalette.divider,
    );
  }
}

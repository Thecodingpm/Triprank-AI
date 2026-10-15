import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';

class LiveDeltaBar extends ConsumerWidget {
  final double
  distanceLeadMeters; // positive if you are leading, negative if opponent leads
  final double mySpeed;
  final double opponentSpeed;

  const LiveDeltaBar({
    super.key,
    required this.distanceLeadMeters,
    required this.mySpeed,
    required this.opponentSpeed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unit = ref.watch(unitProvider);
    final isLeading = distanceLeadMeters > 0;
    final isTied = distanceLeadMeters.abs() < 2.0;
    final leadAbs = distanceLeadMeters.abs();
    final leadFormatted = unit.isImperial
        ? (leadAbs >= 1609.34
              ? '${(leadAbs / 1609.34).toStringAsFixed(2)} mi'
              : '${(leadAbs * 3.28084).toStringAsFixed(0)} ft')
        : (leadAbs >= 1000
              ? '${(leadAbs / 1000).toStringAsFixed(2)} km'
              : '${leadAbs.toStringAsFixed(0)} m');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF101016),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF20202E), width: 1.0),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isTied
                          ? Colors.white38
                          : (isLeading
                                ? const Color(0xFF00E676)
                                : const Color(0xFFFF5252)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isTied
                        ? 'TIED POSITION'
                        : (isLeading ? 'YOU ARE LEADING' : 'OPPONENT LEADING'),
                    style: TextStyle(
                      color: isTied
                          ? Colors.white70
                          : (isLeading
                                ? const Color(0xFF00E676)
                                : const Color(0xFFFF5252)),
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
              Text(
                isTied
                    ? '±0 ${unit.isImperial ? "ft" : "m"}'
                    : '${isLeading ? '+' : '-'}$leadFormatted',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // ── Dual Delta Indicator ──
          Row(
            children: [
              // You
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOU',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unit.formatSpeed(mySpeed),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              // Split Line
              Container(width: 1, height: 24, color: const Color(0xFF222230)),
              // Opponent
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'RIVAL',
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unit.formatSpeed(opponentSpeed),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

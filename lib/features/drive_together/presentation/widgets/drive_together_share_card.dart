import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_recap_models.dart';

/// High-resolution 4:5 social share card (1080 x 1350) for Drive Together recaps.
class DriveTogetherShareCard extends StatelessWidget {
  final DriveTogetherRecap recap;
  final UnitState unit;

  static const double cardWidth = 1080;
  static const double cardHeight = 1350;

  const DriveTogetherShareCard({
    super.key,
    required this.recap,
    this.unit = const UnitState(system: UnitSystem.metric),
  });

  @override
  Widget build(BuildContext context) {
    final session = recap.session;
    final destination = session.destination;
    final results = recap.results;
    final completedCount = results.length;
    final dateStr = session.startedAt != null
        ? DateFormat('EEEE, MMMM d • h:mm a').format(session.startedAt!)
        : 'Drive Together';

    final totalDistance = recap.totalGroupDistanceKm;
    final longestDuration = recap.longestDuration;

    return FittedBox(
      fit: BoxFit.contain,
      child: Container(
        width: cardWidth,
        height: cardHeight,
        padding: const EdgeInsets.all(64),
        decoration: BoxDecoration(
          color: const Color(0xFF080808),
          borderRadius: BorderRadius.circular(36),
          border: Border.all(color: const Color(0xFF242426), width: 3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Brand & Tag
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TripRank',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 42,
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                    letterSpacing: -1.5,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E1F24),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFF32343D)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.group_rounded,
                        color: Color(0xFFE5A93C),
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'DRIVE TOGETHER',
                        style: const TextStyle(
                          color: Color(0xFFE5A93C),
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 40),

            // Title / Destination
            Text(
              destination != null ? destination.name : 'Convoy Drive',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 60,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.5,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '$dateStr  •  $completedCount Drivers',
              style: const TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 24,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 40),

            // Stats row (Combined Convoy Totals)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 32),
              decoration: BoxDecoration(
                color: const Color(0xFF121214),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFF27272A), width: 2),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ShareStat(
                      label: 'GROUP DISTANCE',
                      value: unit.formatDistanceValue(totalDistance),
                      unit: unit.distanceLabelLower,
                    ),
                  ),
                  Container(
                    width: 2,
                    height: 50,
                    color: const Color(0xFF27272A),
                  ),
                  Expanded(
                    child: _ShareStat(
                      label: 'DRIVE TIME',
                      value: _formatDurationValue(longestDuration),
                      unit: _formatDurationUnit(longestDuration),
                    ),
                  ),
                  if (recap.averageDriverIndex != null) ...[
                    Container(
                      width: 2,
                      height: 50,
                      color: const Color(0xFF27272A),
                    ),
                    Expanded(
                      child: _ShareStat(
                        label: 'AVG INDEX',
                        value: '${recap.averageDriverIndex!.round()}',
                        unit: 'pts',
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 36),

            // Drivers section
            const Text(
              'DRIVERS',
              style: TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.0,
              ),
            ),
            const SizedBox(height: 16),

            // Participant rows with responsive collapse for large groups
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF121214),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFF27272A), width: 2),
                ),
                child: _buildDriverList(results),
              ),
            ),
            const SizedBox(height: 24),

            // Footer
            Row(
              children: [
                if (recap.highlights.isNotEmpty) ...[
                  Expanded(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.emoji_events_rounded,
                          color: Color(0xFFE5A93C),
                          size: 26,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            '${recap.highlights.first.title}: ${recap.highlights.first.formattedWinners}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFE5A93C),
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 16),
                ] else ...[
                  const Spacer(),
                ],
                const Text(
                  'Tracked with TripRank',
                  style: TextStyle(
                    color: Color(0xFF636366),
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDriverList(List<DriveTogetherParticipantResult> results) {
    const maxVisibleDrivers = 4;
    final showCollapsed = results.length > maxVisibleDrivers;
    final visibleDrivers = showCollapsed
        ? results.take(maxVisibleDrivers - 1).toList()
        : results;
    final hiddenCount = results.length - visibleDrivers.length;

    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        for (final driver in visibleDrivers) ...[
          _DriverRow(driver: driver, unit: unit),
        ],
        if (showCollapsed && hiddenCount > 0) ...[
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
            decoration: BoxDecoration(
              color: const Color(0xFF1B1B1E),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.more_horiz_rounded,
                  color: Colors.white60,
                  size: 28,
                ),
                const SizedBox(width: 16),
                Text(
                  '+$hiddenCount more drivers in convoy',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _formatDurationValue(Duration d) {
    if (d.inHours > 0) return '${d.inHours}h ${d.inMinutes % 60}';
    return '${d.inMinutes}';
  }

  String _formatDurationUnit(Duration d) {
    if (d.inHours > 0) return 'm';
    return 'min';
  }
}

class _DriverRow extends StatelessWidget {
  final DriveTogetherParticipantResult driver;
  final UnitState unit;

  const _DriverRow({required this.driver, required this.unit});

  @override
  Widget build(BuildContext context) {
    final score = driver.driverIndex?.round();
    final initial = driver.displayName.isNotEmpty
        ? driver.displayName[0].toUpperCase()
        : 'D';

    return Row(
      children: [
        // Avatar circle
        CircleAvatar(
          radius: 28,
          backgroundColor: const Color(0xFF2C2C2E),
          child: Text(
            initial,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 20),

        // Name & stats
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                driver.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                driver.hasValidTrip
                    ? '${unit.formatDistance(driver.distanceKm)}  •  ${driver.duration.inMinutes} min'
                    : (driver.isArrived ? 'Arrived' : 'Completed'),
                style: const TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 18,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),

        // Driver Index Badge
        if (score != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF261E14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5A93C), width: 1.5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$score',
                  style: const TextStyle(
                    color: Color(0xFFE5A93C),
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 4),
                const Text(
                  'pts',
                  style: TextStyle(
                    color: Color(0xFFD4A359),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF1C1C1E),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF323236), width: 1.5),
            ),
            child: const Text(
              '--',
              style: TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ShareStat extends StatelessWidget {
  final String label;
  final String value;
  final String unit;

  const _ShareStat({
    required this.label,
    required this.value,
    required this.unit,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8E8E93),
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 38,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.0,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              unit,
              style: const TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 20,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

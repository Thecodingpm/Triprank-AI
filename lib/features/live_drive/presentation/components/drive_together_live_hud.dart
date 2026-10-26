import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_models.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_progress.dart';

/// Compact glanceable HUD showing Drive Together group progress during Active Drive.
class DriveTogetherLiveHud extends StatefulWidget {
  final DriveTogetherSession session;
  final List<DriveTogetherParticipantProgress> progressList;
  final Map<String, String> participantNames;
  final String currentUid;
  final VoidCallback? onFitGroup;
  final bool isMetric;

  const DriveTogetherLiveHud({
    super.key,
    required this.session,
    required this.progressList,
    required this.participantNames,
    required this.currentUid,
    this.onFitGroup,
    this.isMetric = true,
  });

  @override
  State<DriveTogetherLiveHud> createState() => _DriveTogetherLiveHudState();
}

class _DriveTogetherLiveHudState extends State<DriveTogetherLiveHud> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final destination = widget.session.destination;
    final totalCount = widget.progressList.length;

    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1218).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: destination != null
              ? const Color(0xFF4DB8FF).withValues(alpha: 0.25)
              : Colors.white.withValues(alpha: 0.12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Pill
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    destination != null
                        ? Icons.location_on_rounded
                        : Icons.groups_rounded,
                    color: destination != null
                        ? const Color(0xFF4DB8FF)
                        : Colors.white70,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'DRIVE TOGETHER',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '$totalCount',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (destination != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            destination.name.split(',').first,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: Colors.white54,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),

          // Expanded Content
          if (_expanded) ...[
            Divider(
              color: Colors.white.withValues(alpha: 0.08),
              height: 1,
              thickness: 1,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in widget.progressList) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: item.isArrived
                                  ? const Color(0xFF34C759)
                                  : (item.freshness == PresenceFreshness.stale
                                        ? Colors.white30
                                        : const Color(0xFF4DB8FF)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              item.userId == widget.currentUid
                                  ? 'You'
                                  : (widget.participantNames[item.userId] ??
                                        'Driver'),
                              style: TextStyle(
                                color: item.freshness == PresenceFreshness.stale
                                    ? Colors.white54
                                    : Colors.white,
                                fontSize: 12,
                                fontWeight: item.userId == widget.currentUid
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            item.formatDistance(isMetric: widget.isMetric),
                            style: TextStyle(
                              color: item.isArrived
                                  ? const Color(0xFF34C759)
                                  : (item.freshness == PresenceFreshness.stale
                                        ? Colors.white38
                                        : Colors.white70),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (widget.onFitGroup != null) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: widget.onFitGroup,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.crop_free_rounded,
                              color: Color(0xFF4DB8FF),
                              size: 14,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Fit Group on Map',
                              style: TextStyle(
                                color: Color(0xFF4DB8FF),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

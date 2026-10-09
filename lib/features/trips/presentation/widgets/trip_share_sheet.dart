import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import '../services/trip_share_service.dart';
import 'trip_share_card.dart';

/// Modal bottom sheet providing a preview of the shareable card,
/// route privacy options, and triggering the system share sheet.
class TripShareSheet extends ConsumerStatefulWidget {
  final Trip trip;
  final VoidCallback? onShared;

  const TripShareSheet({super.key, required this.trip, this.onShared});

  static Future<void> show(
    BuildContext context, {
    required Trip trip,
    VoidCallback? onShared,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TripShareSheet(trip: trip, onShared: onShared),
    );
  }

  @override
  ConsumerState<TripShareSheet> createState() => _TripShareSheetState();
}

class _TripShareSheetState extends ConsumerState<TripShareSheet> {
  final GlobalKey _cardKey = GlobalKey();
  bool _showRoute = true;
  bool _privacyTrim = true;
  bool _isExporting = false;
  Vehicle _vehicle = Vehicle.empty;

  @override
  void initState() {
    super.initState();
    _loadVehicle();
  }

  Future<void> _loadVehicle() async {
    try {
      final v = await ref.read(userProfileServiceProvider).getVehicle();
      if (mounted) setState(() => _vehicle = v);
    } catch (_) {}
  }

  Future<void> _handleShare() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final analytics = widget.trip.analytics;
      final score = analytics?.overallScore.round() ?? 100;
      final grade = analytics?.grade ?? 'A+';
      final shareText =
          'Finished a drive with TripRank AI! Driver Index: $score/100 (Grade $grade) 🚗 #TripRank #DriveSmart';

      final success = await TripShareService.captureAndShare(
        repaintKey: _cardKey,
        shareText: shareText,
        pixelRatio: 2.0,
      );

      if (success && mounted) {
        widget.onShared?.call();
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(unitProvider);
    final maxHeight = MediaQuery.of(context).size.height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: Color(0xFF0F1116),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Color(0xFF222634), width: 1.5)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Sheet Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'SHARE DRIVE',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white70,
                      size: 20,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Scrollable Content
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  children: [
                    // Card Preview Sized cleanly
                    Center(
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 12),
                        constraints: const BoxConstraints(
                          maxWidth: 320,
                          maxHeight: 400,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x88000000),
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        child: FittedBox(
                          fit: BoxFit.contain,
                          child: RepaintBoundary(
                            key: _cardKey,
                            child: TripShareCard(
                              trip: widget.trip,
                              showRoute: _showRoute,
                              privacyTrim: _privacyTrim,
                              vehicle: _vehicle,
                              unit: unit,
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Privacy Controls Container
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141722),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF222838)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'SHOW ROUTE',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.5,
                                      color: Colors.white,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Display polyline visual on the card',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Colors.white38,
                                    ),
                                  ),
                                ],
                              ),
                              Switch(
                                value: _showRoute,
                                activeThumbColor: const Color(0xFFFFB800),
                                activeTrackColor: const Color(
                                  0xFFFFB800,
                                ).withValues(alpha: 0.3),
                                inactiveThumbColor: Colors.white54,
                                inactiveTrackColor: const Color(0xFF222838),
                                onChanged: (val) {
                                  setState(() => _showRoute = val);
                                },
                              ),
                            ],
                          ),
                          if (_showRoute) ...[
                            const Divider(color: Color(0xFF222838), height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'PRIVACY CROPPING',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                    SizedBox(height: 2),
                                    Text(
                                      'Trim 300m near start and destination',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.white38,
                                      ),
                                    ),
                                  ],
                                ),
                                Switch(
                                  value: _privacyTrim,
                                  activeThumbColor: const Color(0xFFFFB800),
                                  activeTrackColor: const Color(
                                    0xFFFFB800,
                                  ).withValues(alpha: 0.3),
                                  inactiveThumbColor: Colors.white54,
                                  inactiveTrackColor: const Color(0xFF222838),
                                  onChanged: (val) {
                                    setState(() => _privacyTrim = val);
                                  },
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),

            // Share Action Button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isExporting ? null : _handleShare,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFB800),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 0,
                  ),
                  child: _isExporting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.black,
                          ),
                        )
                      : const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.share_outlined, size: 20),
                            SizedBox(width: 10),
                            Text(
                              'EXPORT & SHARE',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

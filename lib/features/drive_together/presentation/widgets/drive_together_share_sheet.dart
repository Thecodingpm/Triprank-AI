import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/features/drive_together/domain/drive_together_recap_models.dart';
import 'package:trip_pulse_ai/features/trips/presentation/services/trip_share_service.dart';
import 'drive_together_share_card.dart';

/// Modal bottom sheet providing a preview of the Drive Together share card
/// and triggering the system share sheet.
class DriveTogetherShareSheet extends ConsumerStatefulWidget {
  final DriveTogetherRecap recap;
  final VoidCallback? onShared;

  const DriveTogetherShareSheet({
    super.key,
    required this.recap,
    this.onShared,
  });

  static Future<void> show(
    BuildContext context, {
    required DriveTogetherRecap recap,
    VoidCallback? onShared,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DriveTogetherShareSheet(recap: recap, onShared: onShared),
    );
  }

  @override
  ConsumerState<DriveTogetherShareSheet> createState() =>
      _DriveTogetherShareSheetState();
}

class _DriveTogetherShareSheetState
    extends ConsumerState<DriveTogetherShareSheet> {
  final GlobalKey _cardKey = GlobalKey();
  bool _isExporting = false;

  Future<void> _handleShare() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final recap = widget.recap;
      final driverCount = recap.results.length;
      final destinationName = recap.session.destination?.name;
      final shareText = destinationName != null
          ? 'Completed a Drive Together convoy to $destinationName with $driverCount drivers on TripRank! 🚗💨 #TripRank #DriveTogether'
          : 'Completed a Drive Together convoy with $driverCount drivers on TripRank! 🚗💨 #TripRank #DriveTogether';

      final success = await TripShareService.captureAndShare(
        repaintKey: _cardKey,
        shareText: shareText,
        pixelRatio: 1.5,
        sharePositionOrigin: TripShareService.resolveShareOrigin(context),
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
                    'SHARE DRIVE TOGETHER',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.5,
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

            // Card Preview Area
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                child: Center(
                  child: RepaintBoundary(
                    key: _cardKey,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: 360,
                        maxHeight: 450,
                      ),
                      child: DriveTogetherShareCard(
                        recap: widget.recap,
                        unit: unit,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Share Action Button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: _isExporting ? null : _handleShare,
                  icon: _isExporting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const Icon(Icons.share_rounded, size: 20),
                  label: Text(
                    _isExporting ? 'Preparing Card…' : 'Share to Social',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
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

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/core/units/unit_provider.dart';
import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/maps/domain/car_marker_catalog.dart';
import 'package:trip_pulse_ai/features/trip_recording/models/trip.dart';
import 'package:trip_pulse_ai/features/trips/presentation/services/mapbox_static_map_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';
import '../services/trip_share_service.dart';
import 'trip_share_card.dart';

/// Modal bottom sheet providing a preview of the Story share card
/// and native OS share sheet export.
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
  final GlobalKey _shareButtonKey = GlobalKey();
  bool _isExporting = false;
  Vehicle _vehicle = Vehicle.empty;
  String _displayName = 'Driver';
  String? _avatarId;
  CarMarkerOption _carMarker = CarMarkerOption.defaultOption;
  Uint8List? _mapSnapshotBytes;

  @override
  void initState() {
    super.initState();
    _loadIdentityAndVehicle();
    _loadMapSnapshot();
  }

  Future<void> _loadIdentityAndVehicle() async {
    try {
      final profileService = ref.read(userProfileServiceProvider);
      final results = await Future.wait<Object?>([
        profileService.getVehicle(),
        profileService.getDisplayName(),
        profileService.getAvatarId(),
        CarMarkerCatalog.getSelected(),
      ]);
      if (!mounted) return;
      setState(() {
        _vehicle = results[0] as Vehicle;
        _displayName = (results[1] as String?) ?? 'Driver';
        _avatarId = results[2] as String?;
        _carMarker = results[3] as CarMarkerOption;
      });
    } catch (_) {}
  }

  Future<void> _loadMapSnapshot() async {
    if (widget.trip.route.length < 2) {
      if (mounted && _mapSnapshotBytes != null) {
        setState(() => _mapSnapshotBytes = null);
      }
      return;
    }

    final bytes = await MapboxStaticMapService.fetchDarkMapSnapshot(
      route: widget.trip.route,
    );
    if (!mounted) return;
    setState(() => _mapSnapshotBytes = bytes);
  }

  Future<void> _handleShare() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    try {
      final shareOrigin = TripShareService.resolveShareOrigin(
        _shareButtonKey.currentContext ?? context,
      );
      final success = await TripShareService.captureAndShare(
        repaintKey: _cardKey,
        shareText: 'Check out my drive on TripRank!',
        pixelRatio: 1.0,
        sharePositionOrigin: shareOrigin,
      );

      if (!mounted) return;
      if (success) {
        widget.onShared?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open share sheet. Try again.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unit = ref.watch(unitProvider);
    final maxHeight = MediaQuery.of(context).size.height * 0.9;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: Color(0xFF0E1015),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: Color(0xFF232734), width: 1.2)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'SHARE STORY CARD',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.8,
                      color: Colors.white,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                      size: 22,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Story Card Preview
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(
                      maxWidth: 270,
                      maxHeight: 480,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x99000000),
                          blurRadius: 28,
                          offset: Offset(0, 12),
                        ),
                      ],
                    ),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: RepaintBoundary(
                        key: _cardKey,
                        child: TripShareCard(
                          trip: widget.trip,
                          showRoute: true,
                          privacyTrim: false,
                          vehicle: _vehicle,
                          unit: unit,
                          displayName: _displayName,
                          avatarId: _avatarId,
                          carMarker: _carMarker,
                          mapSnapshotBytes: _mapSnapshotBytes,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Share Action Button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  key: _shareButtonKey,
                  onPressed: _isExporting ? null : _handleShare,
                  icon: _isExporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.black,
                          ),
                        )
                      : const Icon(Icons.ios_share_rounded, size: 19),
                  label: Text(
                    _isExporting ? 'PREPARING STORY...' : 'SHARE STORY',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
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

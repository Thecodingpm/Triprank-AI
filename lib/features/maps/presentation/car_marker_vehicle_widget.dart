import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/car_marker_catalog.dart';
import 'automotive_location_puck.dart';

/// Renders the user's selected car marker (Settings → Car Marker), rotated
/// to face [bearing]. Falls back to the built-in dot-and-cone pointer until
/// the selection loads and whenever the user hasn't picked a custom marker.
class CarMarkerVehicleWidget extends ConsumerWidget {
  final double bearing;
  final double size;

  const CarMarkerVehicleWidget({
    super.key,
    required this.bearing,
    this.size = 76,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedCarMarkerProvider).asData?.value;
    if (selected == null || selected.isDefault) {
      return AutomotiveLocationPuck(heading: bearing, size: size);
    }
    return Transform.rotate(
      angle: bearing * math.pi / 180,
      child: Image.asset(
        selected.assetPath!,
        width: size,
        height: size,
        fit: BoxFit.contain,
      ),
    );
  }
}

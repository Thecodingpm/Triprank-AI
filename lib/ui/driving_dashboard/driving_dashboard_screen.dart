import 'package:flutter/material.dart';
import 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';

export 'package:trip_pulse_ai/features/live_drive/presentation/live_drive_screen.dart';

/// Legacy driving dashboard screen.
///
/// Marked deprecated in Chunk 9 — canonical screen is [LiveDriveScreen].
/// Redirects directly to [LiveDriveScreen] for seamless backward compatibility.
@Deprecated('Use LiveDriveScreen instead')
class DrivingDashboardScreen extends StatelessWidget {
  const DrivingDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LiveDriveScreen();
  }
}

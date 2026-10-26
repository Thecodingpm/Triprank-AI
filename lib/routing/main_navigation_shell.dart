import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';

/// Single shared navigation shell providing a persistent bottom navigation bar
/// across Dashboard, Analytics, Leaderboard, and friend battles.
class MainNavigationShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  /// GlobalKey for the RANK tab so product tour spotlight can locate it.
  static final GlobalKey rankTabKey = GlobalKey();

  const MainNavigationShell({super.key, required this.navigationShell});

  void _onTap(int index) {
    navigationShell.goBranch(
      index,
      // If tapping the already active branch, navigate to its initial location (root)
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasScope =
        context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
            null ||
        context.findAncestorWidgetOfExactType<ProviderScope>() != null;

    if (!hasScope) {
      return _buildShell(context, isDriving: false);
    }

    return Consumer(
      builder: (context, ref, child) {
        final currentIndex = navigationShell.currentIndex;
        final recordingState = ref.watch(tripRecordingProvider);
        final isDriving =
            currentIndex == 0 && recordingState.status != RecordingState.idle;
        return _buildShell(context, isDriving: isDriving);
      },
    );
  }

  Widget _buildShell(BuildContext context, {required bool isDriving}) {
    final currentIndex = navigationShell.currentIndex;

    return Scaffold(
      backgroundColor: Colors.black,
      body: navigationShell,
      bottomNavigationBar: isDriving
          ? null
          : ColoredBox(
              // No divider line: the bar is the same black as the screens
              // above it, so it reads as part of the page.
              color: Colors.black,
              child: Padding(
                // Like the iOS tab bar: the items get a 50pt row and the
                // labels tuck partly into the home-indicator area rather
                // than sitting above a full extra inset of empty space.
                padding: EdgeInsets.only(
                  top: 4,
                  bottom: math.max(
                    6.0,
                    MediaQuery.paddingOf(context).bottom - 16,
                  ),
                ),
                child: SizedBox(
                  height: 56,
                  child: Row(
                    children: [
                      _NavItem(
                        icon: Icons.speed_rounded,
                        label: 'Dash',
                        active: currentIndex == 0,
                        onTap: () => _onTap(0),
                      ),
                      _NavItem(
                        icon: Icons.people_alt_rounded,
                        label: 'Friends',
                        active: currentIndex == 1,
                        onTap: () => _onTap(1),
                      ),
                      _NavItem(
                        key: rankTabKey,
                        icon: Icons.emoji_events_rounded,
                        label: 'Rank',
                        active: currentIndex == 2,
                        onTap: () => _onTap(2),
                      ),
                      _NavItem(
                        icon: Icons.bar_chart_rounded,
                        label: 'Stats',
                        active: currentIndex == 3,
                        onTap: () => _onTap(3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.white : const Color(0xFF969696);
    return Expanded(
      child: Semantics(
        button: true,
        selected: active,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  letterSpacing: 0,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

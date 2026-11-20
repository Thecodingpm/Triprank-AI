import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/tracking/auto_drive_detector.dart';
import 'package:trip_pulse_ai/core/tracking/auto_tracking_permissions.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Automatic trip detection used to be offered during onboarding, bundled
// alongside the basic location ask. Research on permission requests is
// consistent: a secondary, more sensitive permission like background
// location performs far better once the user has already felt the problem
// it solves, not asked cold before they've used the app at all. So this is
// offered exactly once, right after the user's first manually-recorded
// trip — the moment they've just experienced starting/stopping a recording
// by hand — instead of during the first-run funnel.
// ─────────────────────────────────────────────────────────────────────────────

class AutomaticTripsPrompt {
  static const _keyPrompted = 'automatic_trips_prompted';
  static const _keyTripCount = 'automatic_trips_trip_count';

  /// Call once per completed trip (e.g. from the trip recap screen). Shows
  /// the offer only after the first trip, and only once ever — if declined,
  /// it's left to Settings rather than asked again.
  ///
  /// Returns whether the sheet was actually shown this call — not whether
  /// the user accepted — so the caller can avoid stacking another prompt
  /// (e.g. the app-review ask) on top of it in the same visit.
  static Future<bool> maybeShow(BuildContext context, WidgetRef ref) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_keyPrompted) ?? false) return false;
    if (ref.read(autoDriveDetectorProvider).isEnabled) {
      await prefs.setBool(_keyPrompted, true);
      return false;
    }

    final count = (prefs.getInt(_keyTripCount) ?? 0) + 1;
    await prefs.setInt(_keyTripCount, count);
    if (count != 1) return false;

    await prefs.setBool(_keyPrompted, true);
    if (!context.mounted) return false;

    final wantsIt = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => const _AutomaticTripsSheet(),
    );
    if (wantsIt == true && context.mounted) {
      await enableAutomaticTrips(context, ref);
    }
    return true;
  }
}

class _AutomaticTripsSheet extends StatelessWidget {
  const _AutomaticTripsSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(12),
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
        decoration: BoxDecoration(
          color: const Color(0xFF141414),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF2A2A2A)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.auto_awesome_motion_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Skip starting it by hand next time',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'TripRank can detect when you start driving and record automatically — no need to open the app first. You’ll get a notification when recording starts and ends, and you can turn it off anytime in Settings.',
              style: TextStyle(
                color: Color(0xFFB4B4B4),
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      foregroundColor: const Color(0xFFAAAAAA),
                    ),
                    child: const Text('Not now'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Turn on',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

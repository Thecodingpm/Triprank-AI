import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WhatsNewDialog {
  static const String _keyLastVersion = 'whats_new_last_seen_version';

  static Future<void> checkAndShow(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion = packageInfo.version;

      final lastSeen = prefs.getString(_keyLastVersion);

      // If already shown for this version, do not show again
      if (lastSeen == currentVersion) return;

      // Only show if user has already completed onboarding (returning user)
      final setupDone = prefs.getBool('user_setup_done') ?? false;
      if (!setupDone) {
        // Save version so new users get the regular onboarding instead
        await prefs.setString(_keyLastVersion, currentVersion);
        return;
      }

      if (!context.mounted) return;

      // Show sleek modal
      await showModalBottomSheet(
        context: context,
        backgroundColor: const Color(0xFF101016),
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) => _WhatsNewSheetContent(
          version: currentVersion,
          onDismiss: () async {
            await prefs.setString(_keyLastVersion, currentVersion);
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
      );
    } catch (_) {}
  }
}

class _WhatsNewSheetContent extends StatelessWidget {
  final String version;
  final VoidCallback onDismiss;

  const _WhatsNewSheetContent({required this.version, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag Handle
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Header Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF181824),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF28283C)),
                ),
                child: Text(
                  'WHAT\'S NEW IN V$version',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 18,
              ),
            ],
          ),
          const SizedBox(height: 12),

          const Text(
            'New Features & Upgrades',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Here is what was added in the latest TripRank AI release:',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
          const SizedBox(height: 20),

          // Feature 1: Mileage Leaderboard
          _buildFeatureItem(
            icon: Icons.alt_route_rounded,
            title: 'Mileage-Based Leaderboards',
            description:
                'You can now rank by total Miles driven every week alongside Driver Score & XP.',
          ),
          const SizedBox(height: 14),

          // Feature 2: AI Ghost Rivals
          _buildFeatureItem(
            icon: Icons.smart_toy_rounded,
            title: 'AI Ghost Rival Matchmaking',
            description:
                'Never wait in empty lobbies. AI Rivals auto-join after 30s for instant 1v1 road sprints.',
          ),
          const SizedBox(height: 14),

          // Feature 3: Live Race Broadcasts
          _buildFeatureItem(
            icon: Icons.notifications_active_rounded,
            title: 'Live Sprint Notifications',
            description:
                'Receive heads-up notifications when a driver opens a nearby live sprint challenge.',
          ),
          const SizedBox(height: 14),

          // Feature 4: Luxury Black & White UI
          _buildFeatureItem(
            icon: Icons.palette_rounded,
            title: 'Redesigned Black & White UI',
            description:
                'Clean monochrome match telemetry, refined cockpit HUD, and shareable story cards.',
          ),
          const SizedBox(height: 24),

          // Primary Button
          ElevatedButton(
            onPressed: onDismiss,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              minimumSize: const Size(double.infinity, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
            child: const Text(
              'EXPLORE NEW FEATURES',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureItem({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF161622),
            border: Border.all(color: const Color(0xFF262638)),
          ),
          child: Icon(icon, color: Colors.white, size: 17),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/core/premium/premium_service.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';

/// Occasional post-trip modal sheet offering TripRank Pro to free users.
class PostTripPremiumSheet extends StatelessWidget {
  const PostTripPremiumSheet({super.key});

  static const _keyPostTripCount = 'post_trip_completed_count';
  static const _keyLastPromptTimestamp = 'post_trip_premium_last_prompt_ms';
  static const int _cooldownHours = 72; // At least 3 days between prompts

  /// Checks eligibility and shows the Pro teaser sheet if conditions are met.
  static Future<void> promptIfEligible(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      // 1. Never prompt existing Pro subscribers
      final isPro = ref.read(premiumServiceProvider).isPremium;
      if (isPro) return;

      final prefs = await SharedPreferences.getInstance();

      // 2. Increment trip count
      final tripCount = (prefs.getInt(_keyPostTripCount) ?? 0) + 1;
      await prefs.setInt(_keyPostTripCount, tripCount);

      // 3. Frequency check: only show "sometimes" (every 3rd trip)
      if (tripCount < 2 || tripCount % 3 != 0) return;

      // 4. Cooldown check: at least 72 hours since last prompt
      final lastPrompt = prefs.getInt(_keyLastPromptTimestamp) ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      final hoursSinceLast = (now - lastPrompt) / (1000 * 60 * 60);
      if (hoursSinceLast < _cooldownHours) return;

      // 5. Brief delay so the user lands on the trip details screen first
      await Future.delayed(const Duration(milliseconds: 900));
      if (!context.mounted) return;

      // Re-verify Pro status after delay
      if (ref.read(premiumServiceProvider).isPremium) return;

      // Record prompt timestamp
      await prefs.setInt(_keyLastPromptTimestamp, now);

      if (context.mounted) {
        showModalBottomSheet(
          context: context,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          builder: (ctx) => const PostTripPremiumSheet(),
        );
      }
    } catch (_) {
      // Non-critical, fail silently
    }
  }

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xFFFFB800);
    const bgDark = Color(0xFF101018);

    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: bgDark,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(
          top: BorderSide(color: amber.withValues(alpha: 0.35), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: amber.withValues(alpha: 0.08),
            blurRadius: 30,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag handle + close button row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: amber.withValues(alpha: 0.35),
                    width: 0.8,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.star_rounded, size: 12, color: amber),
                    SizedBox(width: 4),
                    Text(
                      'TRIP COMPLETE • PRO FEATURE',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                        color: amber,
                      ),
                    ),
                  ],
                ),
              ),
              // Subtle light cross button
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    color: Colors.white.withValues(alpha: 0.35),
                    size: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Title & subtitle
          const Text(
            'Unlock 3D Route Replay & AI Coaching',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
              color: Colors.white,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Your trip data has been recorded! Experience deep telemetric insights with TripRank Pro.',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: 0.6),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),

          // 3 Feature Perks
          _buildPerkRow(
            icon: Icons.threed_rotation_rounded,
            title: '3D Route Replay',
            desc:
                'Cinematic playback of your speed, turns & G-forces on the map.',
          ),
          const SizedBox(height: 12),
          _buildPerkRow(
            icon: Icons.psychology_rounded,
            title: 'AI Driving Coach',
            desc:
                'Personalized driving tips to improve smoothness and save fuel.',
          ),
          const SizedBox(height: 12),
          _buildPerkRow(
            icon: Icons.sports_motorsports_rounded,
            title: '1v1 Driver Battles',
            desc:
                'Race friends and AI Ghost Rivals in real-time driving sprints.',
          ),
          const SizedBox(height: 24),

          // Primary CTA button
          SizedBox(
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: amber,
                foregroundColor: Colors.black,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () {
                Navigator.of(context).pop();
                context.push(AppRoutes.premium);
              },
              child: const Text(
                'TRY 7 DAYS FREE',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Maybe later button
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  vertical: 6,
                  horizontal: 16,
                ),
              ),
              child: Text(
                'Maybe later',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPerkRow({
    required IconData icon,
    required String title,
    required String desc,
  }) {
    const amber = Color(0xFFFFB800);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: amber.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: amber.withValues(alpha: 0.25),
              width: 0.8,
            ),
          ),
          child: Icon(icon, color: amber, size: 16),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                desc,
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.white.withValues(alpha: 0.5),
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

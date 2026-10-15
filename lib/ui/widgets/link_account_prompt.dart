import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Link Account Prompt — shows after 5 min of usage for unlinked accounts
// ─────────────────────────────────────────────────────────────────────────────

const _keyPromptShown = 'link_account_prompt_shown';
const _keyFirstOpenTime = 'first_open_time';

/// Call this from the dashboard. Shows a prompt once after 5 min if unlinked.
Future<void> maybeShowLinkAccountPrompt(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();

  // Don't show if already prompted
  if (prefs.getBool(_keyPromptShown) == true) return;

  // Record first open time if not set
  final firstOpen = prefs.getInt(_keyFirstOpenTime);
  if (firstOpen == null) {
    await prefs.setInt(
      _keyFirstOpenTime,
      DateTime.now().millisecondsSinceEpoch,
    );
    return;
  }

  // Check if 5 minutes have passed since first open
  final elapsed = DateTime.now().millisecondsSinceEpoch - firstOpen;
  if (elapsed < 5 * 60 * 1000) return;

  // Check if account is already linked
  final profileService = UserProfileService();
  if (profileService.isLinked) return;

  // Mark as shown so we don't show again
  await prefs.setBool(_keyPromptShown, true);

  if (!context.mounted) return;

  showDialog(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 32),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: const Color(0xFF0D0F14),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF1A2030)),
        ),
        child: Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Shield icon
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF4DB8FF).withValues(alpha: 0.1),
                  border: Border.all(
                    color: const Color(0xFF4DB8FF).withValues(alpha: 0.3),
                  ),
                ),
                child: const Icon(
                  Icons.shield_rounded,
                  color: Color(0xFF4DB8FF),
                  size: 28,
                ),
              ),
              const SizedBox(height: 20),

              const Text(
                'SAVE YOUR PROGRESS',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 10),

              Text(
                'Link your account to keep your trips, rank, and settings safe. Restore everything on a new device.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.45),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),

              // Link button → goes to profile
              SizedBox(
                width: double.infinity,
                child: MaterialButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    context.push('/profile', extra: {'openLinkDialog': true});
                  },
                  color: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'LINK ACCOUNT',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Dismiss
              GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: Text(
                  'MAYBE LATER',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

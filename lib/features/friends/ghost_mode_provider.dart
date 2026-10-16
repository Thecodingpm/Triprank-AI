import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ghost Mode: when on, the user's live location is never published to
/// friends, even while a trip is actively recording. This is a global,
/// all-friends toggle — not a per-friend visibility control.
class GhostModeNotifier extends StateNotifier<bool> {
  static const prefKey = 'settings_ghost_mode';

  GhostModeNotifier() : super(false) {
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(prefKey) ?? false;
    } catch (_) {}
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefKey, enabled);
    } catch (_) {}
  }

  Future<void> toggle() => setEnabled(!state);
}

final ghostModeProvider = StateNotifierProvider<GhostModeNotifier, bool>((
  ref,
) {
  return GhostModeNotifier();
});

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Languages offered in the language picker, each named in its own language.
/// Must stay in step with the `lib/l10n/app_*.arb` files.
const appLanguages = <(Locale, String)>[
  (Locale('en'), 'English'),
  (Locale('es'), 'Español'),
  (Locale('fr'), 'Français'),
  (Locale('de'), 'Deutsch'),
  (Locale('it'), 'Italiano'),
  (Locale('pt'), 'Português'),
  (Locale('ja'), '日本語'),
  (Locale('ko'), '한국어'),
];

/// The language the user picked, or null to follow the phone's language.
class LocaleNotifier extends StateNotifier<Locale?> {
  static const prefKey = 'settings_language';

  LocaleNotifier() : super(null) {
    _loadPreference();
  }

  Future<void> _loadPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(prefKey);
      if (code != null && appLanguages.any((l) => l.$1.languageCode == code)) {
        state = Locale(code);
      }
    } catch (_) {}
  }

  Future<void> setLocale(Locale? locale) async {
    state = locale;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (locale == null) {
        await prefs.remove(prefKey);
      } else {
        await prefs.setString(prefKey, locale.languageCode);
      }
    } catch (_) {}
  }
}

final localeProvider = StateNotifierProvider<LocaleNotifier, Locale?>((ref) {
  return LocaleNotifier();
});

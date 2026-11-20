// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get welcomeHeadline => 'Make every drive count.';

  @override
  String get welcomeTaglineScore => 'Score every drive';

  @override
  String get welcomeTaglineLeaderboard => 'Climb your country’s leaderboard';

  @override
  String get welcomeTaglineReplay => 'Replay every route';

  @override
  String get welcomeGetStarted => 'Get Started';

  @override
  String get welcomeSignIn => 'Already have an account? Sign in';

  @override
  String get languageTitle => 'Language';

  @override
  String get languageAutomatic => 'Automatic';
}

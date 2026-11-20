// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get welcomeHeadline => 'Jede Fahrt zählt.';

  @override
  String get welcomeTaglineScore => 'Bewerte jede Fahrt';

  @override
  String get welcomeTaglineLeaderboard =>
      'Steig in der Rangliste deines Landes auf';

  @override
  String get welcomeTaglineReplay => 'Erlebe jede Route noch einmal';

  @override
  String get welcomeGetStarted => 'Los geht’s';

  @override
  String get welcomeSignIn => 'Schon ein Konto? Anmelden';

  @override
  String get languageTitle => 'Sprache';

  @override
  String get languageAutomatic => 'Automatisch';
}

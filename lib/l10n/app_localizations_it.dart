// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Italian (`it`).
class AppLocalizationsIt extends AppLocalizations {
  AppLocalizationsIt([String locale = 'it']) : super(locale);

  @override
  String get welcomeHeadline => 'Fai contare ogni viaggio.';

  @override
  String get welcomeTaglineScore => 'Un punteggio per ogni viaggio';

  @override
  String get welcomeTaglineLeaderboard => 'Scala la classifica del tuo paese';

  @override
  String get welcomeTaglineReplay => 'Rivivi ogni percorso';

  @override
  String get welcomeGetStarted => 'Inizia';

  @override
  String get welcomeSignIn => 'Hai già un account? Accedi';

  @override
  String get languageTitle => 'Lingua';

  @override
  String get languageAutomatic => 'Automatica';
}

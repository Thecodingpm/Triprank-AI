// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get welcomeHeadline => 'Que chaque trajet compte.';

  @override
  String get welcomeTaglineScore => 'Un score pour chaque trajet';

  @override
  String get welcomeTaglineLeaderboard =>
      'Grimpez dans le classement de votre pays';

  @override
  String get welcomeTaglineReplay => 'Revivez chaque itinéraire';

  @override
  String get welcomeGetStarted => 'Commencer';

  @override
  String get welcomeSignIn => 'Vous avez déjà un compte ? Se connecter';

  @override
  String get languageTitle => 'Langue';

  @override
  String get languageAutomatic => 'Automatique';
}

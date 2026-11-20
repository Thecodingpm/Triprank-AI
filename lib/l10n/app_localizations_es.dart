// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get welcomeHeadline => 'Haz que cada trayecto cuente.';

  @override
  String get welcomeTaglineScore => 'Puntúa cada trayecto';

  @override
  String get welcomeTaglineLeaderboard =>
      'Escala en la clasificación de tu país';

  @override
  String get welcomeTaglineReplay => 'Revive cada ruta';

  @override
  String get welcomeGetStarted => 'Empezar';

  @override
  String get welcomeSignIn => '¿Ya tienes una cuenta? Inicia sesión';

  @override
  String get languageTitle => 'Idioma';

  @override
  String get languageAutomatic => 'Automático';
}

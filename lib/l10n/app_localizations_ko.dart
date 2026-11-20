// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Korean (`ko`).
class AppLocalizationsKo extends AppLocalizations {
  AppLocalizationsKo([String locale = 'ko']) : super(locale);

  @override
  String get welcomeHeadline => '모든 드라이브를 의미 있게.';

  @override
  String get welcomeTaglineScore => '모든 주행에 점수를';

  @override
  String get welcomeTaglineLeaderboard => '우리나라 순위에 도전하세요';

  @override
  String get welcomeTaglineReplay => '모든 경로를 다시 보기';

  @override
  String get welcomeGetStarted => '시작하기';

  @override
  String get welcomeSignIn => '이미 계정이 있나요? 로그인';

  @override
  String get languageTitle => '언어';

  @override
  String get languageAutomatic => '자동';
}

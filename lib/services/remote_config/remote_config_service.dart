import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Controls an in-app popup from the Firebase Remote Config console.
///
/// Keys to set in Firebase Console → Remote Config:
///   popup_enabled     (boolean) – whether to show the popup
///   popup_title       (string)  – headline text
///   popup_body        (string)  – body / description text
///   popup_cta         (string)  – button label  (leave empty to hide button)
///   popup_cta_action  (string)  – 'url' | 'link_google' | 'go_premium'
///   popup_cta_url     (string)  – URL opened when action='url'
///   popup_id          (string)  – unique ID; popup only shows once per ID
class RemoteConfigPopup {
  final bool enabled;
  final String title;
  final String body;
  final String cta;
  final String ctaAction; // 'url' | 'link_google' | 'go_premium'
  final String ctaUrl;
  final String id;

  const RemoteConfigPopup({
    required this.enabled,
    required this.title,
    required this.body,
    required this.cta,
    required this.ctaAction,
    required this.ctaUrl,
    required this.id,
  });

  bool get hasButton => cta.isNotEmpty;
}

class RemoteConfigService {
  final FirebaseRemoteConfig _config;

  RemoteConfigService(this._config);

  static Future<RemoteConfigService> create() async {
    final config = FirebaseRemoteConfig.instance;

    // Defaults shown while fetch is in progress / fails
    //
    // Note: this service's provider (remoteConfigServiceProvider) is never
    // read anywhere in the app, so these defaults never apply to the shared
    // FirebaseRemoteConfig.instance in practice. The auto-trip detection
    // flags are defaulted directly in DriveDetectionCoordinator, which is
    // what actually runs — see that file instead of here.
    await config.setDefaults({
      'popup_enabled': false,
      'popup_title': '',
      'popup_body': '',
      'popup_cta': '',
      'popup_cta_action': 'url',
      'popup_cta_url': '',
      'popup_id': '',
    });

    await config.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 15),
        minimumFetchInterval: Duration.zero,
      ),
    );

    try {
      // minimumFetchInterval is zero above, so this always goes to the
      // network — a flag like gps_quality_pipeline_v2 gating real tracking
      // behavior must never be served from an hours-old cache just because
      // the app happened to fetch recently.
      await config.fetch();
      await config.activate();
    } catch (e) {
      debugPrint('RemoteConfig fetch failed (using cached/defaults): $e');
    }

    return RemoteConfigService(config);
  }

  RemoteConfigPopup get popup => RemoteConfigPopup(
    enabled: _config.getBool('popup_enabled'),
    title: _config.getString('popup_title'),
    body: _config.getString('popup_body'),
    cta: _config.getString('popup_cta'),
    ctaAction: _config.getString('popup_cta_action').isEmpty
        ? 'url'
        : _config.getString('popup_cta_action'),
    ctaUrl: _config.getString('popup_cta_url'),
    id: _config.getString('popup_id'),
  );
}

final remoteConfigServiceProvider = FutureProvider<RemoteConfigService>((ref) {
  return RemoteConfigService.create();
});

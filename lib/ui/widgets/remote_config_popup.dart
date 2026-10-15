import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:trip_pulse_ai/routing/app_router.dart';
import 'package:trip_pulse_ai/services/remote_config/remote_config_service.dart';

/// Shows the remote-config popup if enabled and not already seen.
/// Call this from any screen's initState / postFrameCallback.
Future<void> maybeShowRemoteConfigPopup(
  BuildContext context,
  RemoteConfigPopup popup,
) async {
  if (!popup.enabled) return;
  if (popup.title.isEmpty) return;

  // Only show once per unique popup ID
  if (popup.id.isNotEmpty) {
    final prefs = await SharedPreferences.getInstance();
    final seenKey = 'popup_seen_${popup.id}';
    if (prefs.getBool(seenKey) == true) return;
    await prefs.setBool(seenKey, true);
  }

  if (!context.mounted) return;

  showDialog(
    context: context,
    barrierColor: Colors.black87,
    barrierDismissible: true,
    builder: (_) => _AppPopupDialog(popup: popup),
  );
}

class _AppPopupDialog extends StatelessWidget {
  final RemoteConfigPopup popup;
  const _AppPopupDialog({required this.popup});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0D0F14),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFF1A2030)),
          boxShadow: const [
            BoxShadow(color: Color(0xCC000000), blurRadius: 40),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Top accent bar ──
            Container(
              height: 3,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(6),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Close button row ──
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '📢  ANNOUNCEMENT',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 3,
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: Colors.white.withValues(alpha: 0.3),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── Title ──
                  Text(
                    popup.title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1.2,
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ── Body ──
                  Text(
                    popup.body,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.55),
                      height: 1.6,
                    ),
                  ),

                  if (popup.hasButton) ...[
                    const SizedBox(height: 24),

                    // ── CTA Button ──
                    SizedBox(
                      width: double.infinity,
                      child: MaterialButton(
                        color: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        onPressed: () async {
                          Navigator.of(context).pop();
                          switch (popup.ctaAction) {
                            case 'link_google':
                              // Open profile settings with the link dialog
                              context.push(
                                AppRoutes.profile,
                                extra: {'openLinkDialog': true},
                              );
                              break;
                            case 'go_premium':
                              context.push(AppRoutes.premium);
                              break;
                            default: // 'url'
                              if (popup.ctaUrl.isNotEmpty) {
                                final uri = Uri.tryParse(popup.ctaUrl);
                                if (uri != null && await canLaunchUrl(uri)) {
                                  await launchUrl(
                                    uri,
                                    mode: LaunchMode.externalApplication,
                                  );
                                }
                              }
                          }
                        },
                        child: Text(
                          popup.cta.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    // ── Dismiss link ──
                    Center(
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Text(
                          'Dismiss',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.white.withValues(alpha: 0.25),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],

                  if (!popup.hasButton) const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

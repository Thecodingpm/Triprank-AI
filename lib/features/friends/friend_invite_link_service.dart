import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/services/user_profile/user_profile_service.dart';

typedef FriendInviteResult = void Function(bool connected, String message);

String? tripRankInviteTokenFromText(String value) {
  final text = value.trim();
  final directToken = RegExp(r'^[A-Za-z0-9_-]{24,64}$');
  if (directToken.hasMatch(text)) return text;

  final webMatch = RegExp(
    r'https?://(?:triprank-46696\.web\.app|(?:www\.)?triprank\.app)/c/([A-Za-z0-9_-]{20,64})',
    caseSensitive: false,
  ).firstMatch(text);
  if (webMatch != null) return webMatch.group(1);

  final appMatch = RegExp(
    r'triprank(?:app)?://c/([A-Za-z0-9_-]{20,64})',
    caseSensitive: false,
  ).firstMatch(text);
  return appMatch?.group(1);
}

class FriendInviteLinkService {
  static const _pendingTokenKey = 'pending_friend_invite_token';

  FriendInviteLinkService({
    required FriendService friendService,
    required UserProfileService profileService,
    FirebaseAuth? auth,
    AppLinks? appLinks,
  }) : _friendService = friendService,
       _profileService = profileService,
       _auth = auth ?? FirebaseAuth.instance,
       _appLinks = appLinks ?? AppLinks();

  final FriendService _friendService;
  final UserProfileService _profileService;
  final FirebaseAuth _auth;
  final AppLinks _appLinks;

  StreamSubscription<Uri>? _linkSubscription;
  StreamSubscription<User?>? _authSubscription;
  Timer? _pendingRetryTimer;
  FriendInviteResult? _onResult;
  bool _redeeming = false;

  Future<void> start({required FriendInviteResult onResult}) async {
    _onResult = onResult;
    _linkSubscription = _appLinks.uriLinkStream.listen(_captureLink);
    _authSubscription = _auth.authStateChanges().listen((user) {
      if (user != null) unawaited(redeemPendingInvite());
    });

    final initialLink = await _appLinks.getInitialLink();
    if (initialLink != null) await _captureLink(initialLink);
    await redeemPendingInvite();
  }

  String? _tokenFrom(Uri uri) {
    return tripRankInviteTokenFromText(uri.toString());
  }

  Future<void> _captureLink(Uri uri) async {
    final token = _tokenFrom(uri);
    if (token == null || !RegExp(r'^[A-Za-z0-9_-]{20,64}$').hasMatch(token)) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingTokenKey, token);
    await redeemPendingInvite();
  }

  Future<void> redeemPendingInvite() async {
    if (_redeeming || _auth.currentUser == null) return;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_pendingTokenKey);
    if (token == null) return;

    if (!await _profileService.isSetupDone()) {
      _pendingRetryTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
        unawaited(redeemPendingInvite());
      });
      return;
    }

    _redeeming = true;
    try {
      final connected = await _friendService.redeemInviteToken(token);
      if (connected) {
        await prefs.remove(_pendingTokenKey);
        _pendingRetryTimer?.cancel();
        _pendingRetryTimer = null;
        _onResult?.call(true, 'You are now connected on TripRank.');
      }
    } catch (error) {
      final message = _friendlyError(error);
      if (message.contains('own invite') ||
          message.contains('expired') ||
          message.contains('invalid')) {
        await prefs.remove(_pendingTokenKey);
        _pendingRetryTimer?.cancel();
        _pendingRetryTimer = null;
      }
      _onResult?.call(false, message);
    } finally {
      _redeeming = false;
    }
  }

  String _friendlyError(Object error) {
    final text = error.toString();
    if (text.startsWith('Bad state:')) {
      return text.substring('Bad state:'.length).trim();
    }
    final marker = text.indexOf('message:');
    if (marker >= 0) {
      return text.substring(marker + 8).replaceAll(')', '').trim();
    }
    return 'Could not accept this invite. Check your connection and try again.';
  }

  Future<void> dispose() async {
    _pendingRetryTimer?.cancel();
    await _linkSubscription?.cancel();
    await _authSubscription?.cancel();
  }
}

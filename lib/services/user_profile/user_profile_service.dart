import 'dart:io';
import 'dart:math';

import 'package:trip_pulse_ai/features/trip_recording/viewmodel/trip_recording_viewmodel.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:trip_pulse_ai/core/vehicle/models/vehicle.dart';
import 'package:trip_pulse_ai/features/friends/friend_service.dart';
import 'package:trip_pulse_ai/services/backend/trusted_backend.dart';

/// Manages anonymous user identity, display name, and location data.
class UserProfileService {
  static const int accountSchemaVersion = 2;
  static const _keyDisplayName = 'user_display_name';
  static const _keyCity = 'user_city';
  static const _keyState = 'user_state';
  static const _keyCountry = 'user_country';
  static const _keyCountryCode = 'user_country_code';
  static const _keyRegion = 'user_region';
  static const _keySetupDone = 'user_setup_done';
  static const _keyAvatarId = 'user_avatar_id';
  static const _keyVehicleMake = 'user_vehicle_make';
  static const _keyVehicleModel = 'user_vehicle_model';
  static const _keyVehicleYear = 'user_vehicle_year';
  static const _keyVehicleCategory = 'user_vehicle_category';
  static const _keyVehicleEmoji = 'user_vehicle_emoji';
  static const _keyVehiclePhotoPath = 'user_vehicle_photo_path';
  static const _legacyVehicleKey = 'settings_vehicle_name';
  static const _keyMapPinSkin = 'user_map_pin_skin';
  static const _keyMapPinStatus = 'user_map_pin_status';
  static const _keyMapPinEmoji = 'user_map_pin_emoji';
  static const _keyMapPinType = 'user_map_pin_type';
  static const _keySelectedCarMarkerId = 'selected_car_marker_id';

  // ─── iOS CLIENT_ID from GoogleService-Info.plist ───────────────────────────
  // Flutter does NOT auto-populate Firebase.app().options.iosClientId from the
  // plist, so we hardcode it here. This is the standard approach.
  static const _iosClientId =
      '380894413223-4dg0shkuda7vo59c13v75e2u2r0bpgdc.apps.googleusercontent.com';
  // ───────────────────────────────────────────────────────────────────────────

  final Future<void> Function()? beforeAccountChange;
  final FirebaseAuth? _injectedAuth;
  final FirebaseFirestore? _injectedFirestore;
  final TrustedBackend? _injectedAccountBackend;

  UserProfileService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    TrustedBackend? accountBackend,
    this.beforeAccountChange,
  }) : _injectedAuth = auth,
       _injectedFirestore = firestore,
       _injectedAccountBackend = accountBackend;

  FirebaseAuth get _auth => _injectedAuth ?? FirebaseAuth.instance;
  FirebaseFirestore get _firestore =>
      _injectedFirestore ?? FirebaseFirestore.instance;
  TrustedBackend get _accountBackend =>
      _injectedAccountBackend ??
      TrustedBackend(auth: _auth, target: BackendServiceTarget.cloudflare);

  void _assertFirebaseReady() {
    if (Firebase.apps.isEmpty) {
      throw FirebaseAuthException(
        code: 'firebase-not-initialized',
        message: 'Firebase is not initialized yet.',
      );
    }
  }

  Never _throwAuthError(String code, String message) {
    throw FirebaseAuthException(code: code, message: message);
  }

  Future<void> _refreshCurrentUser() async {
    final user = _auth.currentUser;
    if (user == null) return;
    await user.reload();
    await user.getIdToken(true);
  }

  Future<void> _prepareInteractiveSignIn() async {
    // Ensure no stale provider session or anonymous user interferes with sign-in.
    try {
      await _googleSignInClient().signOut();
    } catch (_) {}
    await signOut();
  }

  Future<User> _requireAnonymousUser() async {
    await ensureAuthenticated();
    await _refreshCurrentUser();

    final user = _auth.currentUser;
    if (user == null) {
      _throwAuthError('not-authenticated', 'No authenticated user found.');
    }
    if (!user.isAnonymous) {
      _throwAuthError(
        'not-anonymous-user',
        'Current account is already linked. Sign out first to link a new anonymous account.',
      );
    }
    return user;
  }

  GoogleSignIn _googleSignInClient() {
    // On iOS, clientId MUST be explicitly provided — Firebase.app().options.iosClientId
    // returns null in Flutter and causes the "internal-error" crash.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      return GoogleSignIn(clientId: _iosClientId);
    }
    // Android and Web do not need clientId here.
    return GoogleSignIn();
  }

  Future<AuthCredential> _buildGoogleCredential() async {
    final signIn = _googleSignInClient();

    // Clear stale sessions that can cause iOS internal-auth errors.
    await signIn.signOut();

    final googleUser = await signIn.signIn();
    if (googleUser == null) {
      throw FirebaseAuthException(
        code: 'sign-in-cancelled',
        message: 'Google sign-in cancelled.',
      );
    }

    final googleAuth = await googleUser.authentication;
    if (googleAuth.idToken == null && googleAuth.accessToken == null) {
      throw FirebaseAuthException(
        code: 'missing-google-token',
        message: 'Google sign-in did not return tokens.',
      );
    }

    return GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
  }

  // Uses firebase_auth's own native Apple provider flow (signInWithProvider/
  // linkWithProvider) rather than manually building a credential — it
  // handles the ASAuthorizationController + nonce lifecycle itself, which
  // avoids a known "Invalid OAuth response from apple.com" failure mode
  // that manually-built OAuthProvider credentials can hit.
  AppleAuthProvider _appleAuthProvider() {
    return AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
  }

  /// Sign in anonymously (or reuse existing session).
  Future<String> ensureAuthenticated() async {
    _assertFirebaseReady();
    if (_auth.currentUser != null) {
      await ensureAccountDocument();
      // Backfill displayNameLower for users created before this field existed
      await ensureDisplayNameLower();
      return _auth.currentUser!.uid;
    }
    final cred = await _auth.signInAnonymously();
    await ensureAccountDocument();
    return cred.user!.uid;
  }

  /// Creates or upgrades the canonical account record for the signed-in user.
  ///
  /// The Firebase UID is the permanent database and RevenueCat identity. Email
  /// is stored only as account metadata and is never used as an authorization
  /// key because it can change. Existing flat profile fields remain in place so
  /// older app versions continue to work during the schema migration.
  Future<void> ensureAccountDocument() async {
    final user = _auth.currentUser;
    if (user == null) return;
    final ref = _firestore.collection('users').doc(user.uid);
    final providerIds =
        user.providerData
            .map((provider) => provider.providerId)
            .where((provider) => provider.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    await _firestore.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      final data = <String, dynamic>{
        'schemaVersion': accountSchemaVersion,
        'account': {
          'uid': user.uid,
          'email': user.email,
          'isAnonymous': user.isAnonymous,
          'providerIds': providerIds,
        },
        'lastSeenAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (!snapshot.exists || snapshot.data()?['createdAt'] == null) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      tx.set(ref, data, SetOptions(merge: true));
    });
  }

  String? get currentUserId {
    try {
      return _auth.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  static String? nameValidationError(String name) {
    final value = name.trim();
    if (value.length < 4 || value.length > 20) {
      return 'Use 4–20 characters.';
    }
    if (!RegExp(r'^[a-zA-Z0-9_. -]+$').hasMatch(value)) {
      return 'Use letters, numbers, spaces, dots, hyphens or underscores.';
    }
    return null;
  }

  bool _ownsName(Map<String, dynamic>? claim, String uid) =>
      claim?['userId'] == uid ||
      (claim?['legacyOwners'] is List &&
          (claim!['legacyOwners'] as List).contains(uid));

  /// Claim the new name and release the old name in one database transaction.
  /// Local identity changes only after the server confirms the reservation.
  Future<void> saveDisplayName(String name) async {
    final error = nameValidationError(name);
    if (error != null) throw StateError(error);
    final value = name.trim();
    final key = value.toLowerCase();
    final uid = await ensureAuthenticated();
    final userRef = _firestore.collection('users').doc(uid);
    final nameRef = _firestore.collection('usernames').doc(key);
    await _firestore.runTransaction((tx) async {
      final registry = await tx.get(_firestore.doc('config/username_registry'));
      if (registry.data()?['ready'] != true) {
        throw StateError(
          'Name checking is temporarily unavailable. Try again later.',
        );
      }
      final user = await tx.get(userRef);
      final claim = await tx.get(nameRef);
      if (claim.exists && !_ownsName(claim.data(), uid)) {
        throw StateError('That name is taken. Try another.');
      }
      final oldKey = (user.data()?['displayName'] as String?)
          ?.trim()
          .toLowerCase();
      List<dynamic>? remainingOwners;
      DocumentReference<Map<String, dynamic>>? oldRef;
      if (oldKey != null && oldKey != key && !oldKey.contains('/')) {
        oldRef = _firestore.collection('usernames').doc(oldKey);
        final oldClaim = await tx.get(oldRef);
        if (!_ownsName(oldClaim.data(), uid)) {
          oldRef = null;
        } else if (oldClaim.data()?['legacyOwners'] is List) {
          remainingOwners = List<dynamic>.from(
            oldClaim.data()!['legacyOwners'] as List,
          )..remove(uid);
        }
      }
      if (oldRef != null) {
        if (remainingOwners != null && remainingOwners.isNotEmpty) {
          tx.set(oldRef, {'legacyOwners': remainingOwners});
        } else {
          tx.delete(oldRef);
        }
      }
      // Keeping an existing legacy name must preserve its other owners.
      if (!claim.exists) tx.set(nameRef, {'userId': uid});
      tx.set(userRef, {
        'displayName': value,
        'displayNameLower': key,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDisplayName, value);
    // A leaderboard mirror failure must not undo a confirmed name claim.
    // set+merge instead of a conditional update so this also creates the
    // mirror for a brand-new account that hasn't completed a trip yet —
    // otherwise friends never see this name until the doc exists some
    // other way.
    try {
      await _firestore.collection('leaderboard').doc(uid).set({
        'userId': uid,
        'displayName': value,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<String> getDisplayName() async {
    final prefs = await SharedPreferences.getInstance();
    final local = prefs.getString(_keyDisplayName);
    if (local != null && local.isNotEmpty) return local;

    // Firestore fallback: for returning users on a fresh install
    final uid = currentUserId;
    if (uid != null) {
      try {
        final doc = await _firestore.collection('users').doc(uid).get();
        final name = doc.data()?['displayName'] as String?;
        if (name != null && name.isNotEmpty) {
          // Cache locally so next call is instant
          await prefs.setString(_keyDisplayName, name);
          return name;
        }
      } catch (_) {}
    }
    return 'Driver';
  }

  /// Save location data from reverse geocoding.
  Future<void> saveLocation({
    required String city,
    required String state,
    required String country,
    required String countryCode,
    required String region,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyCity, city);
    await prefs.setString(_keyState, state);
    await prefs.setString(_keyCountry, country);
    await prefs.setString(_keyCountryCode, countryCode);
    await prefs.setString(_keyRegion, region);

    final uid = currentUserId;
    if (uid != null) {
      try {
        await _firestore.collection('users').doc(uid).set({
          'city': city,
          'state': state,
          'country': country,
          'countryCode': countryCode,
          'region': region,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {
        // Firestore sync failed — local save is sufficient
      }
    }
  }

  Future<Map<String, String>> getLocation() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'city': prefs.getString(_keyCity) ?? '',
      'state': prefs.getString(_keyState) ?? '',
      'country': prefs.getString(_keyCountry) ?? '',
      'countryCode': prefs.getString(_keyCountryCode) ?? '',
      'region': prefs.getString(_keyRegion) ?? '',
    };
  }

  Future<void> markSetupDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySetupDone, true);
    final uid = currentUserId;
    if (uid != null) {
      await _firestore.collection('users').doc(uid).set({
        'setupDone': true,
        'schemaVersion': accountSchemaVersion,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
  }

  Future<bool> isSetupDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keySetupDone) ?? false;
  }

  /// Save selected avatar ID locally and to Firestore.
  Future<void> saveAvatarId(String avatarId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAvatarId, avatarId);
    final uid = currentUserId;
    if (uid != null) {
      try {
        await _firestore.collection('users').doc(uid).set({
          'avatarId': avatarId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
      // users/{uid} is owner-read-only, so friends can't see this change
      // there. leaderboard/{uid} is the publicly-readable profile mirror
      // friends actually read avatars from — keep it in sync (set+merge
      // both creates it if a brand-new account has never had a trip yet,
      // and updates it otherwise; a failure here must not block the save).
      try {
        await _firestore.collection('leaderboard').doc(uid).set({
          'userId': uid,
          'avatarId': avatarId,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
    }
  }

  /// Upload a user-selected profile image and mirror its URL anywhere the
  /// public avatar is read. The fixed per-user path replaces the previous
  /// image without creating abandoned uploads.
  Future<String> saveCustomAvatar(File image) async {
    final uid = await ensureAuthenticated();
    final extension = image.path.toLowerCase().split('.').last;
    final contentType = switch (extension) {
      'png' => 'image/png',
      'heic' || 'heif' => 'image/heic',
      _ => 'image/jpeg',
    };
    final reference = FirebaseStorage.instance.ref('users/$uid/profile/avatar');
    await reference.putFile(
      image,
      SettableMetadata(
        contentType: contentType,
        cacheControl: 'public,max-age=3600',
      ),
    );
    final url = await reference.getDownloadURL();
    await saveAvatarId(url);
    return url;
  }

  /// Get the selected avatar ID (null if none selected).
  Future<String?> getAvatarId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAvatarId);
  }

  /// Save map pin customization identity (skin, emoji, status, and type).
  Future<void> saveMapPinIdentity({
    required String pinType,
    required String pinSkin,
    required String pinEmoji,
    required String pinStatus,
    String? avatarId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMapPinType, pinType);
    await prefs.setString(_keyMapPinSkin, pinSkin);
    await prefs.setString(_keyMapPinEmoji, pinEmoji);
    await prefs.setString(_keyMapPinStatus, pinStatus);
    if (avatarId != null && avatarId.isNotEmpty) {
      await prefs.setString(_keyAvatarId, avatarId);
    }
    final uid = currentUserId;
    if (uid != null) {
      try {
        final pinData = <String, dynamic>{
          'pinType': pinType,
          'pinSkin': pinSkin,
          'pinEmoji': pinEmoji,
          'pinStatus': pinStatus,
        };
        if (avatarId != null && avatarId.isNotEmpty) {
          pinData['avatarId'] = avatarId;
        }
        await _firestore.collection('users').doc(uid).set({
          'mapPin': pinData,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
      // Same leaderboard mirror sync as saveAvatarId — this is the actual
      // save path the Map Identity sheet calls, so friends need this one
      // kept fresh too, not just the rarely-used saveAvatarId.
      if (avatarId != null && avatarId.isNotEmpty) {
        try {
          await _firestore.collection('leaderboard').doc(uid).set({
            'userId': uid,
            'avatarId': avatarId,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        } catch (_) {}
      }
    }
  }

  /// Get saved map pin identity settings.
  Future<Map<String, String>> getMapPinIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      'pinType': prefs.getString(_keyMapPinType) ?? 'avatar',
      'pinSkin': prefs.getString(_keyMapPinSkin) ?? 'cyber_puck',
      'pinEmoji': prefs.getString(_keyMapPinEmoji) ?? '😎',
      'pinStatus': prefs.getString(_keyMapPinStatus) ?? 'Cruising 🏎️',
      'avatarId': prefs.getString(_keyAvatarId) ?? 'img1',
      if (prefs.getString(_keySelectedCarMarkerId) != null)
        'carMarkerId': prefs.getString(_keySelectedCarMarkerId)!,
    };
  }

  /// Persist the selected map car marker locally and sync to Firestore so
  /// friends and cross-device restores see the chosen vehicle marker.
  Future<void> saveCarMarkerId(String carMarkerId) async {
    final normalized = carMarkerId.trim();
    if (normalized.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySelectedCarMarkerId, normalized);
    final uid = currentUserId;
    if (uid == null) return;
    try {
      await _firestore.collection('users').doc(uid).set({
        'mapPin': {'carMarkerId': normalized},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
    try {
      await _firestore.collection('leaderboard').doc(uid).set({
        'userId': uid,
        'carMarkerId': normalized,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Save vehicle locally and sync to Firestore.
  /// Save only the known category; do not fabricate a model or model year.
  Future<void> saveVehicleType(String type) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = await getVehicle();
    if (existing.isNotEmpty) return;
    await prefs.setString(_keyVehicleCategory, type);
    await prefs.setString(_keyVehicleEmoji, type == 'Motorbike' ? '🏍️' : '🚗');
    final uid = currentUserId;
    if (uid != null) {
      try {
        await _firestore.collection('users').doc(uid).set({
          'vehicleType': type,
        }, SetOptions(merge: true));
      } catch (_) {
        // The locally saved category remains available offline.
      }
    }
  }

  /// Saves the onboarding choices that personalize goals, copy and reminders.
  /// Local storage keeps startup instant; Firestore restores them on a new
  /// device without affecting existing profile or trip fields.
  Future<void> saveOnboardingPreferences({
    required int drivingFocus,
    required String drivingFrequency,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('onboarding_driving_focus', drivingFocus);
    await prefs.setString('onboarding_driving_frequency', drivingFrequency);
    final uid = currentUserId;
    if (uid == null) return;
    try {
      await _firestore.collection('users').doc(uid).set({
        'onboarding': {
          'drivingFocus': drivingFocus,
          'drivingFrequency': drivingFrequency,
        },
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {
      // Local choices remain available offline and can sync on a later save.
    }
  }

  Future<void> saveVehicle(Vehicle vehicle) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyVehicleMake, vehicle.make);
    await prefs.setString(_keyVehicleModel, vehicle.model);
    await prefs.setInt(_keyVehicleYear, vehicle.year);
    await prefs.setString(_keyVehicleCategory, vehicle.category);
    await prefs.setString(_keyVehicleEmoji, vehicle.emoji);
    await prefs.setString(_legacyVehicleKey, vehicle.fullName);

    final uid = currentUserId;
    if (uid != null) {
      try {
        await _firestore.collection('users').doc(uid).set({
          'vehicle': vehicle.toMap(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));

        // Sync to leaderboard entry if exists
        final leaderboardDoc = await _firestore
            .collection('leaderboard')
            .doc(uid)
            .get();
        if (leaderboardDoc.exists) {
          await _firestore.collection('leaderboard').doc(uid).update({
            'vehicle': vehicle.shortName,
            'vehicleEmoji': vehicle.emoji,
          });
        }
      } catch (_) {
        // Firestore sync failed — local save is sufficient
      }
    }
  }

  Future<void> saveVehiclePhotoPath(String? path) async {
    final prefs = await SharedPreferences.getInstance();
    if (path == null || path.trim().isEmpty) {
      await prefs.remove(_keyVehiclePhotoPath);
    } else {
      await prefs.setString(_keyVehiclePhotoPath, path);
    }
  }

  Future<String?> getVehiclePhotoPath() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyVehiclePhotoPath);
  }

  /// Get the active vehicle.
  Future<Vehicle> getVehicle() async {
    final prefs = await SharedPreferences.getInstance();
    final make = prefs.getString(_keyVehicleMake) ?? '';
    final model = prefs.getString(_keyVehicleModel) ?? '';
    final year = prefs.getInt(_keyVehicleYear) ?? DateTime.now().year;
    final category = prefs.getString(_keyVehicleCategory) ?? 'Sports / Coupe';
    final emoji = prefs.getString(_keyVehicleEmoji) ?? '🏎️';

    final cleanMake = make.trim();
    final cleanModel = model.trim();

    // If model is just a year (e.g. '2024') with no make, purge it
    if (cleanMake.isEmpty &&
        (int.tryParse(cleanModel) != null ||
            cleanModel == '2024' ||
            cleanModel == '2025' ||
            cleanModel == '2026')) {
      await prefs.remove(_keyVehicleModel);
      await prefs.remove(_legacyVehicleKey);
      return Vehicle.empty;
    }

    if (cleanMake.isNotEmpty || cleanModel.isNotEmpty) {
      return Vehicle(
        make: cleanMake,
        model: cleanModel,
        year: year,
        category: category,
        emoji: emoji,
      );
    }

    // Check legacy key
    final legacyName = prefs.getString(_legacyVehicleKey);
    if (legacyName != null &&
        legacyName.trim().isNotEmpty &&
        int.tryParse(legacyName.trim()) == null &&
        legacyName.trim() != '2024' &&
        legacyName.trim() != '2025' &&
        legacyName.trim() != '2026') {
      return Vehicle(
        make: '',
        model: legacyName.trim(),
        year: DateTime.now().year,
        category: 'Sports / Coupe',
        emoji: '🏎️',
      );
    } else if (legacyName != null) {
      await prefs.remove(_legacyVehicleKey);
    }

    // Firestore fallback for fresh install
    final uid = currentUserId;
    if (uid != null) {
      try {
        final doc = await _firestore.collection('users').doc(uid).get();
        final rawVehicle = doc.data()?['vehicle'];
        if (rawVehicle is Map<String, dynamic>) {
          final v = Vehicle.fromMap(rawVehicle);
          if (v.isNotEmpty) {
            await prefs.setString(_keyVehicleMake, v.make);
            await prefs.setString(_keyVehicleModel, v.model);
            await prefs.setInt(_keyVehicleYear, v.year);
            await prefs.setString(_keyVehicleCategory, v.category);
            await prefs.setString(_keyVehicleEmoji, v.emoji);
            await prefs.setString(_legacyVehicleKey, v.fullName);
            return v;
          }
        }
      } catch (_) {}
    }

    return Vehicle.empty;
  }

  /// Fetch profile directly from Firestore (used for returning users on fresh install).
  /// Returns a map with 'displayName', 'avatarId', 'setupDone' keys.
  /// Returns an empty map if the user has no Firestore record.
  Future<Map<String, dynamic>> fetchProfileFromFirestore() async {
    final uid = currentUserId;
    if (uid == null) return {};
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (!doc.exists) return {};
      final data = doc.data()!;
      final result = <String, dynamic>{};
      if (data['displayName'] != null) {
        result['displayName'] = data['displayName'] as String;
      }
      if (data['avatarId'] != null) {
        result['avatarId'] = data['avatarId'] as String;
      }
      // A Firestore user doc with a displayName means setup was previously completed.
      result['setupDone'] = result.containsKey('displayName');
      return result;
    } catch (_) {
      return {};
    }
  }

  /// Ensure the current user's displayNameLower field exists in Firestore.
  /// Backfills it from displayName if missing (for users created before this field existed).
  Future<void> ensureDisplayNameLower() async {
    final uid = currentUserId;
    if (uid == null) return;
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        final data = doc.data()!;
        if (data['displayNameLower'] == null && data['displayName'] != null) {
          await _firestore.collection('users').doc(uid).update({
            'displayNameLower': (data['displayName'] as String).toLowerCase(),
          });
        }
      }
    } catch (_) {}
  }

  /// Server-only availability read: never treat connection failures as available.
  Future<bool> isNameAvailable(String name) async {
    if (nameValidationError(name) != null) return false;
    final uid = await ensureAuthenticated();
    // Both reads are independent (the registry read is a readiness gate, the
    // claim read is the actual lookup) so run them concurrently instead of
    // paying two sequential server round trips.
    final results = await Future.wait([
      _firestore
          .doc('config/username_registry')
          .get(const GetOptions(source: Source.server)),
      _firestore
          .collection('usernames')
          .doc(name.trim().toLowerCase())
          .get(const GetOptions(source: Source.server)),
    ]);
    final registry = results[0];
    final claim = results[1];
    if (registry.data()?['ready'] != true) {
      throw StateError(
        'Name checking is temporarily unavailable. Try again later.',
      );
    }
    return !claim.exists || _ownsName(claim.data(), uid);
  }

  /// Whether current account is linked to an email (not just anonymous).
  bool get isLinkedToEmail {
    if (Firebase.apps.isEmpty && _injectedAuth == null) return false;
    final user = _auth.currentUser;
    if (user == null) return false;
    return user.providerData.any((p) => p.providerId == 'password');
  }

  /// Whether current account is linked to Google.
  bool get isLinkedToGoogle {
    if (Firebase.apps.isEmpty && _injectedAuth == null) return false;
    final user = _auth.currentUser;
    if (user == null) return false;
    return user.providerData.any((p) => p.providerId == 'google.com');
  }

  /// Whether current account is signed in with Apple. Apple already supplies
  /// the user's name/email, so the app must not ask for them again
  /// (App Store Guideline 4 – Sign in with Apple).
  bool get isLinkedToApple {
    if (Firebase.apps.isEmpty && _injectedAuth == null) return false;
    final user = _auth.currentUser;
    if (user == null) return false;
    return user.providerData.any((p) => p.providerId == 'apple.com');
  }

  /// Picks a valid, unclaimed display name without asking the user, seeded
  /// from the provider-supplied name when there is one.
  Future<String> resolveAutoDisplayName(String? seed) async {
    final cleaned = (seed ?? '')
        .replaceAll(RegExp(r'[^a-zA-Z0-9_. -]'), '')
        .trim();
    final base = cleaned.length >= 4
        ? (cleaned.length > 16 ? cleaned.substring(0, 16).trim() : cleaned)
        : 'Driver';
    final rng = Random();
    final candidates = <String>[
      if (cleaned.length >= 4 && cleaned.length <= 20) cleaned,
      for (var i = 0; i < 5; i++) '$base${1000 + rng.nextInt(9000)}',
    ];
    for (final candidate in candidates) {
      if (nameValidationError(candidate) != null) continue;
      try {
        if (await isNameAvailable(candidate)) return candidate;
      } catch (_) {
        break;
      }
    }
    return 'Driver${100000 + rng.nextInt(900000)}';
  }

  /// Whether the account is linked to any provider (email or Google).
  bool get isLinked => isLinkedToEmail || isLinkedToGoogle;

  /// Get the linked email (if any).
  String? get linkedEmail {
    if (Firebase.apps.isEmpty && _injectedAuth == null) return null;
    final user = _auth.currentUser;
    if (user == null) return null;
    return user.email;
  }

  /// Link current anonymous account to an email + password.
  /// This allows restoring the same account on a new device.
  Future<void> linkEmail(String email, String password) async {
    _assertFirebaseReady();
    final user = await _requireAnonymousUser();

    debugPrint(
      'linkEmail: uid=${user.uid}, isAnonymous=${user.isAnonymous}, providers=${user.providerData.map((p) => p.providerId).toList()}',
    );

    final credential = EmailAuthProvider.credential(
      email: email,
      password: password,
    );
    await user.linkWithCredential(credential);

    await ensureAccountDocument();

    // Save email to Firestore for reference
    try {
      await _firestore.collection('users').doc(user.uid).set({
        'email': email,
        'linkedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Sign in with email + password on a new device.
  /// Restores the linked account and syncs profile data from Firestore.
  Future<void> signInWithEmail(String email, String password) async {
    _assertFirebaseReady();
    try {
      await _prepareInteractiveSignIn();
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user?.uid;
      if (uid != null) {
        await ensureAccountDocument();
        await _restoreFromFirestore(uid);
      }
    } on FirebaseAuthException {
      rethrow;
    } catch (e) {
      debugPrint('signInWithEmail generic error: $e');
      _throwAuthError(
        'internal-error',
        'Email sign-in failed. Check Firebase Authentication configuration.',
      );
    }
  }

  /// Link current anonymous account to Google.
  /// If the Google account is already linked to another Firebase user,
  /// we sign in directly with that credential instead of throwing an error.
  Future<void> linkWithGoogle() async {
    _assertFirebaseReady();
    final user = await _requireAnonymousUser();

    debugPrint(
      'linkWithGoogle: uid=${user.uid}, isAnonymous=${user.isAnonymous}, providers=${user.providerData.map((p) => p.providerId).toList()}',
    );

    try {
      final credential = await _buildGoogleCredential();
      await user.linkWithCredential(credential);
      await ensureAccountDocument();
    } on FirebaseAuthException catch (e) {
      debugPrint('linkWithGoogle auth error: ${e.code} - ${e.message}');
      // The Google account is already linked to another Firebase user.
      // Sign in directly into that existing user account instead.
      if (e.code == 'credential-already-in-use' && e.credential != null) {
        try {
          await _prepareInteractiveSignIn();
          final cred = await _auth.signInWithCredential(e.credential!);
          final uid = cred.user?.uid;
          if (uid != null) {
            await ensureAccountDocument();
            await _restoreFromFirestore(uid);
          }
          return; // success — signed in with the existing Google account
        } catch (innerE) {
          debugPrint('linkWithGoogle fallback sign-in failed: $innerE');
        }
      }
      rethrow;
    } catch (e) {
      debugPrint('linkWithGoogle generic error: $e');
      throw FirebaseAuthException(
        code: 'internal-error',
        message: 'Google link failed: $e',
      );
    }

    try {
      await _firestore.collection('users').doc(user.uid).set({
        'email': user.email,
        'linkedAt': FieldValue.serverTimestamp(),
        'provider': 'google',
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Sign in with Google on a new device.
  /// Returns true if this identity had never signed in here before —
  /// Firebase silently creates a brand-new account in that case rather
  /// than failing, so the caller must decide whether that's acceptable
  /// (onboarding) or means "no account found" (the Sign In screen).
  Future<bool> signInWithGoogle() async {
    _assertFirebaseReady();

    try {
      await _prepareInteractiveSignIn();
      final credential = await _buildGoogleCredential();
      final cred = await _auth.signInWithCredential(credential);
      final uid = cred.user?.uid;
      if (uid != null) {
        await ensureAccountDocument();
        await _restoreFromFirestore(uid);
      }
      return cred.additionalUserInfo?.isNewUser ?? false;
    } on FirebaseAuthException catch (e) {
      debugPrint('signInWithGoogle auth error: ${e.code} - ${e.message}');
      rethrow;
    } catch (e) {
      debugPrint('signInWithGoogle generic error: $e');
      throw FirebaseAuthException(
        code: 'internal-error',
        message: 'Google sign-in failed: $e',
      );
    }
  }

  /// Link current anonymous account to Apple (iOS only).
  /// If the Apple account is already linked to another Firebase user,
  /// we sign in directly with that credential instead of throwing an error.
  Future<void> linkWithApple() async {
    _assertFirebaseReady();
    final user = await _requireAnonymousUser();

    debugPrint(
      'linkWithApple: uid=${user.uid}, isAnonymous=${user.isAnonymous}, providers=${user.providerData.map((p) => p.providerId).toList()}',
    );

    try {
      await user.linkWithProvider(_appleAuthProvider());
      await ensureAccountDocument();
    } on FirebaseAuthException catch (e) {
      debugPrint('linkWithApple auth error: ${e.code} - ${e.message}');
      // The Apple account is already linked to another Firebase user.
      // Sign in directly into that existing user account instead.
      if (e.code == 'credential-already-in-use' && e.credential != null) {
        try {
          await signOut();
          final cred = await _auth.signInWithCredential(e.credential!);
          final uid = cred.user?.uid;
          if (uid != null) {
            await ensureAccountDocument();
            await _restoreFromFirestore(uid);
          }
          return; // success — signed in with the existing Apple account
        } catch (innerE) {
          debugPrint('linkWithApple fallback sign-in failed: $innerE');
        }
      }
      rethrow;
    } catch (e) {
      debugPrint('linkWithApple generic error: $e');
      throw FirebaseAuthException(
        code: 'internal-error',
        message: 'Apple link failed: $e',
      );
    }

    try {
      await _firestore.collection('users').doc(user.uid).set({
        'email': user.email,
        'linkedAt': FieldValue.serverTimestamp(),
        'provider': 'apple',
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  /// Sign in with Apple on a new device (iOS only).
  /// Returns true if this identity had never signed in here before — see
  /// signInWithGoogle for why that matters to the caller.
  Future<bool> signInWithApple() async {
    _assertFirebaseReady();

    try {
      await signOut();
      final cred = await _auth.signInWithProvider(_appleAuthProvider());
      final uid = cred.user?.uid;
      if (uid != null) {
        await ensureAccountDocument();
        await _restoreFromFirestore(uid);
      }
      return cred.additionalUserInfo?.isNewUser ?? false;
    } on FirebaseAuthException catch (e) {
      debugPrint('signInWithApple auth error: ${e.code} - ${e.message}');
      rethrow;
    } catch (e) {
      debugPrint('signInWithApple generic error: $e');
      throw FirebaseAuthException(
        code: 'internal-error',
        message: 'Apple sign-in failed: $e',
      );
    }
  }

  /// Pull profile data from Firestore into local SharedPreferences.
  /// Also signs into RevenueCat so purchases are linked to this user.
  Future<void> _restoreFromFirestore(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (!doc.exists) return;
      final data = doc.data()!;
      final prefs = await SharedPreferences.getInstance();

      if (data['displayName'] != null) {
        await prefs.setString(_keyDisplayName, data['displayName']);
      }
      if (data['avatarId'] != null) {
        await prefs.setString(_keyAvatarId, data['avatarId']);
      }
      if (data['city'] != null) {
        await prefs.setString(_keyCity, data['city']);
      }
      if (data['state'] != null) {
        await prefs.setString(_keyState, data['state']);
      }
      if (data['country'] != null) {
        await prefs.setString(_keyCountry, data['country']);
      }
      if (data['countryCode'] != null) {
        await prefs.setString(_keyCountryCode, data['countryCode']);
      }
      if (data['region'] != null) {
        await prefs.setString(_keyRegion, data['region']);
      }
      if (data['vehicle'] is Map<String, dynamic>) {
        final v = Vehicle.fromMap(data['vehicle'] as Map<String, dynamic>);
        await prefs.setString(_keyVehicleMake, v.make);
        await prefs.setString(_keyVehicleModel, v.model);
        await prefs.setInt(_keyVehicleYear, v.year);
        await prefs.setString(_keyVehicleCategory, v.category);
        await prefs.setString(_keyVehicleEmoji, v.emoji);
        await prefs.setString(_legacyVehicleKey, v.fullName);
      }
      final mapPin = data['mapPin'];
      final restoredCarMarkerId =
          data['carMarkerId'] as String? ??
          (mapPin is Map ? mapPin['carMarkerId'] as String? : null);
      if (restoredCarMarkerId != null && restoredCarMarkerId.isNotEmpty) {
        await prefs.setString(_keySelectedCarMarkerId, restoredCarMarkerId);
      }
      if (data['onboarding'] is Map<String, dynamic>) {
        final onboarding = data['onboarding'] as Map<String, dynamic>;
        final focus = onboarding['drivingFocus'];
        final frequency = onboarding['drivingFrequency'];
        if (focus is int) {
          await prefs.setInt('onboarding_driving_focus', focus);
        }
        if (frequency is String && frequency.isNotEmpty) {
          await prefs.setString('onboarding_driving_frequency', frequency);
        }
      }
      // Only a profile with an actual display name counts as "set up" —
      // ensureAccountDocument() creates this doc on first sign-in too, so
      // a brand-new account would otherwise be marked done with no data.
      final displayName = data['displayName'];
      if (displayName is String && displayName.trim().isNotEmpty) {
        await prefs.setBool(_keySetupDone, true);
      }
    } catch (_) {}

    // Link this user's UID to RevenueCat so previous purchases restore
    try {
      if (await Purchases.isConfigured) {
        await Purchases.logIn(uid);
      }
    } catch (e) {
      debugPrint('RevenueCat logIn failed after sign-in: $e');
    }
  }

  /// Called at app startup when local SharedPreferences are empty (e.g. fresh
  /// install after app deletion). If Firebase Auth already has a persisted
  /// session (iOS Keychain, or an active Android session), this fetches the
  /// Firestore profile, restores all local prefs, and returns [true] so the
  /// caller can skip onboarding and go straight to the dashboard.
  ///
  /// Returns [false] if there is no Firebase session, the Firestore doc does
  /// not exist, or setup was never completed on the previous install.
  Future<bool> restoreSessionIfNeeded() async {
    try {
      final user = _auth.currentUser;
      if (user == null) return false;

      await ensureAccountDocument();

      final doc = await _firestore.collection('users').doc(user.uid).get();
      if (!doc.exists) return false;

      final data = doc.data()!;
      final displayName = data['displayName'] as String?;

      // A Firestore doc without a displayName means setup was never finished.
      if (displayName == null || displayName.isEmpty) return false;

      final prefs = await SharedPreferences.getInstance();

      // Restore profile fields
      await prefs.setString(_keyDisplayName, displayName);
      if (data['avatarId'] != null) {
        await prefs.setString(_keyAvatarId, data['avatarId'] as String);
      }

      // Restore location fields
      final locationKeys = {
        _keyCity: 'city',
        _keyState: 'state',
        _keyCountry: 'country',
        _keyCountryCode: 'countryCode',
        _keyRegion: 'region',
      };
      for (final entry in locationKeys.entries) {
        final value = data[entry.value];
        if (value != null) {
          await prefs.setString(entry.key, value as String);
        }
      }

      if (data['vehicle'] is Map<String, dynamic>) {
        final v = Vehicle.fromMap(data['vehicle'] as Map<String, dynamic>);
        await prefs.setString(_keyVehicleMake, v.make);
        await prefs.setString(_keyVehicleModel, v.model);
        await prefs.setInt(_keyVehicleYear, v.year);
        await prefs.setString(_keyVehicleCategory, v.category);
        await prefs.setString(_keyVehicleEmoji, v.emoji);
        await prefs.setString(_legacyVehicleKey, v.fullName);
      }

      final mapPin = data['mapPin'];
      final restoredCarMarkerId =
          data['carMarkerId'] as String? ??
          (mapPin is Map ? mapPin['carMarkerId'] as String? : null);
      if (restoredCarMarkerId != null && restoredCarMarkerId.isNotEmpty) {
        await prefs.setString(_keySelectedCarMarkerId, restoredCarMarkerId);
      }
      if (data['onboarding'] is Map<String, dynamic>) {
        final onboarding = data['onboarding'] as Map<String, dynamic>;
        final focus = onboarding['drivingFocus'];
        final frequency = onboarding['drivingFrequency'];
        if (focus is int) {
          await prefs.setInt('onboarding_driving_focus', focus);
        }
        if (frequency is String && frequency.isNotEmpty) {
          await prefs.setString('onboarding_driving_frequency', frequency);
        }
      }

      // Mark setup as done so future launches skip this restore step
      await prefs.setBool(_keySetupDone, true);

      // Re-link this UID to RevenueCat so purchases are restored too
      try {
        if (await Purchases.isConfigured) {
          await Purchases.logIn(user.uid);
        }
      } catch (e) {
        debugPrint('RevenueCat logIn failed during session restore: $e');
      }

      return true;
    } catch (e) {
      debugPrint('restoreSessionIfNeeded failed: $e');
      return false;
    }
  }

  Future<void> _clearLocalProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final vehiclePhotoPath = prefs.getString(_keyVehiclePhotoPath);
    if (vehiclePhotoPath != null && vehiclePhotoPath.isNotEmpty) {
      try {
        final photo = File(vehiclePhotoPath);
        if (await photo.exists()) await photo.delete();
      } catch (e) {
        debugPrint('Could not remove local vehicle photo: $e');
      }
    }
    await prefs.remove(_keyDisplayName);
    await prefs.remove(_keyCity);
    await prefs.remove(_keyState);
    await prefs.remove(_keyCountry);
    await prefs.remove(_keyCountryCode);
    await prefs.remove(_keyRegion);
    await prefs.remove(_keySetupDone);
    await prefs.remove(_keyAvatarId);
    await prefs.remove(_keyVehicleMake);
    await prefs.remove(_keyVehicleModel);
    await prefs.remove(_keyVehicleYear);
    await prefs.remove(_keyVehicleCategory);
    await prefs.remove(_keyVehicleEmoji);
    await prefs.remove(_keyVehiclePhotoPath);
    await prefs.remove(_legacyVehicleKey);
    await prefs.remove(_keySelectedCarMarkerId);
    for (final key
        in prefs
            .getKeys()
            .where(
              (key) =>
                  key.startsWith('onboarding_') ||
                  key.startsWith('referral_') ||
                  key == 'dev_pro_override',
            )
            .toList()) {
      await prefs.remove(key);
    }
  }

  Future<void> _logOutRevenueCat() async {
    try {
      if (await Purchases.isConfigured) {
        await Purchases.logOut();
      }
    } catch (e) {
      debugPrint('RevenueCat logOut failed: $e');
    }
  }

  /// Permanently removes the signed-in account and its server-owned data.
  Future<void> deleteAccount() async {
    _assertFirebaseReady();
    final user = _auth.currentUser;
    if (user == null) {
      _throwAuthError('not-authenticated', 'No authenticated user found.');
    }

    await beforeAccountChange?.call();
    await _accountBackend.call('deleteAccount', const {
      'confirmation': 'DELETE_MY_ACCOUNT',
    });
    await _logOutRevenueCat();
    await _clearLocalProfile();

    // The backend removes the Firebase Auth user. Clear the cached client
    // session so the app cannot continue with a stale ID token.
    await _auth.signOut();
  }

  /// Sign out and clear all local data.
  Future<void> signOut() async {
    await beforeAccountChange?.call();
    await _clearLocalProfile();

    // Log out of RevenueCat before signing out of Firebase
    await _logOutRevenueCat();

    await _auth.signOut();
  }
}

final userProfileServiceProvider = Provider<UserProfileService>((ref) {
  return UserProfileService(
    beforeAccountChange: () async {
      if (ref.read(tripRecordingProvider).status != RecordingState.idle) {
        await ref.read(tripRecordingProvider.notifier).stopTrip();
      }
      // Delete precise live location while Firebase Auth still authorizes the
      // owner. The operation is serialized behind any in-flight publish.
      await ref.read(friendServiceProvider).clearPresence();
    },
  );
});

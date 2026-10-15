// GENERATED CONFIG -- manually authored from Firebase console values for triprank-46696
// Provides DefaultFirebaseOptions for supported platforms.

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Web is not configured');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return macos;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not supported for this platform.',
        );
    }
  }

  // Android: package com.trippulse.triprank
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCEFv5hrVyrL9xIUqopZwnWpFBvbUzHrO8',
    appId: '1:380894413223:android:e0f582aa5f8dc91549f682',
    messagingSenderId: '380894413223',
    projectId: 'triprank-46696',
    storageBucket: 'triprank-46696.firebasestorage.app',
  );

  // iOS: bundle com.trippulse.tripPulseAi
  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyDhl6jesUlLtEFKjfkbOnB7Y2BYAr4bcCI',
    appId: '1:380894413223:ios:56e54e757d02cfeb49f682',
    messagingSenderId: '380894413223',
    projectId: 'triprank-46696',
    storageBucket: 'triprank-46696.firebasestorage.app',
    iosClientId:
        '380894413223-4dg0shkuda7vo59c13v75e2u2r0bpgdc.apps.googleusercontent.com',
    iosBundleId: 'com.trippulse.tripPulseAi',
  );

  // macOS mirrors iOS config
  static const FirebaseOptions macos = FirebaseOptions(
    apiKey: 'AIzaSyDhl6jesUlLtEFKjfkbOnB7Y2BYAr4bcCI',
    appId: '1:380894413223:ios:56e54e757d02cfeb49f682',
    messagingSenderId: '380894413223',
    projectId: 'triprank-46696',
    storageBucket: 'triprank-46696.firebasestorage.app',
    iosClientId:
        '380894413223-4dg0shkuda7vo59c13v75e2u2r0bpgdc.apps.googleusercontent.com',
    iosBundleId: 'com.trippulse.tripPulseAi',
  );
}

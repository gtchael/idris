import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Firebase configuration options for the IDRIS project (`idris-3f8b3`).
class DefaultFirebaseOptions {
  /// Web OAuth 2.0 Client ID (client_type 3) from `google-services.json`,
  /// required as `serverClientId` by `google_sign_in` 7.x on Android to mint
  /// ID tokens accepted by Firebase Authentication.
  static const String googleServerClientId =
      '34794698735-7f7nvhcb03f32398t60bmq89aksfimmq.apps.googleusercontent.com';

  static FirebaseOptions? get currentPlatformOrNull {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return null;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAy1pXpfvTgA8bXCicFYGGGFk1SBMlBFTs',
    appId: '1:34794698735:web:b991c7d7a9184a9bc2681a',
    messagingSenderId: '34794698735',
    projectId: 'idris-3f8b3',
    authDomain: 'idris-3f8b3.firebaseapp.com',
    databaseURL:
        'https://idris-3f8b3-default-rtdb.asia-southeast1.firebasedatabase.app',
    storageBucket: 'idris-3f8b3.firebasestorage.app',
    measurementId: 'G-TCM8T7K6FH',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCuOT7BfEodZEV4fPwdczvLE2-H1_CLkhk',
    appId: '1:34794698735:android:08ce0a4875d21153c2681a',
    messagingSenderId: '34794698735',
    projectId: 'idris-3f8b3',
    databaseURL:
        'https://idris-3f8b3-default-rtdb.asia-southeast1.firebasedatabase.app',
    storageBucket: 'idris-3f8b3.firebasestorage.app',
  );
}

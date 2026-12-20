import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

import 'config/app_config.dart';

/// Firebase options built from the placeholders in `lib/config/app_config.dart`.
///
/// The app passes these explicitly to `Firebase.initializeApp`, so no
/// `google-services.json` / `GoogleService-Info.plist` is required in the
/// project. Fill in `AppConfig` with the values from Firebase Console.
class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Web is not configured for this project.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'Firebase Auth is not supported on $defaultTargetPlatform. '
          'The app runs in offline mode on desktop.',
        );
    }
  }

  static FirebaseOptions get android => FirebaseOptions(
        apiKey: AppConfig.firebaseApiKeyAndroid,
        appId: AppConfig.firebaseAppIdAndroid,
        messagingSenderId: AppConfig.firebaseMessagingSenderId,
        projectId: AppConfig.firebaseProjectId,
        storageBucket: AppConfig.firebaseStorageBucket,
        authDomain: AppConfig.firebaseAuthDomain,
      );

  static FirebaseOptions get ios => FirebaseOptions(
        apiKey: AppConfig.firebaseApiKeyIos,
        appId: AppConfig.firebaseAppIdIos,
        messagingSenderId: AppConfig.firebaseMessagingSenderId,
        projectId: AppConfig.firebaseProjectId,
        storageBucket: AppConfig.firebaseStorageBucket,
        authDomain: AppConfig.firebaseAuthDomain,
        iosClientId: AppConfig.googleIosClientId,
      );
}

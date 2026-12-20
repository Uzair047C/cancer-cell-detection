import 'package:flutter/foundation.dart';

/// Central place for every credential and endpoint the app needs.
///
/// Values marked `REPLACE_ME` are placeholders. Fill them in once your
/// Firebase project / Google OAuth client IDs are ready — see README.md →
/// "Firebase & Google Sign-In setup" for the exact steps.
class AppConfig {
  AppConfig._();

  // ── App identity ───────────────────────────────────────────────────────────
  static const String appName = 'medAI';
  static const String androidPackageName = 'com.medai.cancer_cells_app';
  static const String iosBundleId = 'com.medai.cancerCellsApp';

  // ── Firebase project options ───────────────────────────────────────────────
  // Firebase Console → Project settings → General → Your apps → Android app.
  static const String firebaseProjectId = 'REPLACE_ME_PROJECT_ID';
  static const String firebaseApiKeyAndroid = 'REPLACE_ME_ANDROID_API_KEY';
  static const String firebaseAppIdAndroid = 'REPLACE_ME_ANDROID_APP_ID';
  static const String firebaseApiKeyIos = 'REPLACE_ME_IOS_API_KEY';
  static const String firebaseAppIdIos = 'REPLACE_ME_IOS_APP_ID';
  static const String firebaseMessagingSenderId = 'REPLACE_ME_SENDER_ID';
  static const String firebaseStorageBucket = 'REPLACE_ME.appspot.com';
  static const String firebaseAuthDomain = 'REPLACE_ME.firebaseapp.com';

  // ── Google OAuth client IDs ────────────────────────────────────────────────
  // Google Cloud Console → APIs & Services → Credentials (the Firebase project
  // creates the Android/iOS/Web clients automatically once the apps are added).
  //
  // Web client ID — REQUIRED on Android as `serverClientId` so that Google
  // Sign-In returns an ID token that Firebase Auth can exchange for a session.
  static const String googleServerClientId =
      'REPLACE_ME_WEB_CLIENT_ID.apps.googleusercontent.com';

  // Android client ID — optional at runtime (Android identifies the app by
  // package name + SHA-1 fingerprint registered in Firebase). Kept here for
  // reference / documentation.
  static const String googleAndroidClientId =
      'REPLACE_ME_ANDROID_CLIENT_ID.apps.googleusercontent.com';

  // iOS client ID — also used as FirebaseOptions.clientId on iOS.
  static const String googleIosClientId =
      'REPLACE_ME_IOS_CLIENT_ID.apps.googleusercontent.com';

  // ── NVIDIA VLM API ─────────────────────────────────────────────────────────
  // The API key can be supplied in either of two ways:
  //   1. At build/run time:  flutter run --dart-define=NVIDIA_API_KEY=nvapi-...
  //   2. Inside the app:     Profile tab → NVIDIA VLM API → API key → Save
  // Get a key at https://build.nvidia.com (it starts with `nvapi-`).
  static const String nvidiaApiKeyFromEnvironment =
      String.fromEnvironment('NVIDIA_API_KEY');

  static const String nvidiaApiBaseUrl = 'https://integrate.api.nvidia.com/v1';
  static const String nvidiaDefaultModel = 'meta/llama-3.2-11b-vision-instruct';

  /// Vision models that are commonly available on the NVIDIA API catalog.
  /// The model field in Profile is free-text, so any VLM served at the base
  /// URL can be typed in.
  static const List<String> nvidiaSuggestedModels = [
    'meta/llama-3.2-11b-vision-instruct',
    'meta/llama-3.2-90b-vision-instruct',
    'nvidia/llama-3.1-nemotron-nano-vl-8b-v1',
    'microsoft/phi-3.5-vision-instruct',
    'google/gemma-3-27b-it',
    'qwen/qwen2.5-vl-72b-instruct',
  ];

  // ── Derived helpers ────────────────────────────────────────────────────────
  static bool get isFirebaseConfigured =>
      !_isPlaceholder(firebaseProjectId) &&
      !_isPlaceholder(firebaseApiKeyAndroid) &&
      !_isPlaceholder(firebaseAppIdAndroid) &&
      !_isPlaceholder(firebaseMessagingSenderId);

  static bool get isGoogleOAuthConfigured =>
      !_isPlaceholder(googleServerClientId);

  /// Firebase Auth supports Android, iOS, macOS and Web. Desktop builds
  /// (Windows/Linux) run in offline mode without Firebase.
  static bool get supportsFirebaseAuth {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  static bool _isPlaceholder(String value) =>
      value.trim().isEmpty || value.contains('REPLACE_ME');
}

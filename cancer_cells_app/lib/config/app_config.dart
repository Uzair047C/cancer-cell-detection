import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Central place for every credential and endpoint the app needs.
///
/// Firebase / Google OAuth values are read from the `.env` asset (loaded in
/// `main.dart` via `flutter_dotenv`) — see `.env.example` for the full list
/// and README.md for how to obtain each value. Defaults are used as fallbacks
/// when a key is missing or `.env` was not loaded (e.g. in unit tests).
class AppConfig {
  AppConfig._();

  // ── App identity ───────────────────────────────────────────────────────────
  static const String appName = 'medAI';
  static const String androidPackageName = 'com.medai.cancer_cells_app';
  static const String iosBundleId = 'com.medai.cancerCellsApp';

  // ── On-device prediction model ─────────────────────────────────────────────
  /// Keras brain-tumor classifier converted to TensorFlow Lite (see
  /// `tools/convert_model.py`) and bundled with the app.
  static const String modelAsset =
      'assets/models/brain_tumor_classifier.tflite';
  static const String modelDisplayName = 'brain_tumor_classifier (on-device CNN)';
  static const int modelInputSize = 128;

  // ── Firebase project options ───────────────────────────────────────────────
  static String get firebaseProjectId => _env('FIREBASE_PROJECT_ID');
  static String get firebaseApiKeyAndroid => _env('FIREBASE_API_KEY_ANDROID');
  static String get firebaseAppIdAndroid => _env('FIREBASE_APP_ID_ANDROID');
  static String get firebaseApiKeyIos => _env('FIREBASE_API_KEY_IOS');
  static String get firebaseAppIdIos => _env('FIREBASE_APP_ID_IOS');
  static String get firebaseMessagingSenderId =>
      _env('FIREBASE_MESSAGING_SENDER_ID');
  static String get firebaseStorageBucket => _env('FIREBASE_STORAGE_BUCKET');
  static String get firebaseAuthDomain => _env('FIREBASE_AUTH_DOMAIN');

  // ── Google OAuth client IDs ────────────────────────────────────────────────
  /// Web client ID — required on Android as the `serverClientId` so that
  /// Google Sign-In returns an ID token that Firebase Auth can exchange.
  static String get googleServerClientId => _env('GOOGLE_SERVER_CLIENT_ID');

  /// Android client ID (optional at runtime — Android identifies the app by
  /// package name + SHA-1 fingerprint registered in Firebase).
  static String get googleAndroidClientId => _env('GOOGLE_ANDROID_CLIENT_ID');

  /// iOS client ID — also used as `FirebaseOptions.clientId` on iOS.
  static String get googleIosClientId => _env('GOOGLE_IOS_CLIENT_ID');

  // ── NVIDIA Inference API (chatbot) ─────────────────────────────────────────
  /// OpenAI-compatible base URL for NVIDIA's hosted inference API.
  static String get nvidiaApiBaseUrl => _env(
        'NVIDIA_API_BASE_URL',
        fallback: 'https://integrate.api.nvidia.com/v1',
      );

  /// NVIDIA API key (`nvapi-…`) used by the online assistant.
  static String get nvidiaApiKey => _env('NVIDIA_API_KEY');

  /// Model id sent to the NVIDIA chat-completions endpoint.
  static String get nvidiaModel => _env(
        'NVIDIA_MODEL',
        fallback: 'nvidia/nemotron-3.5-super-vl-120b-a12b',
      );

  static bool get isNvidiaConfigured =>
      !_isPlaceholder(nvidiaApiBaseUrl) && !_isPlaceholder(nvidiaApiKey);

  // ── Derived helpers ────────────────────────────────────────────────────────
  static bool get isFirebaseConfigured {
    if (_isPlaceholder(firebaseProjectId) ||
        _isPlaceholder(firebaseMessagingSenderId)) {
      return false;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return !_isPlaceholder(firebaseApiKeyIos) &&
          !_isPlaceholder(firebaseAppIdIos);
    }
    return !_isPlaceholder(firebaseApiKeyAndroid) &&
        !_isPlaceholder(firebaseAppIdAndroid);
  }

  static bool get isGoogleOAuthConfigured =>
      !_isPlaceholder(googleServerClientId);

  /// Firebase Auth supports Android, iOS, macOS and Web. Desktop builds
  /// (Windows/Linux) run in offline mode without Firebase.
  static bool get supportsFirebaseAuth {
    if (kIsWeb) return true;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  static String _env(String key, {String fallback = ''}) {
    try {
      final value = dotenv.maybeGet(key)?.trim();
      if (value != null && value.isNotEmpty) return value;
    } catch (_) {
      // `.env` not loaded (unit tests) — fall through to the fallback.
    }
    return fallback.trim();
  }

  static bool _isPlaceholder(String value) =>
      value.trim().isEmpty || value.contains('REPLACE_ME');
}

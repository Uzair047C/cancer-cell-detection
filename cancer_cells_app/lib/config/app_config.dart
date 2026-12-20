import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Central place for every credential and endpoint the app needs.
///
/// Values are read from the `.env` asset (loaded in `main.dart` via
/// `flutter_dotenv`) — see `.env.example` for the full list and README.md for
/// how to obtain each value. Compile-time `--dart-define` values and defaults
/// are used as fallbacks when a key is missing or `.env` was not loaded
/// (e.g. in unit tests).
class AppConfig {
  AppConfig._();

  // ── App identity ───────────────────────────────────────────────────────────
  static const String appName = 'medAI';
  static const String androidPackageName = 'com.medai.cancer_cells_app';
  static const String iosBundleId = 'com.medai.cancerCellsApp';

  // ── Defaults ───────────────────────────────────────────────────────────────
  static const String defaultNvidiaApiBaseUrl =
      'https://integrate.api.nvidia.com/v1';
  static const String defaultNvidiaModel =
      'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning';

  /// Vision models that are commonly available on the NVIDIA API catalog.
  /// The model field in Profile is free-text, so any VLM served at the base
  /// URL can be typed in.
  static const List<String> nvidiaSuggestedModels = [
    'meta/llama-3.2-11b-vision-instruct',
    'meta/llama-3.2-90b-vision-instruct',
    'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning',
    'nvidia/llama-3.1-nemotron-nano-vl-8b-v1',
    'microsoft/phi-3.5-vision-instruct',
    'google/gemma-3-27b-it',
    'qwen/qwen2.5-vl-72b-instruct',
  ];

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

  // ── NVIDIA VLM API ─────────────────────────────────────────────────────────
  /// Key from `.env` (`NVIDIA_API_KEY`), or a compile-time
  /// `--dart-define=NVIDIA_API_KEY=...`, or empty. The key can also be entered
  /// in the app under Profile → NVIDIA VLM API.
  static String get nvidiaApiKeyDefault => _env(
        'NVIDIA_API_KEY',
        fallback: const String.fromEnvironment('NVIDIA_API_KEY'),
      );

  static String get nvidiaApiBaseUrl => _env(
        'NVIDIA_API_BASE_URL',
        fallback: defaultNvidiaApiBaseUrl,
      );

  static String get nvidiaDefaultModel => _env(
        'NVIDIA_VLM_MODEL',
        fallback: defaultNvidiaModel,
      );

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

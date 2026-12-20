import 'package:cancer_cells_app/config/app_config.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(dotenv.clean);

  test('uses safe defaults before .env is loaded', () {
    dotenv.clean();
    expect(AppConfig.nvidiaApiBaseUrl, AppConfig.defaultNvidiaApiBaseUrl);
    expect(AppConfig.nvidiaDefaultModel, AppConfig.defaultNvidiaModel);
    expect(AppConfig.nvidiaApiKeyDefault, isEmpty);
    expect(AppConfig.isFirebaseConfigured, isFalse);
    expect(AppConfig.isGoogleOAuthConfigured, isFalse);
  });

  test('reads values from a loaded env map', () {
    dotenv.loadFromString(envString: '''
NVIDIA_API_KEY=nvapi-from-env
NVIDIA_API_BASE_URL=https://vlm.example.test/v1
NVIDIA_VLM_MODEL=test/vlm
FIREBASE_PROJECT_ID=demo-project
FIREBASE_API_KEY_ANDROID=android-key
FIREBASE_APP_ID_ANDROID=1:123:android:abc
FIREBASE_MESSAGING_SENDER_ID=123456
GOOGLE_SERVER_CLIENT_ID=web-client.apps.googleusercontent.com
''');

    expect(AppConfig.nvidiaApiKeyDefault, 'nvapi-from-env');
    expect(AppConfig.nvidiaApiBaseUrl, 'https://vlm.example.test/v1');
    expect(AppConfig.nvidiaDefaultModel, 'test/vlm');
    expect(AppConfig.firebaseProjectId, 'demo-project');
    expect(AppConfig.firebaseApiKeyAndroid, 'android-key');
    expect(AppConfig.isFirebaseConfigured, isTrue);
    expect(AppConfig.isGoogleOAuthConfigured, isTrue);
  });

  test('bundled .env.example asset loads cleanly with safe defaults', () async {
    await dotenv.load(fileName: '.env.example');
    expect(dotenv.isInitialized, isTrue);
    // The committed example contains only placeholders.
    expect(AppConfig.nvidiaDefaultModel, AppConfig.defaultNvidiaModel);
    expect(AppConfig.nvidiaApiBaseUrl, AppConfig.defaultNvidiaApiBaseUrl);
    expect(AppConfig.isFirebaseConfigured, isFalse);
    expect(AppConfig.isGoogleOAuthConfigured, isFalse);
  });

  test('local .env asset is bundled and loadable when present', () async {
    try {
      await dotenv.load(fileName: '.env');
    } catch (_) {
      return; // Fresh clone without a local .env — covered by the example test.
    }
    expect(dotenv.isInitialized, isTrue);
    expect(AppConfig.nvidiaApiBaseUrl, isNotEmpty);
    expect(AppConfig.nvidiaDefaultModel, isNotEmpty);
  });
}

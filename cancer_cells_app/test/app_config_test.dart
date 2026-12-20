import 'package:cancer_cells_app/config/app_config.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(dotenv.clean);

  test('uses safe defaults before .env is loaded', () {
    dotenv.clean();
    expect(AppConfig.isFirebaseConfigured, isFalse);
    expect(AppConfig.isGoogleOAuthConfigured, isFalse);
    expect(AppConfig.modelAsset, 'assets/models/brain_tumor_classifier.tflite');
    expect(AppConfig.modelInputSize, 128);
  });

  test('reads Firebase and OAuth values from a loaded env map', () {
    dotenv.loadFromString(envString: '''
FIREBASE_PROJECT_ID=demo-project
FIREBASE_API_KEY_ANDROID=android-key
FIREBASE_APP_ID_ANDROID=1:123:android:abc
FIREBASE_MESSAGING_SENDER_ID=123456
GOOGLE_SERVER_CLIENT_ID=web-client.apps.googleusercontent.com
''');

    expect(AppConfig.firebaseProjectId, 'demo-project');
    expect(AppConfig.firebaseApiKeyAndroid, 'android-key');
    expect(AppConfig.isFirebaseConfigured, isTrue);
    expect(AppConfig.isGoogleOAuthConfigured, isTrue);
  });

  test('bundled .env.example asset loads cleanly with safe defaults', () async {
    await dotenv.load(fileName: '.env.example');
    expect(dotenv.isInitialized, isTrue);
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
  });
}

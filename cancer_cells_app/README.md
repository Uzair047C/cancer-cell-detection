# medAI — Cancer Cell Detection (Flutter app)

A Flutter rebuild of the original **cancer_cells** project (React web portal +
microservices backend). Everything runs in one app:

- **Firebase Authentication** — Google OAuth sign-in plus email/password
  (with an offline mode until Firebase is configured).
- **On-device tumor screening** — the trained Keras model from the original
  project (`brain_tumor_classifier.keras`) is converted to TensorFlow Lite and
  bundled in the app. The picked MRI image is classified **entirely on the
  device** with `flutter_litert` (no API key, no internet needed):
  RGB → 128×128 → /255 → CNN → sigmoid probability → **Tumor Present** if
  > 0.5, otherwise **No Tumor**.
- **Processed views** — six image variants are generated **on-device** in pure
  Dart (original, CLAHE enhanced, JET heatmap, Canny edges, morphological
  open+close, contours detected) and shown in a gallery.
- **medAI Assistant chat** — a built-in offline assistant that explains the
  classification, confidence, processed views, model, privacy and next steps.
  "Ask medAI about this scan" on a result opens the chat with the scan context.
- **Reports** — every scan is saved locally (image copy + result), can be
  reviewed, exported as a PDF report (print / save), and deleted.
- **Profile** — account info, model info, Firebase setup status, sign out.

---

## Quick start

```bash
cd cancer_cells_app
cp .env.example .env        # Windows: copy .env.example .env
# → edit .env with your Firebase + Google OAuth values
flutter pub get
flutter run                 # Android device/emulator, or -d windows
```

- On **Windows/Linux** desktop the app runs in **offline mode** (Firebase Auth
  is not supported there) — scanning, history, chat and PDF still work.
- On **Android/iOS** with an empty `.env`, the sign-in screen explains the
  setup and offers **Continue offline**. Once `.env` is filled in, sign-in is
  required.
- **No prediction API key is needed** — the model is bundled in the app.

---

## Configuration (`.env`)

`.env` is loaded at startup by `flutter_dotenv` (see `lib/config/app_config.dart`).
It is **git-ignored** — keep `.env.example` in sync. A missing `.env` falls back
to `.env.example`, so fresh clones still build.

| Key | Where to get it |
| --- | --- |
| `FIREBASE_PROJECT_ID` | Firebase Console → Project settings → General → Project ID |
| `FIREBASE_API_KEY_ANDROID` | Firebase Console → Your apps → Android app → `google-services.json` → `api_key[].current_key` |
| `FIREBASE_APP_ID_ANDROID` | Same file → `client_info.mobilesdk_app_id` (format `1:…:android:…`) |
| `FIREBASE_API_KEY_IOS`, `FIREBASE_APP_ID_IOS` | Same values for the iOS app (`GoogleService-Info.plist`: `API_KEY`, `GOOGLE_APP_ID`) |
| `FIREBASE_MESSAGING_SENDER_ID` | `project_info.project_number` / `GCM_SENDER_ID` |
| `FIREBASE_STORAGE_BUCKET` | `project_info.storage_bucket` (e.g. `my-project.firebasestorage.app`) |
| `FIREBASE_AUTH_DOMAIN` | `my-project.firebaseapp.com` |
| `GOOGLE_SERVER_CLIENT_ID` | **Web** OAuth client ID (`….apps.googleusercontent.com`) — required on Android as `serverClientId` |
| `GOOGLE_ANDROID_CLIENT_ID` | Android OAuth client ID (reference only; Android matches by package + SHA-1) |
| `GOOGLE_IOS_CLIENT_ID` | iOS OAuth client ID |

The app passes Firebase options explicitly in Dart (`lib/firebase_options.dart`),
so **`google-services.json` / `GoogleService-Info.plist` are not required** in
the project.

> **Note:** `.env` is bundled into the app binary as an asset. It keeps values
> out of git, but it is not a secure vault.

---

## Firebase & Google Sign-In setup

The app identity is already set:

- Android package: **`com.medai.cancer_cells_app`**
- iOS bundle ID: **`com.medai.cancerCellsApp`**

Steps (once you have the client IDs and SHA-1):

1. **Create the Firebase project** at <https://console.firebase.google.com>.
2. **Add an Android app** with package `com.medai.cancer_cells_app`
   (and an iOS app with bundle ID `com.medai.cancerCellsApp` if needed).
3. **Enable sign-in providers**: Firebase Console → Authentication →
   Sign-in method → enable **Google** and **Email/Password**.
4. **Register your SHA-1 fingerprint(s)**: Firebase Console → Project settings →
   Your apps → Android app → *Add fingerprint*.
   Get the debug SHA-1 with:

   ```bash
   cd android
   ./gradlew signingReport        # Windows: gradlew.bat signingReport
   ```

   Look for `SHA1` under `Variant: debug`. Add your release keystore SHA-1 too
   before shipping a release build.
5. **Copy the values into `.env`** (see the table above). After adding the
   SHA-1, re-download `google-services.json`: its `oauth_client` array lists
   the **Web** client (`"client_type": 3`) → `GOOGLE_SERVER_CLIENT_ID` and the
   **Android** client (`"client_type": 1`) → `GOOGLE_ANDROID_CLIENT_ID`.
6. **iOS**: copy the iOS client ID into `GOOGLE_IOS_CLIENT_ID` and set
   `GIDClientID` + the reversed client ID URL scheme in
   `ios/Runner/Info.plist`.
7. **Rebuild** (`flutter run`). The sign-in screen now shows *Continue with
   Google* and the email/password form.

### Offline mode

When Firebase options or the OAuth client ID are empty — or on desktop
platforms — the app offers **Continue offline**. Reports are stored on the
device under the `local` owner and are not synced.

---

## On-device prediction model

The original project's model — `cancer_cells-master/z_monolithic/brain_tumor_classifier.keras`
— is converted to a TensorFlow Lite flatbuffer and bundled as
`assets/models/brain_tumor_classifier.tflite` (4.88 MB):

```
Input:  [1, 128, 128, 3] float32   (RGB, pixel values / 255)
CNN:    Conv2D(16) → Pool → Conv2D(32) → Pool → Conv2D(64) → Pool →
        Conv2D(128) → Pool → Flatten → Dense(256, relu) → Dense(1, sigmoid)
Output: [1, 1] float32             (tumor probability)
Label:  probability > 0.5 → "Tumor Present", else "No Tumor"
```

- Preprocessing mirrors the original Python service:
  `PIL.Image.convert("RGB").resize((128, 128)) / 255.0` (see
  `preprocessForModel` in `lib/services/image_processor.dart`).
- Inference uses `flutter_litert` (LiteRT, formerly TensorFlow Lite) with the
  native runtime bundled automatically for Android, iOS and Windows.
- The UI shows **confidence** = probability of the predicted class (0–100 %),
  and the detailed findings include the raw **tumor probability**.
- The model runs fully on-device: no network call, no API key.

### Re-converting the model

The conversion script is kept in `tools/convert_model.py`:

```bash
python tools/convert_model.py \
  --keras ../cancer_cells-master/z_monolithic/brain_tumor_classifier.keras \
  --out assets/models/brain_tumor_classifier.tflite \
  --test-dir ../cancer_cells-master/z_model_training_/test_images
```

Requirements: `tensorflow` (2.16+), `pillow`, `numpy`. The script also
sanitises the Keras config (removes `quantization_config: null` written by
newer Keras versions) and verifies TFLite vs Keras on the labelled test set.

Last verification run on the 255 test images:

```
max |keras - tflite| probability diff : 0.000000
class mismatches                      : 0
keras accuracy                        : 233/255 (91.4%)
tflite accuracy                       : 233/255 (91.4%)
```

---

## Processed views

After each scan the app generates six variants in Dart (`image_processor.dart`):

| Variant | What it shows |
| --- | --- |
| Original | Untouched input image |
| CLAHE Enhanced | Contrast-limited adaptive histogram equalization (8×8 tiles, clip 2.0) |
| Heatmap | JET colour map of the grayscale intensity |
| Canny Edges | Canny edge detection (thresholds 100 / 200) |
| Morphological Open Close | Threshold + 5×5 ellipse open then close |
| Contours Detected | Bright regions (> 210) outlined in green |

These are for visual reference; the classifier always uses the original RGB
image. Tap any image in the gallery to view it full size.

---

## medAI Assistant (chat)

The **Chat** tab is powered by `LocalAssistant` — an offline, rule-based
assistant with a built-in knowledge base (no API, works offline). It answers
questions about:

- what "Tumor Present" / "No Tumor" and confidence mean,
- how the on-device CNN works (input, layers, threshold),
- what the processed images show,
- privacy (images never leave the device),
- reports / PDF export,
- symptoms, next steps and general brain-MRI questions.

Results include **Ask medAI about this scan**, which opens the Chat tab with
the scan summary shown as context (dismissible). The conversation is scoped to
the signed-in user and can be cleared.

---

## Project structure

```
cancer_cells_app/
├── .env / .env.example            # Firebase + Google OAuth config (git-ignored .env)
├── assets/
│   ├── fonts/                     # Roboto TTFs used in the PDF report
│   └── models/brain_tumor_classifier.tflite
├── tools/convert_model.py         # Keras → TFLite conversion + parity check
├── lib/
│   ├── main.dart                  # loads .env, builds services, runApp
│   ├── app.dart                   # MaterialApp + AuthGate (splash/auth/home)
│   ├── app_scope.dart             # InheritedWidget with the app services
│   ├── firebase_options.dart      # FirebaseOptions built from AppConfig
│   ├── config/
│   │   ├── app_config.dart        # .env values, model constants
│   │   └── app_theme.dart         # palette & Material 3 theme
│   ├── models/
│   │   ├── prediction_result.dart # classification outcome
│   │   ├── scan_report.dart       # saved report + JSON (de)serialisation
│   │   └── chat_message.dart      # one chat turn
│   ├── services/
│   │   ├── auth_service.dart      # Firebase Auth (Google + email/password)
│   │   ├── tumor_classifier.dart  # on-device TFLite classifier
│   │   ├── image_processor.dart   # model preprocessing + 6 variant generators
│   │   ├── report_store.dart      # local history (prefs + image files)
│   │   ├── local_assistant.dart   # offline assistant knowledge base
│   │   ├── chat_controller.dart   # chat state
│   │   └── pdf_report_service.dart# PDF report + system print/save
│   ├── screens/
│   │   ├── auth_screen.dart       # sign in / register / offline card
│   │   ├── home_screen.dart       # Scan · Reports · Chat · Profile shell
│   │   ├── scan_screen.dart       # pick → analyze → result + gallery
│   │   ├── reports_screen.dart    # history list
│   │   ├── report_detail_screen.dart
│   │   ├── chat_screen.dart       # medAI Assistant conversation
│   │   └── profile_screen.dart    # account, model info, setup status
│   ├── widgets/                   # brand, outcome card, gallery, banners
│   └── utils/formatters.dart
├── test/                          # 31 unit/widget tests (see below)
├── android/ ios/ windows/         # platform projects
└── pubspec.yaml
```

### How a scan flows

1. **Scan tab** → *Gallery* / *Camera* picks an image (`image_picker`); its
   dimensions are read in an isolate.
2. *Analyze scan* → `TfliteTumorClassifier.classify` (preprocess in isolate →
   LiteRT inference on-device) runs in parallel with `generateVariants`
   (isolate, 6 views).
3. The outcome card shows the label, confidence meter, summary and expandable
   findings; the gallery shows the processed views (tap to zoom).
4. The report (original image copy + result) is saved to local history under
   the signed-in user (or `local` in offline mode).
5. **Print / Save PDF** renders a clinical report (result, metadata, findings,
   six processed views, disclaimer) and opens the system print/save dialog.
6. **Ask medAI about this scan** opens the Chat tab with the scan summary as
   context.
7. **Reports tab** lists saved examinations with thumbnails; open one to see
   details, regenerate the gallery, export PDF or delete.

---

## Run, build & test

```bash
flutter pub get
flutter run                         # pick a connected device/emulator
flutter run -d windows              # desktop (offline mode)
flutter build apk --release         # Android APK
flutter build windows --release     # Windows executable
flutter analyze
flutter test                        # 31 tests
```

> **Android build tip:** `android/gradle.properties` sets
> `kotlin.incremental=false` because Kotlin incremental compilation fails when
> the project (`D:`) and the pub cache (`C:`) are on different Windows drives.
> You can re-enable it on single-drive setups.

### Tests

| File | Covers |
| --- | --- |
| `test/classifier_test.dart` | Real TFLite model on MRI test images (tumor → Tumor Present, normal → No Tumor) |
| `test/image_processor_test.dart` | Dimensions, model preprocessing tensor, all six variants, Canny/contours sanity |
| `test/assistant_test.dart` | Offline assistant replies + chat controller state |
| `test/chat_test.dart` | Chat tab: suggestion chip, typed question, clear |
| `test/scan_flow_test.dart` | Full UI flow: pick → classify → variants → saved report → ask medAI |
| `test/models_test.dart` | JSON round-trips for results and reports |
| `test/pdf_report_test.dart` | PDF generation for positive/negative reports (with Roboto) |
| `test/app_config_test.dart` | `.env` / `.env.example` loading, Firebase/OAuth detection |
| `test/widget_test.dart` | Offline auth screen + *Continue offline* |

---

## Disclaimer

Automated outputs support clinical review and are not a sole basis for
diagnosis. Authorized personnel only.

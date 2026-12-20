# medAI — Cancer Cell Detection (Flutter app)

A Flutter rebuild of the original **cancer_cells** project (React web portal +
microservices backend). Everything runs in one app:

- **Firebase Authentication** — Google OAuth sign-in plus email/password
  (with an offline mode until Firebase is configured).
- **Tumor screening** — the picked MRI image is sent to an **NVIDIA-hosted
  vision-language model (VLM)** through the OpenAI-compatible
  `chat/completions` API, which returns a classification
  (`Tumor Present` / `No Tumor`), confidence, summary and detailed findings.
- **Processed views** — six image variants are generated **on-device** in pure
  Dart (original, CLAHE enhanced, JET heatmap, Canny edges, morphological
  open+close, contours detected) and shown in a gallery.
- **Reports** — every scan is saved locally (image copy + result), can be
  reviewed, exported as a PDF report (print / save), and deleted.
- **Profile & settings** — account info, NVIDIA API key / model / base URL,
  Firebase setup status, sign out.

> The Keras weights (`brain_tumor_classifier.keras`) from the original project
> are **not** bundled in this app. Prediction is done by the NVIDIA VLM API.

---

## Quick start

```bash
cd cancer_cells_app
cp .env.example .env        # Windows: copy .env.example .env
# → edit .env and add your NVIDIA_API_KEY (and Firebase/OAuth values later)
flutter pub get
flutter run                 # Android device/emulator, or -d windows / -d chrome
```

- On **Windows/Linux** desktop the app runs in **offline mode** (Firebase Auth
  is not supported there) — the full scan, history and PDF flow still works.
- On **Android/iOS** with an empty `.env`, the sign-in screen explains the
  setup and offers **Continue offline**. Once `.env` is filled in, sign-in is
  required.
- You can also add the NVIDIA key inside the app:
  **Profile → NVIDIA VLM API → API key → Save** (stored on the device).

---

## Configuration (`.env`)

`.env` is loaded at startup by `flutter_dotenv` (see `lib/config/app_config.dart`).
It is **git-ignored** — keep `.env.example` in sync. A missing `.env` falls back
to `.env.example`, so fresh clones still build.

| Key | Where to get it |
| --- | --- |
| `NVIDIA_API_KEY` | [build.nvidia.com](https://build.nvidia.com) → API key (`nvapi-…`). Optional — can be entered in-app instead. |
| `NVIDIA_API_BASE_URL` | Default `https://integrate.api.nvidia.com/v1` |
| `NVIDIA_VLM_MODEL` | Default `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning` (any VLM served at the base URL works) |
| `FIREBASE_PROJECT_ID` | Firebase Console → Project settings → General → Project ID |
| `FIREBASE_API_KEY_ANDROID` | Firebase Console → Your apps → Android app → `google-services.json` → `mobilesdk_app_id` sibling `api_key[].current_key` |
| `FIREBASE_APP_ID_ANDROID` | Same file → `client_info.mobilesdk_app_id` (format `1:…:android:…`) |
| `FIREBASE_API_KEY_IOS`, `FIREBASE_APP_ID_IOS` | Same values for the iOS app (`GoogleService-Info.plist`: `API_KEY`, `GOOGLE_APP_ID`) |
| `FIREBASE_MESSAGING_SENDER_ID` | `project_info.project_number` / `GCM_SENDER_ID` |
| `FIREBASE_STORAGE_BUCKET` | `project_info.storage_bucket` (e.g. `my-project.appspot.com`) |
| `FIREBASE_AUTH_DOMAIN` | `my-project.firebaseapp.com` |
| `GOOGLE_SERVER_CLIENT_ID` | **Web** OAuth client ID (`….apps.googleusercontent.com`) — required on Android as `serverClientId` |
| `GOOGLE_ANDROID_CLIENT_ID` | Android OAuth client ID (reference only; Android matches by package + SHA-1) |
| `GOOGLE_IOS_CLIENT_ID` | iOS OAuth client ID |

The app passes Firebase options explicitly in Dart (`lib/firebase_options.dart`),
so **`google-services.json` / `GoogleService-Info.plist` are not required** in
the project.

> **Note:** `.env` is bundled into the app binary as an asset. It keeps secrets
> out of git, but it is not a secure vault — for production, proxy API keys
> through your own backend.

---

## Firebase & Google Sign-In setup

The app identity is already set:

- Android package: **`com.medai.cancer_cells_app`**
- iOS bundle ID: **`com.medai.cancerCellsApp`**

Steps (do these once you have the client IDs and SHA-1):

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
5. **Copy the values into `.env`** (see the table above). The Android/iOS
   `apiKey`, `appId`, `messagingSenderId`, `projectId`, `storageBucket` and
   `authDomain` come from the Firebase project settings / `google-services.json`.
6. **Google OAuth client IDs**: Google Cloud Console → APIs & Services →
   Credentials. Firebase creates the clients automatically:
   - copy the **Web client** ID (`Web client (auto created by Google Service)`)
     into `GOOGLE_SERVER_CLIENT_ID` — this is required so Google Sign-In
     returns an ID token on Android;
   - copy the **Android client** ID into `GOOGLE_ANDROID_CLIENT_ID` (optional);
   - for iOS, copy the **iOS client** ID into `GOOGLE_IOS_CLIENT_ID` and set
     `GIDClientID` + the reversed client ID URL scheme in
     `ios/Runner/Info.plist` (replace the `REPLACE_ME_…` placeholders).
7. **Rebuild** (`flutter run`). The sign-in screen now shows *Continue with
   Google* and the email/password form.

Email/password sign-in also works without the Google client ID, as long as the
Firebase options are filled in and Email/Password is enabled.

### Offline mode

When Firebase options or the OAuth client ID are empty — or on desktop
platforms — the app offers **Continue offline**. Reports are stored on the
device under the `local` owner and are not synced.

---

## NVIDIA VLM analysis

`lib/services/vlm_service.dart` sends a standard OpenAI-compatible vision
request:

```http
POST {NVIDIA_API_BASE_URL}/chat/completions
Authorization: Bearer <NVIDIA_API_KEY>
Content-Type: application/json

{
  "model": "nvidia/nemotron-3-nano-omni-30b-a3b-reasoning",
  "messages": [
    { "role": "system", "content": "…medical imaging assistant…" },
    { "role": "user", "content": [
      { "type": "text", "text": "…return strict JSON…" },
      { "type": "image_url", "image_url": { "url": "data:image/jpeg;base64,…" } }
    ]}
  ],
  "temperature": 0.1, "top_p": 0.9, "max_tokens": 700, "stream": false
}
```

- The image is resized to at most 1024 px on the longest side and JPEG-encoded
  before upload (in a background isolate).
- The prompt asks for JSON
  `{has_tumor, label, confidence, summary, findings}`; the parser also handles
  JSON wrapped in markdown/prose and plain-text answers (keyword + percentage
  fallback).
- Common HTTP failures (401/403 bad key, 404 model/URL, 429 rate limit, 5xx)
  are mapped to clear, actionable messages.
- The base URL may be given as `…/v1` or the full `…/v1/chat/completions` URL.
- Model, base URL and API key can be changed in **Profile → NVIDIA VLM API**
  without rebuilding.

---

## Project structure

```
cancer_cells_app/
├── .env / .env.example            # runtime config (git-ignored .env)
├── assets/fonts/                  # Roboto TTFs used in the PDF report
├── lib/
│   ├── main.dart                  # loads .env, builds services, runApp
│   ├── app.dart                   # MaterialApp + AuthGate (splash/auth/home)
│   ├── app_scope.dart             # InheritedWidget with the app services
│   ├── firebase_options.dart      # FirebaseOptions built from AppConfig
│   ├── config/
│   │   ├── app_config.dart        # reads .env values + defaults
│   │   └── app_theme.dart         # palette & Material 3 theme
│   ├── models/
│   │   ├── prediction_result.dart # VLM outcome
│   │   └── scan_report.dart       # saved report + JSON (de)serialisation
│   ├── services/
│   │   ├── auth_service.dart      # Firebase Auth (Google + email/password)
│   │   ├── vlm_service.dart       # NVIDIA VLM client + response parser
│   │   ├── image_processor.dart   # VLM image prep + 6 variant generators
│   │   ├── report_store.dart      # local history (prefs + image files)
│   │   ├── settings_store.dart    # persisted NVIDIA settings
│   │   └── pdf_report_service.dart# PDF report + system print/save
│   ├── screens/
│   │   ├── auth_screen.dart       # sign in / register / offline card
│   │   ├── home_screen.dart       # Scan · Reports · Profile shell
│   │   ├── scan_screen.dart       # pick → analyze → result + gallery
│   │   ├── reports_screen.dart    # history list
│   │   ├── report_detail_screen.dart
│   │   └── profile_screen.dart    # account, NVIDIA settings, setup status
│   ├── widgets/                   # brand, outcome card, gallery, banners
│   └── utils/formatters.dart
├── test/                          # 31 unit/widget tests (see below)
├── android/ ios/ windows/         # platform projects
└── pubspec.yaml
```

### How a scan flows

1. **Scan tab** → *Gallery* / *Camera* picks an image (`image_picker`); its
   dimensions are read in an isolate.
2. *Analyze scan* → `VlmService.analyzeImage` (image prep in isolate → HTTPS
   call to NVIDIA) runs in parallel with `generateVariants` (isolate, 6 views).
3. The outcome card shows the label, confidence meter, summary and expandable
   findings; the gallery shows the processed views (tap to zoom).
4. The report (original image copy + result) is saved to local history under
   the signed-in user (or `local` in offline mode).
5. **Print / Save PDF** renders a clinical report (result, metadata, findings,
   six processed views, disclaimer) and opens the system print/save dialog.
6. **Reports tab** lists saved examinations with thumbnails; open one to see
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
| `test/vlm_parser_test.dart` | JSON / fenced / prose / plain-text response parsing, errors |
| `test/vlm_service_test.dart` | Request format + auth header, base-URL normalization, 401 mapping, missing key, bad image (mocked HTTP) |
| `test/image_processor_test.dart` | Dimensions, VLM image prep, all six variants, Canny/contours sanity |
| `test/models_test.dart` | JSON round-trips for results and reports |
| `test/pdf_report_test.dart` | PDF generation for positive/negative reports (with Roboto) |
| `test/scan_flow_test.dart` | Full UI flow: pick → analyze (mocked VLM) → variants → saved report |
| `test/widget_test.dart` | Offline auth screen + *Continue offline* |
| `test/app_config_test.dart` | `.env` / `.env.example` loading, defaults, Firebase/OAuth detection |

---

## Disclaimer

Automated outputs support clinical review and are not a sole basis for
diagnosis. Authorized personnel only.

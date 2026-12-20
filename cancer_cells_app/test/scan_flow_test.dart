import 'dart:io';
import 'dart:typed_data';

import 'package:cancer_cells_app/app_scope.dart';
import 'package:cancer_cells_app/config/app_theme.dart';
import 'package:cancer_cells_app/models/prediction_result.dart';
import 'package:cancer_cells_app/screens/home_screen.dart';
import 'package:cancer_cells_app/services/auth_service.dart';
import 'package:cancer_cells_app/services/chat_controller.dart';
import 'package:cancer_cells_app/services/report_store.dart';
import 'package:cancer_cells_app/services/tumor_classifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeImagePicker extends ImagePickerPlatform {
  _FakeImagePicker(this.bytes);

  final Uint8List bytes;

  @override
  bool supportsImageSource(ImageSource source) => source == ImageSource.gallery;

  @override
  Future<XFile?> getImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
  }) async {
    // On native, XFile.name is derived from path; bytes are served from memory.
    return XFile.fromData(bytes, path: 'scan.png', mimeType: 'image/png');
  }
}

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.documentsPath);

  final String documentsPath;

  @override
  Future<String?> getApplicationDocumentsPath() async => documentsPath;
}

class _FakeClassifier implements TumorClassifier {
  int calls = 0;

  @override
  Future<PredictionResult> classify(Uint8List imageBytes) async {
    calls++;
    return const PredictionResult(
      hasTumor: true,
      label: 'Tumor Present',
      confidence: 91,
      summary: 'Mass detected in the left hemisphere.',
      findings: 'A hyperintense lesion is visible with mild mass effect.',
      model: 'fake-classifier',
      latencyMs: 42,
    );
  }

  @override
  void dispose() {}
}

Uint8List _makePng({int width = 160, int height = 120}) {
  final image = img.Image(width: width, height: height);
  for (int y = 0; y < height; y++) {
    for (int x = 0; x < width; x++) {
      final bright = x > 50 && x < 110 && y > 30 && y < 90;
      image.setPixelRgb(x, y, bright ? 240 : 40, bright ? 235 : 45, 50);
    }
  }
  return img.encodePng(image);
}

Future<void> _waitFor(WidgetTester tester, bool Function() condition) async {
  for (var i = 0; i < 120; i++) {
    await tester.pump();
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }
  final texts = find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data ?? '')
      .where((t) => t.isNotEmpty)
      .toList();
  fail('Timed out waiting for the UI condition. Visible texts: $texts');
}

void main() {
  testWidgets('full scan flow: pick, classify on-device, save report, ask AI',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    // Real file I/O must run outside the widget test's fake-async zone.
    final tempDir = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('medai_scan_test_'),
    ))!;
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    ImagePickerPlatform.instance = _FakeImagePicker(_makePng());

    final auth = AuthService();
    await auth.init();
    auth.continueOffline();

    final reports = ReportStore();
    await reports.load();

    final classifier = _FakeClassifier();
    final chat = ChatController();

    await tester.pumpWidget(
      AppScope(
        auth: auth,
        reports: reports,
        classifier: classifier,
        chat: chat,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();

    // 1. Pick an image from the (fake) gallery.
    await tester.tap(find.text('Gallery'));
    await _waitFor(tester, () => find.text('scan.png').evaluate().isNotEmpty);
    expect(find.textContaining('160 × 120'), findsOneWidget);

    // 2. Analyze: fake on-device classifier + real isolate for the variants.
    await tester.tap(find.text('Analyze scan'));
    await _waitFor(
      tester,
      () =>
          find.text('Tumor Present').evaluate().isNotEmpty &&
          find.text('Processed outputs').evaluate().isNotEmpty,
    );

    // 3. Result card, report reference, and processed gallery are shown.
    expect(classifier.calls, 1);
    expect(find.text('Tumor Present'), findsWidgets);
    expect(find.textContaining('Report CC-'), findsOneWidget);
    expect(find.text('91.0%'), findsOneWidget);
    expect(find.textContaining('Mass detected in the left hemisphere.'),
        findsOneWidget);
    expect(find.text('CLAHE Enhanced'), findsOneWidget);
    expect(find.text('Canny Edges'), findsOneWidget);
    expect(find.text('Contours Detected'), findsOneWidget);
    expect(find.text('Processed outputs'), findsOneWidget);

    // 4. The report was persisted with the image copied to app documents.
    final saved = reports.reportsFor('local');
    expect(saved, hasLength(1));
    expect(saved.first.id, startsWith('CC-'));
    expect(saved.first.filename, 'scan.png');
    expect(saved.first.imageWidth, 160);
    expect(saved.first.imageHeight, 120);
    expect(saved.first.result.hasTumor, isTrue);
    expect(saved.first.result.confidence, 91);
    expect(saved.first.result.model, 'fake-classifier');
    expect(File(saved.first.imagePath).existsSync(), isTrue);

    // 5. "Ask medAI about this scan" opens the Chat tab with scan context.
    await tester.ensureVisible(find.text('Ask medAI about this scan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask medAI about this scan'));
    await tester.pumpAndSettle();
    expect(find.text('SCAN CONTEXT'), findsOneWidget);
    expect(find.textContaining('Here is your scan summary'), findsOneWidget);
    expect(
      find.textContaining('Classification: Tumor Present'),
      findsWidgets,
    );
  });
}

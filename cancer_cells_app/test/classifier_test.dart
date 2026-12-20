import 'dart:io';

import 'package:cancer_cells_app/services/tumor_classifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('on-device TFLite classifier runs on real MRI test images', () async {
    final tumorImage = File(
      '../cancer_cells-master/z_model_training_/test_images/yes/Y1.jpg',
    );
    final normalImage = File(
      '../cancer_cells-master/z_model_training_/test_images/no/1 no.jpeg',
    );
    if (!tumorImage.existsSync() || !normalImage.existsSync()) {
      markTestSkipped('Original dataset test images are not available');
      return;
    }

    final classifier = TfliteTumorClassifier();
    addTearDown(classifier.dispose);

    final tumor = await classifier.classify(tumorImage.readAsBytesSync());
    final normal = await classifier.classify(normalImage.readAsBytesSync());

    // ignore: avoid_print
    print('Tumor test image  -> ${tumor.label} '
        '(${tumor.confidence.toStringAsFixed(1)}%)');
    // ignore: avoid_print
    print('Normal test image -> ${normal.label} '
        '(${normal.confidence.toStringAsFixed(1)}%)');

    expect(tumor.hasTumor, isTrue);
    expect(tumor.label, 'Tumor Present');
    expect(normal.hasTumor, isFalse);
    expect(normal.label, 'No Tumor');
    expect(tumor.model, contains('on-device'));
    expect(tumor.confidence, inInclusiveRange(0, 100));
  });
}

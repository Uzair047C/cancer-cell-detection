import 'dart:typed_data';

import 'package:cancer_cells_app/models/prediction_result.dart';
import 'package:cancer_cells_app/models/scan_report.dart';
import 'package:cancer_cells_app/services/image_processor.dart';
import 'package:cancer_cells_app/services/pdf_report_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Uint8List _makeTestImage() {
  final image = img.Image(width: 120, height: 90);
  for (int y = 0; y < 90; y++) {
    for (int x = 0; x < 120; x++) {
      final bright = (x - 60) * (x - 60) + (y - 45) * (y - 45) < 400;
      image.setPixelRgb(x, y, bright ? 240 : 50, bright ? 235 : 55, 60);
    }
  }
  return img.encodePng(image);
}

ScanReport _report({required bool hasTumor, String findings = ''}) {
  return ScanReport(
    id: 'CC-20261220-120000',
    ownerId: 'local',
    filename: 'brain_scan.jpg',
    createdAt: DateTime(2026, 12, 20, 12),
    imagePath: '',
    fileSizeBytes: 12345,
    imageWidth: 120,
    imageHeight: 90,
    result: PredictionResult(
      hasTumor: hasTumor,
      label: hasTumor ? 'Tumor Present' : 'No Tumor',
      confidence: 88.5,
      summary: hasTumor
          ? 'Abnormal tissue density identified.'
          : 'No significant abnormality detected.',
      findings: findings.isEmpty
          ? 'The scan shows the expected structures with no further remarks.'
          : findings,
      model: 'meta/llama-3.2-11b-vision-instruct',
      latencyMs: 2500,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('builds a valid PDF for a tumor-positive report with variants', () async {
    final variants = generateVariants(_makeTestImage(), maxDimension: 96);
    final bytes = await PdfReportService.buildPdf(
      report: _report(hasTumor: true),
      variants: variants,
    );

    expect(bytes.length, greaterThan(2000));
    // PDF files start with the %PDF- header.
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('builds a valid PDF for a negative report with long findings', () async {
    final variants = generateVariants(_makeTestImage(), maxDimension: 96);
    final bytes = await PdfReportService.buildPdf(
      report: _report(
        hasTumor: false,
        findings: List.filled(30, 'Detailed observation sentence.').join(' '),
      ),
      variants: variants,
    );

    expect(bytes.length, greaterThan(2000));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}

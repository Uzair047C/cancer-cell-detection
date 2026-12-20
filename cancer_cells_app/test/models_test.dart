import 'package:cancer_cells_app/models/prediction_result.dart';
import 'package:cancer_cells_app/models/scan_report.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PredictionResult survives a JSON round trip', () {
    const original = PredictionResult(
      hasTumor: true,
      label: 'Tumor Present',
      confidence: 91.5,
      summary: 'Mass detected.',
      findings: 'A large lesion is visible.',
      model: 'meta/llama-3.2-11b-vision-instruct',
      latencyMs: 2450,
    );

    final copy = PredictionResult.fromJson(original.toJson());
    expect(copy.hasTumor, original.hasTumor);
    expect(copy.label, original.label);
    expect(copy.confidence, original.confidence);
    expect(copy.summary, original.summary);
    expect(copy.findings, original.findings);
    expect(copy.model, original.model);
    expect(copy.latencyMs, original.latencyMs);
  });

  test('ScanReport survives a JSON round trip', () {
    final createdAt = DateTime(2026, 12, 19, 17, 30, 45);
    final report = ScanReport(
      id: 'CC-20261219-173045',
      ownerId: 'user-123',
      filename: 'scan.jpg',
      createdAt: createdAt,
      imagePath: '/docs/reports/CC-20261219-173045.jpg',
      fileSizeBytes: 123456,
      imageWidth: 512,
      imageHeight: 512,
      result: const PredictionResult(
        hasTumor: false,
        label: 'No Tumor',
        confidence: 97.2,
        summary: 'No abnormality detected.',
        findings: 'Normal brain MRI.',
        model: 'test/model',
        latencyMs: 1200,
      ),
    );

    final copy = ScanReport.fromJson(report.toJson());
    expect(copy.id, report.id);
    expect(copy.ownerId, report.ownerId);
    expect(copy.filename, report.filename);
    expect(copy.createdAt, createdAt);
    expect(copy.imagePath, report.imagePath);
    expect(copy.fileSizeBytes, report.fileSizeBytes);
    expect(copy.imageWidth, report.imageWidth);
    expect(copy.imageHeight, report.imageHeight);
    expect(copy.result.label, 'No Tumor');
    expect(copy.result.confidence, 97.2);
  });

  test('ScanReport.fromJson tolerates missing optional fields', () {
    final report = ScanReport.fromJson({
      'id': 'CC-1',
      'filename': 'x.png',
      'result': {'label': 'No Tumor'},
    });
    expect(report.ownerId, 'local');
    expect(report.imagePath, '');
    expect(report.result.hasTumor, isFalse);
  });
}

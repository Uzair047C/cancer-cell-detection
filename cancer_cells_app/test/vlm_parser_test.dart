import 'package:cancer_cells_app/services/vlm_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseVlmContent', () {
    test('parses a strict JSON response with a tumor finding', () {
      final result = parseVlmContent(
        '{"has_tumor": true, "label": "Tumor Present", "confidence": 87, '
        '"summary": "A mass is visible in the left frontal lobe.", '
        '"findings": "There is a hyperintense lesion with mild edema."}',
        model: 'test/model',
        latencyMs: 1234,
      );

      expect(result.hasTumor, isTrue);
      expect(result.label, 'Tumor Present');
      expect(result.confidence, 87);
      expect(result.summary, 'A mass is visible in the left frontal lobe.');
      expect(
        result.findings,
        'There is a hyperintense lesion with mild edema.',
      );
      expect(result.model, 'test/model');
      expect(result.latencyMs, 1234);
    });

    test('parses JSON wrapped in markdown fences and prose', () {
      final result = parseVlmContent(
        'Here is my analysis:\n'
        '```json\n'
        '{"has_tumor": false, "label": "No Tumor", "confidence": "94%", '
        '"summary": "No mass detected.", "findings": "Normal brain MRI."}\n'
        '```',
        model: 'test/model',
        latencyMs: 10,
      );

      expect(result.hasTumor, isFalse);
      expect(result.label, 'No Tumor');
      expect(result.confidence, 94);
      expect(result.summary, 'No mass detected.');
    });

    test('treats fractional confidence as a percentage', () {
      final result = parseVlmContent(
        '{"has_tumor": true, "confidence": 0.82, "summary": "Mass seen."}',
        model: 'test/model',
        latencyMs: 10,
      );

      expect(result.hasTumor, isTrue);
      expect(result.confidence, closeTo(82, 0.001));
      // Missing label is derived from has_tumor.
      expect(result.label, 'Tumor Present');
      // Missing summary falls back to the default one-liner.
      expect(result.summary, isNotEmpty);
    });

    test('falls back to keyword detection for plain text answers', () {
      final result = parseVlmContent(
        'No tumor is visible in this scan. The brain parenchyma appears '
        'normal with 92% confidence.',
        model: 'test/model',
        latencyMs: 10,
      );

      expect(result.hasTumor, isFalse);
      expect(result.label, 'No Tumor');
      expect(result.confidence, 92);
      expect(result.summary, startsWith('No tumor is visible'));
    });

    test('detects a positive plain text answer', () {
      final result = parseVlmContent(
        'A tumor is present in the right hemisphere, with 78% confidence.',
        model: 'test/model',
        latencyMs: 10,
      );

      expect(result.hasTumor, isTrue);
      expect(result.confidence, 78);
    });

    test('derives has_tumor from the label when the boolean is missing', () {
      final result = parseVlmContent(
        '{"label": "No Tumor", "confidence": 99}',
        model: 'test/model',
        latencyMs: 10,
      );

      expect(result.hasTumor, isFalse);
      expect(result.confidence, 99);
    });

    test('throws VlmException when the answer cannot be interpreted', () {
      expect(
        () => parseVlmContent(
          'I am unable to help with that request.',
          model: 'test/model',
          latencyMs: 10,
        ),
        throwsA(isA<VlmException>()),
      );
    });
  });
}

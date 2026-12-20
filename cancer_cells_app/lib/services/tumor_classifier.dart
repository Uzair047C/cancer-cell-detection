import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_litert/flutter_litert.dart';

import '../config/app_config.dart';
import '../models/prediction_result.dart';
import '../utils/formatters.dart';
import 'image_processor.dart';

/// Runs the brain-tumor classifier on an image and returns a [PredictionResult].
///
/// Implemented by [TfliteTumorClassifier] (bundled Keras→TFLite model via
/// LiteRT) and by fakes in tests.
abstract class TumorClassifier {
  Future<PredictionResult> classify(Uint8List imageBytes);

  void dispose() {}
}

/// On-device inference with `assets/models/brain_tumor_classifier.tflite`.
///
/// Mirrors the original Python pipeline:
///   RGB → resize 128×128 → /255 → CNN → sigmoid probability → > 0.5 means
///   "Tumor Present" (else "No Tumor").
class TfliteTumorClassifier implements TumorClassifier {
  Interpreter? _interpreter;

  Future<Interpreter> _ensureLoaded() async {
    final existing = _interpreter;
    if (existing != null) return existing;

    final interpreter = await Interpreter.fromAsset(
      AppConfig.modelAsset,
      options: InterpreterOptions()..threads = 2,
    );

    final inputShape = interpreter.getInputTensor(0).shape;
    if (inputShape.length != 4 ||
        inputShape[1] != AppConfig.modelInputSize ||
        inputShape[2] != AppConfig.modelInputSize ||
        inputShape[3] != 3) {
      interpreter.close();
      throw StateError('Unexpected model input shape: $inputShape');
    }

    _interpreter = interpreter;
    return interpreter;
  }

  @override
  Future<PredictionResult> classify(Uint8List imageBytes) async {
    final stopwatch = Stopwatch()..start();

    // Decoding/resizing runs in a background isolate; the model itself is
    // small (~15 MB) and infers in well under a second.
    final Float32List input = await compute(preprocessForModel, imageBytes);

    final interpreter = await _ensureLoaded();
    final output = Float32List(1);
    interpreter.run(input, output);

    final probability = output[0].clamp(0.0, 1.0);
    final hasTumor = probability > 0.5;
    // Confidence in the predicted class (0–100).
    final confidence = (hasTumor ? probability : 1.0 - probability) * 100.0;
    final tumorPercent = (probability * 100).toStringAsFixed(1);
    final latencyMs = stopwatch.elapsedMilliseconds;

    return PredictionResult(
      hasTumor: hasTumor,
      label: hasTumor ? 'Tumor Present' : 'No Tumor',
      confidence: confidence,
      summary: outcomeOneLiner(hasTumor),
      findings: hasTumor
          ? 'The on-device CNN classifier estimated a tumor probability of '
              '$tumorPercent%. Abnormal tissue density was identified; '
              'clinical correlation and further evaluation are recommended.'
          : 'The on-device CNN classifier estimated a tumor probability of '
              '$tumorPercent%. No significant abnormality was detected by the '
              'model; routine follow-up as per institutional protocol.',
      model: AppConfig.modelDisplayName,
      latencyMs: latencyMs,
    );
  }

  @override
  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}

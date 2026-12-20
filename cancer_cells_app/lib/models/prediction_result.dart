/// Outcome of one NVIDIA VLM analysis of a scan.
class PredictionResult {
  const PredictionResult({
    required this.hasTumor,
    required this.label,
    required this.confidence,
    required this.summary,
    required this.findings,
    required this.model,
    required this.latencyMs,
  });

  /// Whether the VLM classified the scan as showing a tumor.
  final bool hasTumor;

  /// Human-readable classification: `Tumor Present` or `No Tumor`.
  final String label;

  /// Confidence in the classification, 0–100 (%).
  final double confidence;

  /// One-line summary shown on the outcome card.
  final String summary;

  /// Longer explanation returned by the model.
  final String findings;

  /// Model identifier used for this analysis.
  final String model;

  /// Round-trip time of the API call in milliseconds.
  final int latencyMs;

  Map<String, dynamic> toJson() => {
        'hasTumor': hasTumor,
        'label': label,
        'confidence': confidence,
        'summary': summary,
        'findings': findings,
        'model': model,
        'latencyMs': latencyMs,
      };

  factory PredictionResult.fromJson(Map<String, dynamic> json) =>
      PredictionResult(
        hasTumor: json['hasTumor'] as bool? ?? false,
        label: json['label'] as String? ?? 'No Tumor',
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
        summary: json['summary'] as String? ?? '',
        findings: json['findings'] as String? ?? '',
        model: json['model'] as String? ?? '',
        latencyMs: (json['latencyMs'] as num?)?.toInt() ?? 0,
      );

  /// Reconstructs a result that was saved before richer fields existed.
  PredictionResult copyWith({
    bool? hasTumor,
    String? label,
    double? confidence,
    String? summary,
    String? findings,
    String? model,
    int? latencyMs,
  }) =>
      PredictionResult(
        hasTumor: hasTumor ?? this.hasTumor,
        label: label ?? this.label,
        confidence: confidence ?? this.confidence,
        summary: summary ?? this.summary,
        findings: findings ?? this.findings,
        model: model ?? this.model,
        latencyMs: latencyMs ?? this.latencyMs,
      );
}

import 'prediction_result.dart';

/// A saved examination: the original image on disk plus the VLM result.
class ScanReport {
  const ScanReport({
    required this.id,
    required this.ownerId,
    required this.filename,
    required this.createdAt,
    required this.imagePath,
    required this.fileSizeBytes,
    required this.imageWidth,
    required this.imageHeight,
    required this.result,
  });

  /// Reference ID shown in the UI and PDF, e.g. `CC-20261219-173045`.
  final String id;

  /// Firebase UID of the user who ran the scan, or `local` in offline mode.
  final String ownerId;

  final String filename;
  final DateTime createdAt;

  /// Absolute path of the copied original image in the app documents folder.
  final String imagePath;

  final int fileSizeBytes;
  final int imageWidth;
  final int imageHeight;
  final PredictionResult result;

  Map<String, dynamic> toJson() => {
        'id': id,
        'ownerId': ownerId,
        'filename': filename,
        'createdAt': createdAt.toIso8601String(),
        'imagePath': imagePath,
        'fileSizeBytes': fileSizeBytes,
        'imageWidth': imageWidth,
        'imageHeight': imageHeight,
        'result': result.toJson(),
      };

  factory ScanReport.fromJson(Map<String, dynamic> json) => ScanReport(
        id: json['id'] as String,
        ownerId: json['ownerId'] as String? ?? 'local',
        filename: json['filename'] as String? ?? 'scan',
        createdAt:
            DateTime.tryParse(json['createdAt'] as String? ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0),
        imagePath: json['imagePath'] as String? ?? '',
        fileSizeBytes: (json['fileSizeBytes'] as num?)?.toInt() ?? 0,
        imageWidth: (json['imageWidth'] as num?)?.toInt() ?? 0,
        imageHeight: (json['imageHeight'] as num?)?.toInt() ?? 0,
        result: PredictionResult.fromJson(
          (json['result'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
      );
}

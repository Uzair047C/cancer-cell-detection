import 'package:intl/intl.dart';

String formatConfidence(double confidence) {
  if (confidence.isNaN) return '—';
  return '${confidence.clamp(0, 100).toStringAsFixed(1)}%';
}

String outcomeOneLiner(bool hasTumor) => hasTumor
    ? 'Abnormal tissue density identified. Clinical correlation and further '
        'evaluation are recommended.'
    : 'No significant abnormality detected. Routine follow-up as per '
        'institutional protocol.';

String timeAgo(DateTime date) {
  final diff = DateTime.now().difference(date);
  if (diff.isNegative || diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${diff.inDays}d ago';
}

final DateFormat _dateTimeFormat = DateFormat('MMM d, y • h:mm a');

String formatDateTime(DateTime date) => _dateTimeFormat.format(date);

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

String formatLatency(int milliseconds) {
  if (milliseconds < 1000) return '$milliseconds ms';
  return '${(milliseconds / 1000).toStringAsFixed(1)} s';
}

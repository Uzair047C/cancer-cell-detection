import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/prediction_result.dart';
import '../models/scan_report.dart';

/// Local history of examinations. Each report keeps a copy of the original
/// image in the app documents folder; metadata lives in shared preferences.
class ReportStore extends ChangeNotifier {
  static const String _prefsKey = 'scan_reports_v1';

  final List<ScanReport> _reports = [];
  bool _loaded = false;

  bool get loaded => _loaded;
  List<ScanReport> get all => List.unmodifiable(_reports);

  List<ScanReport> reportsFor(String ownerId) {
    return _reports.where((r) => r.ownerId == ownerId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      _reports.clear();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) {
              try {
                _reports.add(
                  ScanReport.fromJson(item.cast<String, dynamic>()),
                );
              } catch (_) {
                // Skip malformed entries.
              }
            }
          }
        }
      }
    } catch (_) {
      _reports.clear();
    }
    _loaded = true;
    notifyListeners();
  }

  Future<ScanReport> add({
    required String ownerId,
    required Uint8List originalBytes,
    required String filename,
    required int imageWidth,
    required int imageHeight,
    required PredictionResult result,
  }) async {
    final now = DateTime.now();
    final id = _nextId(now);

    final docs = await getApplicationDocumentsDirectory();
    final reportsDir = Directory(p.join(docs.path, 'reports'));
    await reportsDir.create(recursive: true);
    final imagePath = p.join(reportsDir.path, '$id${_safeExtension(filename)}');
    await File(imagePath).writeAsBytes(originalBytes, flush: true);

    final report = ScanReport(
      id: id,
      ownerId: ownerId,
      filename: filename,
      createdAt: now,
      imagePath: imagePath,
      fileSizeBytes: originalBytes.length,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      result: result,
    );
    _reports.insert(0, report);
    await _persist();
    notifyListeners();
    return report;
  }

  Future<void> delete(ScanReport report) async {
    _reports.removeWhere((r) => r.id == report.id);
    try {
      final file = File(report.imagePath);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Image already gone — nothing else to clean up.
    }
    await _persist();
    notifyListeners();
  }

  String _nextId(DateTime now) {
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}';
    var id = 'CC-$stamp';
    var counter = 2;
    while (_reports.any((r) => r.id == id)) {
      id = 'CC-$stamp-${counter++}';
    }
    return id;
  }

  String _safeExtension(String filename) {
    final ext = p.extension(filename).toLowerCase();
    const allowed = {
      '.jpg',
      '.jpeg',
      '.png',
      '.webp',
      '.bmp',
      '.gif',
      '.tif',
      '.tiff',
    };
    return allowed.contains(ext) ? ext : '.png';
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_reports.map((r) => r.toJson()).toList());
    await prefs.setString(_prefsKey, encoded);
  }
}

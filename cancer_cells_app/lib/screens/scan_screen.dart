import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_scope.dart';
import '../config/app_theme.dart';
import '../models/prediction_result.dart';
import '../models/scan_report.dart';
import '../services/image_processor.dart';
import '../services/pdf_report_service.dart';
import '../utils/formatters.dart';
import '../widgets/error_banner.dart';
import '../widgets/outcome_card.dart';
import '../widgets/variant_gallery.dart';

/// "New Examination" tab: pick an image, run the on-device brain-tumor
/// classifier, show the classification + processed views, and save the report.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, this.onOpenChat});

  /// Switches the home shell to the Chat tab.
  final VoidCallback? onOpenChat;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final ImagePicker _picker = ImagePicker();

  Uint8List? _imageBytes;
  String? _filename;
  ImageDimensions? _dimensions;

  bool _picking = false;
  bool _analyzing = false;
  String _stage = '';
  String? _error;

  PredictionResult? _result;
  List<ProcessedVariant>? _variants;
  ScanReport? _savedReport;

  bool get _cameraSupported {
    try {
      return _picker.supportsImageSource(ImageSource.camera);
    } catch (_) {
      return false;
    }
  }

  Future<void> _pick(ImageSource source) async {
    if (_analyzing || _picking) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      ImageDimensions dimensions;
      try {
        dimensions = await compute(readImageDimensions, bytes);
      } on FormatException catch (e) {
        if (mounted) setState(() => _error = e.message);
        return;
      }
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _filename = picked.name;
        _dimensions = dimensions;
        _result = null;
        _variants = null;
        _savedReport = null;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not open the selected image: $e');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _reset() {
    if (_analyzing) return;
    setState(() {
      _imageBytes = null;
      _filename = null;
      _dimensions = null;
      _result = null;
      _variants = null;
      _savedReport = null;
      _error = null;
      _stage = '';
    });
  }

  Future<void> _analyze() async {
    final bytes = _imageBytes;
    if (bytes == null || _analyzing) return;

    final scope = AppScope.of(context);
    final classifier = scope.classifier;
    final auth = scope.auth;

    setState(() {
      _analyzing = true;
      _error = null;
      _result = null;
      _variants = null;
      _savedReport = null;
      _stage = 'Running on-device model…';
    });

    // Processed views are generated on-device while the model runs.
    final variantsFuture = compute(generateVariants, bytes);

    try {
      final PredictionResult result = await classifier.classify(bytes);

      setState(() => _stage = 'Finishing up…');

      List<ProcessedVariant> variants;
      try {
        variants = await variantsFuture;
      } catch (_) {
        variants = const <ProcessedVariant>[];
      }

      ScanReport? saved;
      String? saveWarning;
      try {
        saved = await scope.reports.add(
          ownerId: auth.ownerId,
          originalBytes: bytes,
          filename: _filename ?? 'scan',
          imageWidth: _dimensions?.width ?? 0,
          imageHeight: _dimensions?.height ?? 0,
          result: result,
        );
      } catch (e) {
        saveWarning = 'Analysis finished, but saving the report failed: $e';
      }

      if (!mounted) return;
      setState(() {
        _result = result;
        _variants = variants;
        _savedReport = saved;
        _error = saveWarning;
        _analyzing = false;
        _stage = '';
      });
    } catch (e) {
      variantsFuture.ignore();
      if (!mounted) return;
      setState(() {
        _error = e is FormatException
            ? e.message
            : 'Analysis failed: $e';
        _analyzing = false;
        _stage = '';
      });
    }
  }

  Future<void> _printPdf() async {
    final result = _result;
    final variants = _variants;
    if (result == null || variants == null || variants.isEmpty) return;

    final scope = AppScope.of(context);
    final report = _savedReport ??
        ScanReport(
          id: 'PREVIEW',
          ownerId: scope.auth.ownerId,
          filename: _filename ?? 'scan',
          createdAt: DateTime.now(),
          imagePath: '',
          fileSizeBytes: _imageBytes?.length ?? 0,
          imageWidth: _dimensions?.width ?? 0,
          imageHeight: _dimensions?.height ?? 0,
          result: result,
        );
    try {
      await PdfReportService.printOrSave(
        report: report,
        variants: variants,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create PDF: $e')),
        );
      }
    }
  }

  void _askAiAboutScan() {
    final result = _result;
    if (result == null) return;
    final scope = AppScope.of(context);
    final contextLine = 'File: ${_filename ?? 'scan'}, '
        'Classification: ${result.label}, '
        'Confidence: ${formatConfidence(result.confidence)}, '
        'Model: ${result.model}, '
        'Findings: ${result.findings}';
    scope.chat.setContext(contextLine);
    unawaited(
      scope.chat.send(
        'My scan was classified as "${result.label}" with '
        '${formatConfidence(result.confidence)} confidence. Can you explain '
        'what this means and what I should know?',
      ),
    );
    widget.onOpenChat?.call();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _buildIntakeCard(),
        if (_error != null) ...[
          const SizedBox(height: 12),
          ErrorBanner(_error!),
        ],
        if (_analyzing) ...[
          const SizedBox(height: 12),
          _buildAnalyzingCard(),
        ],
        if (_result != null) ...[
          const SizedBox(height: 12),
          _buildReportCard(),
        ],
        if (_variants != null && _variants!.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildVariantsCard(),
        ],
      ],
    );
  }

  Widget _buildIntakeCard() {
    final hasImage = _imageBytes != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'New Examination',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Choose a brain MRI image (JPEG, PNG, TIFF or WebP). The scan '
              'is analyzed on-device by the bundled brain-tumor classifier.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: !hasImage
                  ? Column(
                      children: [
                        Icon(
                          Icons.image_search_rounded,
                          size: 42,
                          color: AppColors.teal.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'No image selected yet',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Pick a scan from your gallery or take a photo.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            height: 230,
                            color: AppColors.imageBackdrop,
                            child: Image.memory(
                              _imageBytes!,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _filename ?? 'image',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${formatFileSize(_imageBytes!.length)}'
                                    '${_dimensions != null ? ' · ${_dimensions!.width} × ${_dimensions!.height} px' : ''}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Clear image',
                              onPressed: _analyzing ? null : _reset,
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _picking || _analyzing
                        ? null
                        : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 20),
                    label: const Text('Gallery'),
                  ),
                ),
                if (_cameraSupported) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _picking || _analyzing
                          ? null
                          : () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 20),
                      label: const Text('Camera'),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: !hasImage || _analyzing ? null : _analyze,
                icon: _analyzing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, size: 20),
                label: Text(_analyzing ? 'Analyzing…' : 'Analyze scan'),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Results are generated on-device by the brain-tumor classifier '
              'and saved to My Reports. This is not a medical diagnosis.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnalyzingCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.6),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _stage.isEmpty ? 'Analyzing…' : _stage,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'On-device inference usually takes a few seconds.',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportCard() {
    final result = _result!;
    final saved = _savedReport;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Report',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    color: AppColors.ink,
                  ),
                ),
                const Spacer(),
                if (saved != null)
                  const StatusPill(
                    label: 'Saved',
                    color: AppColors.teal,
                    background: AppColors.routineBg,
                    icon: Icons.check_circle_outline_rounded,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              saved != null
                  ? 'Report ${saved.id} saved to My Reports.'
                  : 'Analysis complete. The report could not be saved locally.',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            OutcomeCard(result: result),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed:
                    _variants == null || _variants!.isEmpty ? null : _printPdf,
                icon: const Icon(Icons.print_outlined, size: 20),
                label: const Text('Print / Save PDF'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _askAiAboutScan,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
                label: const Text('Ask medAI about this scan'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
                label: const Text('New scan'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVariantsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Processed outputs',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${_variants!.length} renders generated on-device — tap any '
              'image to open it full size.',
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: AppColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            VariantGallery(variants: _variants!),
          ],
        ),
      ),
    );
  }
}

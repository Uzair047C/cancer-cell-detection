import 'dart:io';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../config/app_theme.dart';
import '../models/scan_report.dart';
import '../services/image_processor.dart';
import '../services/pdf_report_service.dart';
import '../utils/formatters.dart';
import '../widgets/outcome_card.dart';
import '../widgets/variant_gallery.dart';

/// Detail view for a saved report: result, metadata, processed views, PDF.
class ReportDetailScreen extends StatefulWidget {
  const ReportDetailScreen({super.key, required this.report});

  final ScanReport report;

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  bool _loadingVariants = true;
  List<ProcessedVariant> _variants = const [];
  String? _variantsError;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _loadVariants();
  }

  Future<void> _loadVariants() async {
    try {
      final file = File(widget.report.imagePath);
      if (!await file.exists()) {
        if (!mounted) return;
        setState(() {
          _loadingVariants = false;
          _variantsError = 'The original image file is no longer available.';
        });
        return;
      }
      final bytes = await file.readAsBytes();
      final variants = await compute(generateVariants, bytes);
      if (!mounted) return;
      setState(() {
        _variants = variants;
        _loadingVariants = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingVariants = false;
        _variantsError = 'Could not generate processed views: $e';
      });
    }
  }

  Future<void> _printPdf() async {
    if (_printing || _variants.isEmpty) return;
    setState(() => _printing = true);
    try {
      await PdfReportService.printOrSave(
        report: widget.report,
        variants: _variants,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  Future<void> _deleteReport() async {
    final scope = AppScope.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete report?'),
        content: Text(
          '${widget.report.id} (${widget.report.filename}) and its saved '
          'image will be removed from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.finding),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await scope.reports.delete(widget.report);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Report ${report.id}',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _buildImageCard(report),
          const SizedBox(height: 12),
          OutcomeCard(result: report.result),
          const SizedBox(height: 12),
          _buildMetaCard(report),
          const SizedBox(height: 12),
          _buildVariantsCard(),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  _printing || _variants.isEmpty ? null : _printPdf,
              icon: _printing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print_outlined, size: 20),
              label: Text(_printing ? 'Preparing PDF…' : 'Print / Save PDF'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _deleteReport,
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 20,
                color: AppColors.finding,
              ),
              label: const Text(
                'Delete report',
                style: TextStyle(color: AppColors.finding),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageCard(ScanReport report) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        height: 240,
        color: AppColors.imageBackdrop,
        child: Image.file(
          File(report.imagePath),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.broken_image_outlined, color: Colors.white54, size: 36),
                SizedBox(height: 8),
                Text(
                  'Image not available',
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetaCard(ScanReport report) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Report details',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 12),
            _InfoRow(label: 'Report ID', value: report.id, mono: true),
            _InfoRow(label: 'File', value: report.filename),
            _InfoRow(
              label: 'File size',
              value: formatFileSize(report.fileSizeBytes),
            ),
            _InfoRow(
              label: 'Dimensions',
              value: report.imageWidth > 0 && report.imageHeight > 0
                  ? '${report.imageWidth} × ${report.imageHeight} px'
                  : '—',
            ),
            _InfoRow(
              label: 'Submitted',
              value: formatDateTime(report.createdAt),
            ),
            _InfoRow(label: 'Model', value: report.result.model),
            _InfoRow(
              label: 'Response time',
              value: formatLatency(report.result.latencyMs),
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
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            if (_loadingVariants)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Row(
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    ),
                    SizedBox(width: 12),
                    Text(
                      'Generating processed views…',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              )
            else if (_variantsError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _variantsError!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.muted,
                    height: 1.4,
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 4),
              Text(
                '${_variants.length} renders — tap any image to open it full size.',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              VariantGallery(variants: _variants),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.ink,
                fontWeight: FontWeight.w500,
                fontFamily: mono ? 'monospace' : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

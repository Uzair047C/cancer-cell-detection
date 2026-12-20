import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/scan_report.dart';
import 'image_processor.dart';

/// Builds the clinical report PDF and hands it to the system print / save
/// sheet (the Flutter equivalent of the web app's "Download PDF").
class PdfReportService {
  static final DateFormat _dateFormat = DateFormat('MMM d, y • h:mm a');
  static Future<pw.ThemeData>? _themeFuture;

  /// Roboto supports the full Unicode set used in reports (•, —, ×, …).
  /// Falls back to the built-in PDF fonts if the asset cannot be loaded.
  static Future<pw.ThemeData> _loadTheme() async {
    try {
      return await (_themeFuture ??= _buildTheme());
    } catch (_) {
      return pw.ThemeData.withFont();
    }
  }

  static Future<pw.ThemeData> _buildTheme() async {
    final base = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );
    return pw.ThemeData.withFont(base: base, bold: bold);
  }

  static Future<Uint8List> buildPdf({
    required ScanReport report,
    required List<ProcessedVariant> variants,
  }) async {
    final doc = pw.Document(
      title: 'medAI Report ${report.id}',
      author: 'medAI',
      theme: await _loadTheme(),
    );

    final isFinding = report.result.hasTumor;
    final accent = PdfColor.fromHex(isFinding ? '#8F604F' : '#4F726E');
    final accentBg = PdfColor.fromHex(isFinding ? '#F6EBE8' : '#EAF2EE');
    final ink = PdfColor.fromHex('#2A3236');
    final muted = PdfColor.fromHex('#5F6670');
    final border = PdfColor.fromHex('#E5E0D8');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Text(
                'med',
                style: pw.TextStyle(
                  fontSize: 28,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                ),
              ),
              pw.Text(
                'AI',
                style: pw.TextStyle(
                  fontSize: 28,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#4F726E'),
                ),
              ),
              pw.Spacer(),
              pw.Text(
                'Clinical Imaging Report',
                style: pw.TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Divider(color: border),
          pw.SizedBox(height: 6),
          pw.Wrap(
            spacing: 18,
            runSpacing: 4,
            children: [
              _meta('File', report.filename, ink, muted),
              _meta('Report ID', report.id, ink, muted),
              _meta('Generated', _dateFormat.format(report.createdAt), ink, muted),
              _meta('Model', report.result.model, ink, muted),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: accentBg,
              // Non-uniform borders cannot be combined with a borderRadius
              // in the pdf package, so this box keeps square corners.
              border: pw.Border(left: pw.BorderSide(color: accent, width: 4)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'CLASSIFICATION',
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 1.2,
                    color: muted,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  report.result.label,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                    color: ink,
                  ),
                ),
                if (report.result.summary.isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    report.result.summary,
                    style: pw.TextStyle(fontSize: 10, color: muted),
                  ),
                ],
                pw.SizedBox(height: 6),
                pw.Text(
                  'Model confidence: '
                  '${report.result.confidence.toStringAsFixed(1)}%',
                  style: pw.TextStyle(fontSize: 10, color: muted),
                ),
                if (report.result.findings.isNotEmpty) ...[
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'Detailed findings',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: ink,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    report.result.findings,
                    style: pw.TextStyle(
                      fontSize: 9,
                      color: ink,
                      lineSpacing: 2,
                    ),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            'PROCESSED OUTPUTS (${variants.length})',
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              letterSpacing: 1.1,
              color: muted,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.GridView(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.78,
            children: variants
                .map(
                  (variant) => pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Expanded(
                        child: pw.Container(
                          decoration: pw.BoxDecoration(
                            color: PdfColor.fromHex('#1A1F22'),
                            borderRadius: pw.BorderRadius.circular(4),
                          ),
                          child: pw.Image(
                            pw.MemoryImage(variant.bytes),
                            fit: pw.BoxFit.contain,
                          ),
                        ),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        variant.label,
                        style: pw.TextStyle(
                          fontSize: 8,
                          fontWeight: pw.FontWeight.bold,
                          color: ink,
                        ),
                      ),
                    ],
                  ),
                )
                .toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Divider(color: border),
          pw.SizedBox(height: 4),
          pw.Text(
            'Automated outputs support clinical review and are not a sole '
            'basis for diagnosis. Authorized personnel only.',
            style: pw.TextStyle(fontSize: 8, color: PdfColor.fromHex('#888888')),
          ),
        ],
      ),
    );

    return doc.save();
  }

  /// Opens the system print dialog (on Android this also allows "Save as PDF").
  static Future<void> printOrSave({
    required ScanReport report,
    required List<ProcessedVariant> variants,
  }) async {
    final bytes = await buildPdf(report: report, variants: variants);
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'medAI_Report_${report.id}.pdf',
    );
  }

  static pw.Widget _meta(
    String label,
    String value,
    PdfColor ink,
    PdfColor muted,
  ) {
    return pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(
            text: '$label: ',
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
          pw.TextSpan(
            text: value,
            style: pw.TextStyle(fontSize: 9, color: muted),
          ),
        ],
      ),
    );
  }
}

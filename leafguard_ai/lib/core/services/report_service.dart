import 'dart:io';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../../data/models/scan_record.dart';
import '../../data/repositories/disease_library_repository.dart';
import '../config.dart';

class ReportService {
  ReportService._();

  static Future<File> generatePdf({
    required ScanRecord scan,
    DiseaseCondition? condition,
  }) async {
    final regularFontData =
        await rootBundle.load('assets/fonts/Inter-Regular.ttf');
    final boldFontData = await rootBundle.load('assets/fonts/Inter-Bold.ttf');
    final fontRegular = pw.Font.ttf(regularFontData);
    final fontBold = pw.Font.ttf(boldFontData);

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: fontRegular,
        bold: fontBold,
      ),
    );

    final origBytes = await File(scan.originalPath).exists()
        ? await File(scan.originalPath).readAsBytes()
        : null;
    final procBytes = await File(scan.processedPath).exists()
        ? await File(scan.processedPath).readAsBytes()
        : null;

    final formattedDate =
        DateFormat('yyyy-MM-dd HH:mm').format(scan.createdDate);
    final diseaseName = AppConfig.formatDiseaseName(scan.disease);
    final confPct = '${(scan.confidence * 100).toStringAsFixed(1)}%';
    final areaPct = '${scan.affectedPct.toStringAsFixed(1)}%';

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          // Header
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#123B2A'),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'LeafGuard AI — Leaf Analysis Report',
                      style: pw.TextStyle(
                        font: fontBold,
                        fontSize: 16,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Report ID: ${scan.reportId}  •  $formattedDate',
                      style: pw.TextStyle(
                        font: fontRegular,
                        fontSize: 10,
                        color: PdfColor.fromHex('#B8D986'),
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  'OFFLINE AI',
                  style: pw.TextStyle(
                    font: fontBold,
                    fontSize: 10,
                    color: PdfColor.fromHex('#B8D986'),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Images comparison
          if (origBytes != null || procBytes != null)
            pw.Row(
              children: [
                if (origBytes != null)
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Original Leaf Image',
                          style: pw.TextStyle(font: fontBold, fontSize: 11),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Container(
                          height: 170,
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(
                              color: PdfColor.fromHex('#E2EAE2'),
                            ),
                            borderRadius: pw.BorderRadius.circular(6),
                          ),
                          child: pw.Image(
                            pw.MemoryImage(origBytes),
                            fit: pw.BoxFit.contain,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (origBytes != null && procBytes != null)
                  pw.SizedBox(width: 12),
                if (procBytes != null)
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Suspected Affected Regions (Grad-CAM + HSV)',
                          style: pw.TextStyle(font: fontBold, fontSize: 11),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Container(
                          height: 170,
                          decoration: pw.BoxDecoration(
                            border: pw.Border.all(
                              color: PdfColor.fromHex('#E2EAE2'),
                            ),
                            borderRadius: pw.BorderRadius.circular(6),
                          ),
                          child: pw.Image(
                            pw.MemoryImage(procBytes),
                            fit: pw.BoxFit.contain,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          pw.SizedBox(height: 16),

          // Summary Table
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(font: fontBold, fontSize: 10),
            cellStyle: pw.TextStyle(font: fontRegular, fontSize: 10),
            headerDecoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F7F9F4'),
            ),
            headers: const ['Metric', 'Measured Value'],
            data: [
              ['Predicted Condition', diseaseName],
              ['Classification Confidence', confPct],
              ['Estimated Affected Area', areaPct],
              ['Severity Level', scan.severity],
              ['Image Source / Resolution', '${scan.source} (${scan.width}x${scan.height})'],
              ['AI Pipeline', '${scan.modelName} (6-view TTA) + Grad-CAM + HSV'],
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            AppConfig.affectedAreaMethodNote,
            style: pw.TextStyle(
              font: fontRegular,
              fontSize: 9,
              color: PdfColor.fromHex('#55665D'),
            ),
          ),

          if (condition != null) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              'Recommended Actions',
              style: pw.TextStyle(font: fontBold, fontSize: 12),
            ),
            pw.SizedBox(height: 6),
            ...condition.management.map(
              (m) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Bullet(
                  text: m,
                  style: pw.TextStyle(font: fontRegular, fontSize: 10),
                ),
              ),
            ),
          ],

          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#FFF8E7'),
              border: pw.Border.all(color: PdfColor.fromHex('#E5A23C')),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Text(
              AppConfig.disclaimerText,
              style: pw.TextStyle(font: fontRegular, fontSize: 9),
            ),
          ),
        ],
      ),
    );

    final tmpDir = await getTemporaryDirectory();
    final pdfFile = File(p.join(tmpDir.path, '${scan.reportId}.pdf'));
    await pdfFile.writeAsBytes(await doc.save(), flush: true);
    return pdfFile;
  }

  static Future<void> shareScanSummary(ScanRecord scan) async {
    final diseaseName = AppConfig.formatDiseaseName(scan.disease);
    final conf = (scan.confidence * 100).toStringAsFixed(1);
    final area = scan.affectedPct.toStringAsFixed(1);
    final text = 'LeafGuard AI Report (${scan.reportId})\n'
        'Condition: $diseaseName\n'
        'Confidence: $conf%\n'
        'Affected Area: $area% (${scan.severity})\n\n'
        '${AppConfig.disclaimerText}';

    final files = <XFile>[];
    if (await File(scan.processedPath).exists()) {
      files.add(XFile(scan.processedPath));
    }
    if (files.isNotEmpty) {
      await SharePlus.instance.share(
        ShareParams(files: files, text: text, subject: 'LeafGuard AI Report ${scan.reportId}'),
      );
    } else {
      await SharePlus.instance.share(
        ShareParams(text: text, subject: 'LeafGuard AI Report ${scan.reportId}'),
      );
    }
  }

  static Future<void> sharePdf(File pdfFile, String reportId) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(pdfFile.path)],
        subject: 'LeafGuard AI PDF Report $reportId',
      ),
    );
  }
}

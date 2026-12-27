import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/services/report_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../data/models/scan_record.dart';

/// Displays a previously saved scan from SQLite. Never runs the AI model.
class ScanDetailsScreen extends ConsumerStatefulWidget {
  final String scanId;

  const ScanDetailsScreen({super.key, required this.scanId});

  @override
  ConsumerState<ScanDetailsScreen> createState() => _ScanDetailsScreenState();
}

class _ScanDetailsScreenState extends ConsumerState<ScanDetailsScreen> {
  bool _showAnalyzed = true;
  ScanRecord? _scan;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadScan();
  }

  Future<void> _loadScan() async {
    final rec = await ref.read(scanRepositoryProvider).getScanById(widget.scanId);
    if (mounted) {
      setState(() {
        _scan = rec;
        _loading = false;
      });
    }
  }

  Future<void> _exportPdf(ScanRecord scan) async {
    try {
      final cond = ref.read(diseaseLibraryProvider).value?.byId(scan.disease);
      final pdf = await ReportService.generatePdf(scan: scan, condition: cond);
      await ReportService.sharePdf(pdf, scan.reportId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF export failed: $e')),
        );
      }
    }
  }

  Future<void> _deleteScan(ScanRecord scan) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Scan?'),
        content: Text('Delete ${scan.reportId}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await ref.read(scanHistoryProvider.notifier).deleteScan(scan.id);
      if (mounted) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final scan = _scan;
    if (scan == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Scan Details')),
        body: const Center(child: Text('Scan record not found.')),
      );
    }

    final diseaseColor = AppColors.forDisease(scan.disease);
    final severityColor = AppColors.forSeverity(scan.severity);
    final diseaseName = AppConfig.formatDiseaseName(scan.disease);
    final dateStr = DateFormat('yyyy-MM-dd').format(scan.createdDate);
    final timeStr = DateFormat('HH:mm').format(scan.createdDate);
    final cond = ref.watch(diseaseLibraryProvider).value?.byId(scan.disease);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Details'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (val) {
              if (val == 'pdf') _exportPdf(scan);
              if (val == 'share') ReportService.shareScanSummary(scan);
              if (val == 'delete') _deleteScan(scan);
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'pdf', child: Text('Export PDF Report')),
              PopupMenuItem(value: 'share', child: Text('Share Summary')),
              PopupMenuItem(value: 'delete', child: Text('Delete Scan')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Scan Information
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Scan Information',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 10),
                  _InfoRow(label: 'Report ID', value: scan.reportId),
                  const Divider(height: 14),
                  _InfoRow(label: 'Date & Time', value: '$dateStr at $timeStr'),
                  const Divider(height: 14),
                  _InfoRow(
                    label: 'Source',
                    value: '${scan.source} (${scan.width}×${scan.height})',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Image Comparison
            LeafCard(
              child: Column(
                children: [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Original')),
                      ButtonSegment(value: true, label: Text('Analyzed')),
                    ],
                    selected: {_showAnalyzed},
                    onSelectionChanged: (s) =>
                        setState(() => _showAnalyzed = s.first),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 220,
                      width: double.infinity,
                      child: Image.file(
                        File(
                          _showAnalyzed
                              ? scan.processedPath
                              : scan.originalPath,
                        ),
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const Center(
                          child: Icon(Icons.broken_image_outlined, size: 40),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Disease + Confidence
            LeafCard(
              borderColor: diseaseColor.withValues(alpha: 0.45),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        diseaseName,
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      StatusPill(
                        label: '${(scan.confidence * 100).toStringAsFixed(1)}%',
                        color: diseaseColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: scan.confidence.clamp(0.0, 1.0),
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(999),
                    backgroundColor: diseaseColor.withValues(alpha: 0.15),
                    color: diseaseColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Affected Area & Severity
            LeafCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Estimated Affected Area',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${scan.affectedPct.toStringAsFixed(1)}%',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ],
                  ),
                  StatusPill(label: scan.severity, color: severityColor),
                ],
              ),
            ),
            const SizedBox(height: 14),

            if (cond != null) ...[
              LeafCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Recommended Actions',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    ...cond.management.map(
                      (m) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text('•  $m'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Technical Report
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Technical Report',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text(
                    'Model: ${scan.modelName} (v${scan.modelVersion}) • 6-view TTA\n'
                    'Segmentation: Grad-CAM + HSV color analysis\n'
                    'Confidence: ${(scan.confidence * 100).toStringAsFixed(1)}%  |  Affected Area: ${scan.affectedPct.toStringAsFixed(1)}%',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const DisclaimerBanner(),
            const SizedBox(height: 18),

            ElevatedButton.icon(
              onPressed: () => _exportPdf(scan),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Export PDF Report'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => ReportService.shareScanSummary(scan),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share Summary'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

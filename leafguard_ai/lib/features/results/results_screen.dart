import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import '../../core/config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../data/models/scan_record.dart';
import '../../ml/image_io.dart';

class ResultsScreen extends ConsumerStatefulWidget {
  final ResultsArgs args;

  const ResultsScreen({super.key, required this.args});

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  bool _showAnalyzed = true;
  bool _saved = false;
  bool _saving = false;
  late final Uint8List _overlayPngBytes;

  @override
  void initState() {
    super.initState();
    final overlayImg = img.Image.fromBytes(
      width: AppConfig.analysisSize,
      height: AppConfig.analysisSize,
      bytes: widget.args.result.overlayRgb256.buffer,
      numChannels: 3,
      order: img.ChannelOrder.rgb,
    );
    _overlayPngBytes = Uint8List.fromList(img.encodePng(overlayImg));
  }

  Future<bool> _confirmDiscardIfUnsaved() async {
    if (_saved) return true;
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this analysis?'),
        content: const Text(
          'This scan has not been saved to your history yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return res ?? false;
  }

  Future<void> _saveAnalysis() async {
    if (_saved || _saving) return;
    setState(() => _saving = true);
    try {
      final repo = ref.read(scanRepositoryProvider);
      final id = const Uuid().v4();
      final now = DateTime.now();
      final reportId = ScanRecord.generateReportId(now, id);
      final dir = await repo.getScanDir(id);

      final origFile = File(p.join(dir.path, 'original.jpg'));
      final procFile = File(p.join(dir.path, 'processed.jpg'));
      final thumbFile = File(p.join(dir.path, 'thumb.jpg'));

      final res = widget.args.result;
      await ImageIo.saveRgbAsJpeg(
        res.originalRgb,
        res.originalWidth,
        res.originalHeight,
        origFile,
      );
      await ImageIo.saveRgbAsJpeg(
        res.overlayRgb256,
        AppConfig.analysisSize,
        AppConfig.analysisSize,
        procFile,
      );
      await ImageIo.saveThumbnail(
        res.originalRgb,
        res.originalWidth,
        res.originalHeight,
        thumbFile,
      );

      final record = ScanRecord(
        id: id,
        reportId: reportId,
        createdAt: now.millisecondsSinceEpoch,
        source: widget.args.source,
        filename: p.basename(widget.args.imagePath),
        width: res.originalWidth,
        height: res.originalHeight,
        disease: res.disease,
        confidence: res.confidence,
        probs: res.probs,
        affectedPct: res.affectedPct,
        severity: res.severity,
        lowConfidence: res.lowConfidence,
        originalPath: origFile.path,
        processedPath: procFile.path,
        thumbPath: thumbFile.path,
        modelName: AppConfig.modelName,
        modelVersion: AppConfig.modelVersion,
      );

      await ref.read(scanHistoryProvider.notifier).addScan(record);

      if (mounted) {
        setState(() {
          _saved = true;
          _saving = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Saved analysis ($reportId)')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    }
  }

  void _expandImage() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: _showAnalyzed
                    ? Image.memory(_overlayPngBytes, fit: BoxFit.contain)
                    : Image.file(
                        File(widget.args.imagePath),
                        fit: BoxFit.contain,
                      ),
              ),
            ),
            Positioned(
              top: 16,
              right: 16,
              child: IconButton.filled(
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final res = widget.args.result;
    final diseaseColor = AppColors.forDisease(res.disease);
    final severityColor = AppColors.forSeverity(res.severity);
    final diseaseName = AppConfig.formatDiseaseName(res.disease);
    final confPct = (res.confidence * 100).toStringAsFixed(1);
    final areaPct = res.affectedPct.toStringAsFixed(1);
    final libraryAsync = ref.watch(diseaseLibraryProvider);
    final condition = libraryAsync.value?.byId(res.disease);

    return PopScope(
      canPop: _saved,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscardIfUnsaved();
        if (discard && context.mounted) {
          context.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Analysis Results'),
          actions: [
            IconButton(
              tooltip: 'Disease Library',
              icon: const Icon(Icons.menu_book_outlined),
              onPressed: () => context.push('/library/${res.disease}'),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              StatusPill(
                label: 'ANALYSIS COMPLETE',
                color: AppColors.diseaseHealthy,
                icon: Icons.check_circle_outline,
              ),
              const SizedBox(height: 8),
              Text(
                'Your leaf analysis is ready',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 12),

              if (res.lowConfidence) ...[
                const LowConfidenceBanner(),
                const SizedBox(height: 12),
              ],

              // Image Comparison Card
              LeafCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: false,
                                label: Text('Original'),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text('Analyzed'),
                              ),
                            ],
                            selected: {_showAnalyzed},
                            onSelectionChanged: (s) {
                              setState(() => _showAnalyzed = s.first);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          tooltip: 'Expand image',
                          onPressed: _expandImage,
                          icon: const Icon(Icons.fullscreen),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: 240,
                        width: double.infinity,
                        child: _showAnalyzed
                            ? Image.memory(
                                _overlayPngBytes,
                                fit: BoxFit.contain,
                              )
                            : Image.file(
                                File(widget.args.imagePath),
                                fit: BoxFit.contain,
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _showAnalyzed
                          ? 'Red highlights indicate suspected affected regions; orange outline shows detected leaf boundary.'
                          : 'Original captured tomato leaf image.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Disease Prediction Card
              LeafCard(
                borderColor: diseaseColor.withValues(alpha: 0.45),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Disease Classification',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        StatusPill(label: diseaseName, color: diseaseColor),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          diseaseName,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text(
                          '$confPct% conf.',
                          style:
                              Theme.of(context).textTheme.titleMedium?.copyWith(
                                    color: diseaseColor,
                                  ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: res.confidence.clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: diseaseColor.withValues(alpha: 0.15),
                        color: diseaseColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Affected Area & Severity Card (visibly separate from confidence)
              LeafCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Estimated Affected Area',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        StatusPill(
                          label: 'Severity: ${res.severity}',
                          color: severityColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        SizedBox(
                          width: 54,
                          height: 54,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CircularProgressIndicator(
                                value: (res.affectedPct / 100.0).clamp(0.0, 1.0),
                                strokeWidth: 6,
                                backgroundColor:
                                    severityColor.withValues(alpha: 0.16),
                                color: severityColor,
                              ),
                              Center(
                                child: Text(
                                  '$areaPct%',
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            AppConfig.affectedAreaMethodNote,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Recommended Actions
              if (condition != null) ...[
                LeafCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recommended Actions',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      ...condition.management.map(
                        (m) => Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('•  '),
                              Expanded(
                                child: Text(
                                  m,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () =>
                            context.push('/library/${res.disease}'),
                        icon: const Icon(Icons.menu_book_outlined, size: 18),
                        label: const Text('View Disease Information'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Model Information
              LeafCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Model Information',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${AppConfig.modelName} (6-view TTA) + Grad-CAM + HSV  •  On-device (${res.elapsedMs} ms)',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              const DisclaimerBanner(),
              const SizedBox(height: 18),

              ElevatedButton.icon(
                onPressed: _saved ? null : _saveAnalysis,
                icon: Icon(
                  _saved ? Icons.check_circle_outline : Icons.save_outlined,
                ),
                label: Text(
                  _saving
                      ? 'Saving...'
                      : _saved
                          ? 'Saved to History'
                          : 'Save Analysis',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  if (await _confirmDiscardIfUnsaved() && context.mounted) {
                    context.go('/scan');
                  }
                },
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Scan Another Leaf'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

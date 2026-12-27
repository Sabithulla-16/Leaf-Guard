import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../ml/image_io.dart';

class PreviewScreen extends StatefulWidget {
  final PreviewArgs args;

  const PreviewScreen({super.key, required this.args});

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  int? _width;
  int? _height;
  ImageQualityMetrics? _quality;
  String? _decodeError;

  @override
  void initState() {
    super.initState();
    _inspectImage();
  }

  Future<void> _inspectImage() async {
    try {
      final bytes = await File(widget.args.imagePath).readAsBytes();
      final info = await compute(_inspectInIsolate, bytes);
      if (mounted) {
        setState(() {
          _width = info.$1;
          _height = info.$2;
          _quality = info.$3;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _decodeError = 'Unable to read image file. Please select another image.';
        });
      }
    }
  }

  static (int, int, ImageQualityMetrics) _inspectInIsolate(Uint8List bytes) {
    final decoded = ImageIo.decodeAndOrient(bytes, maxDim: 4096);
    final q = ImageIo.measureQuality(bytes);
    return (decoded.width, decoded.height, q);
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
                child: Image.file(File(widget.args.imagePath)),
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
    final filename = p.basename(widget.args.imagePath);
    final ext = p.extension(filename).replaceFirst('.', '').toUpperCase();
    final formatLabel = ext.isEmpty ? 'IMAGE' : ext;
    final resLabel =
        (_width != null && _height != null) ? '$_width × $_height px' : 'Reading...';
    final sourceLabel = widget.args.source == 'camera' ? 'Camera' : 'Gallery';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Image'),
        actions: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => context.pop(),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Image Preview Card
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: _decodeError != null
                      ? Container(
                          height: 240,
                          width: double.infinity,
                          color: AppColors.borderGreen,
                          child: Center(
                            child: Text(
                              _decodeError!,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        )
                      : Image.file(
                          File(widget.args.imagePath),
                          height: 280,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: StatusPill(
                    label: 'Selected Image',
                    color: AppColors.botanicalGreen,
                    icon: Icons.check_circle_outline,
                  ),
                ),
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: IconButton.filledTonal(
                    tooltip: 'Expand image',
                    onPressed: _decodeError == null ? _expandImage : null,
                    icon: const Icon(Icons.fullscreen),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Image Details
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Image Details',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  _DetailRow(label: 'Filename', value: filename),
                  const Divider(height: 16),
                  _DetailRow(label: 'Format', value: formatLabel),
                  const Divider(height: 16),
                  _DetailRow(label: 'Resolution', value: resLabel),
                  const Divider(height: 16),
                  _DetailRow(label: 'Source', value: sourceLabel),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Quality Checks (real measurements)
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Image Quality Check',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  if (_quality == null)
                    Text(
                      'Measuring lighting and focus...',
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else ...[
                    _QualityRow(
                      ok: !_quality!.isTooDark && !_quality!.isTooBright,
                      label: _quality!.isTooDark
                          ? 'Lighting: Too dark (${_quality!.meanBrightness.round()}/255)'
                          : _quality!.isTooBright
                              ? 'Lighting: Very bright (${_quality!.meanBrightness.round()}/255)'
                              : 'Lighting: Good (${_quality!.meanBrightness.round()}/255)',
                    ),
                    const SizedBox(height: 8),
                    _QualityRow(
                      ok: !_quality!.isBlurry,
                      label: _quality!.isBlurry
                          ? 'Focus: May be blurry (sharpness ${_quality!.laplacianVariance.round()})'
                          : 'Focus: Sharp (sharpness ${_quality!.laplacianVariance.round()})',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),

            ElevatedButton.icon(
              onPressed: _decodeError != null
                  ? null
                  : () => context.pushReplacement('/analysis', extra: widget.args),
              icon: const Icon(Icons.biotech_outlined),
              label: const Text('Analyze Image'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => context.pop(),
              child: const Text('Retake / Choose Another'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Flexible(
          child: Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _QualityRow extends StatelessWidget {
  final bool ok;
  final String label;
  const _QualityRow({required this.ok, required this.label});

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.diseaseHealthy : AppColors.diseaseEarlyBlight;
    return Row(
      children: [
        Icon(
          ok ? Icons.check_circle_outline : Icons.warning_amber_rounded,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    );
  }
}

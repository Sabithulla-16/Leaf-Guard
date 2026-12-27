import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/config.dart';
import '../../core/providers/app_providers.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/shared_widgets.dart';
import '../../ml/analysis_pipeline.dart';
import '../../ml/severity.dart';

class AnalysisScreen extends ConsumerStatefulWidget {
  final PreviewArgs args;

  const AnalysisScreen({super.key, required this.args});

  @override
  ConsumerState<AnalysisScreen> createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends ConsumerState<AnalysisScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanAnim;
  StreamSubscription<AnalysisProgress>? _sub;
  AnalysisProgress _progress = const AnalysisProgress(
    completedSteps: 0,
    totalSteps: 10,
    statusMessage: 'Starting on-device analysis...',
    stage: AnalysisStage.preprocessing,
  );
  String? _errorTitle;
  String? _errorBody;

  @override
  void initState() {
    super.initState();
    _scanAnim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _startPipeline();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _scanAnim.dispose();
    super.dispose();
  }

  void _startPipeline() {
    setState(() {
      _errorTitle = null;
      _errorBody = null;
    });
    final pipeline = ref.read(analysisPipelineProvider);
    _sub = pipeline.run(File(widget.args.imagePath)).listen(
      (prog) {
        if (!mounted) return;
        setState(() => _progress = prog);
        if (prog.isDone && prog.result != null) {
          context.pushReplacement(
            '/results',
            extra: ResultsArgs(
              result: prog.result!,
              imagePath: widget.args.imagePath,
              source: widget.args.source,
            ),
          );
        }
      },
      onError: (Object err) {
        if (!mounted) return;
        _scanAnim.stop();
        if (err is NoLeafDetectedException) {
          setState(() {
            _errorTitle = 'No clear leaf found';
            _errorBody =
                'Only ${(err.leafFraction * 100).toStringAsFixed(1)}% leaf area was detected (minimum 8% required). Please retake with a single tomato leaf filling the frame on a plain background.';
          });
        } else {
          setState(() {
            _errorTitle = 'Analysis failed';
            _errorBody = err.toString();
          });
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_errorTitle != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('AI Analysis')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: LeafCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.eco_outlined,
                      size: 52,
                      color: AppColors.diseaseEarlyBlight,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _errorTitle!,
                      style: Theme.of(context).textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorBody ?? '',
                      style: Theme.of(context).textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: () => context.pop(),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Retake Photo'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final stageIdx = switch (_progress.stage) {
      AnalysisStage.preprocessing || AnalysisStage.classification => 1,
      AnalysisStage.regionEstimation => 2,
      AnalysisStage.severity => 3,
    };

    return Scaffold(
      appBar: AppBar(title: const Text('AI Analysis')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Image with subtle scan line animation
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 220,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(
                      File(widget.args.imagePath),
                      fit: BoxFit.cover,
                    ),
                    AnimatedBuilder(
                      animation: _scanAnim,
                      builder: (context, _) {
                        return Align(
                          alignment: Alignment(0, -1 + 2 * _scanAnim.value),
                          child: Container(
                            height: 3,
                            decoration: BoxDecoration(
                              color: AppColors.freshEmerald,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.freshEmerald
                                      .withValues(alpha: 0.7),
                                  blurRadius: 10,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      child: StatusPill(
                        label: 'ANALYZING IMAGE',
                        color: AppColors.botanicalGreen,
                        icon: Icons.biotech_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Progress Indicator
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _progress.statusMessage,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        '${_progress.percent}%',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: AppColors.botanicalGreen,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: _progress.fraction,
                      minHeight: 8,
                      backgroundColor: AppColors.borderGreen,
                      color: AppColors.botanicalGreen,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 3-Stage Pipeline Card
            LeafCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Processing Pipeline',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  _StageRow(
                    step: 1,
                    title: AppConfig.stage1Label,
                    status: stageIdx > 1
                        ? _StageStatus.done
                        : _StageStatus.active,
                  ),
                  const Divider(height: 20),
                  _StageRow(
                    step: 2,
                    title: AppConfig.stage2Label,
                    status: stageIdx > 2
                        ? _StageStatus.done
                        : stageIdx == 2
                            ? _StageStatus.active
                            : _StageStatus.pending,
                  ),
                  const Divider(height: 20),
                  _StageRow(
                    step: 3,
                    title: AppConfig.stage3Label,
                    status: _progress.isDone
                        ? _StageStatus.done
                        : stageIdx == 3
                            ? _StageStatus.active
                            : _StageStatus.pending,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            const LeafCard(
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, color: AppColors.botanicalGreen),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'All model inference and image segmentation run locally on your device. No internet connection is used.',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _StageStatus { pending, active, done }

class _StageRow extends StatelessWidget {
  final int step;
  final String title;
  final _StageStatus status;

  const _StageRow({
    required this.step,
    required this.title,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    Widget trailing;
    Color textColor;
    switch (status) {
      case _StageStatus.done:
        trailing = const Icon(
          Icons.check_circle,
          color: AppColors.diseaseHealthy,
          size: 22,
        );
        textColor = Theme.of(context).textTheme.bodyMedium!.color!;
      case _StageStatus.active:
        trailing = const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        );
        textColor = AppColors.botanicalGreen;
      case _StageStatus.pending:
        trailing = const Icon(
          Icons.radio_button_unchecked,
          color: AppColors.mutedSage,
          size: 22,
        );
        textColor = AppColors.mutedSage;
    }

    return Row(
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: AppColors.botanicalGreen.withValues(alpha: 0.12),
          child: Text(
            '$step',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.botanicalGreen,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: textColor,
                  fontWeight: status == _StageStatus.active
                      ? FontWeight.w600
                      : FontWeight.w400,
                ),
          ),
        ),
        const SizedBox(width: 8),
        trailing,
      ],
    );
  }
}

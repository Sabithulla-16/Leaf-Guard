import 'dart:io';
import 'package:flutter/foundation.dart';
import '../core/config.dart';
import 'image_io.dart';
import 'severity.dart';
import 'tflite_service.dart';
import 'tta.dart';

enum AnalysisStage {
  preprocessing,
  classification, // Stage 1
  regionEstimation, // Stage 2
  severity, // Stage 3
}

class AnalysisResult {
  final String disease;
  final double confidence;
  final List<double> probs;
  final double affectedPct;
  final String severity;
  final bool lowConfidence;
  final int originalWidth;
  final int originalHeight;
  final Uint8List originalRgb;
  final Uint8List overlayRgb256;
  final int elapsedMs;

  const AnalysisResult({
    required this.disease,
    required this.confidence,
    required this.probs,
    required this.affectedPct,
    required this.severity,
    required this.lowConfidence,
    required this.originalWidth,
    required this.originalHeight,
    required this.originalRgb,
    required this.overlayRgb256,
    required this.elapsedMs,
  });
}

class AnalysisProgress {
  final int completedSteps;
  final int totalSteps;
  final String statusMessage;
  final AnalysisStage stage;
  final AnalysisResult? result;

  const AnalysisProgress({
    required this.completedSteps,
    required this.totalSteps,
    required this.statusMessage,
    required this.stage,
    this.result,
  });

  double get fraction => totalSteps == 0 ? 0 : completedSteps / totalSteps;
  int get percent => (fraction * 100).round().clamp(0, 100);
  bool get isDone => result != null;
}

class AnalysisPipeline {
  final TfliteService _tfliteService;

  AnalysisPipeline(this._tfliteService);

  /// Runs the real end-to-end pipeline and yields progress at each actual step.
  Stream<AnalysisProgress> run(File imageFile) async* {
    const totalSteps = 10;
    final sw = Stopwatch()..start();

    yield const AnalysisProgress(
      completedSteps: 0,
      totalSteps: totalSteps,
      statusMessage: 'Loading TFLite model...',
      stage: AnalysisStage.preprocessing,
    );
    await _tfliteService.ensureLoaded();

    yield const AnalysisProgress(
      completedSteps: 1,
      totalSteps: totalSteps,
      statusMessage: 'Decoding & orienting image...',
      stage: AnalysisStage.preprocessing,
    );
    final rawBytes = await imageFile.readAsBytes();
    final decoded = await compute(_decodeInIsolate, rawBytes);

    yield const AnalysisProgress(
      completedSteps: 2,
      totalSteps: totalSteps,
      statusMessage: 'Preparing 6-view test-time augmentation...',
      stage: AnalysisStage.classification,
    );
    final ttaViews = await compute(_buildTtaInIsolate, decoded);

    // Run 6 TTA views sequentially (yielding real progress per view)
    final meanProbs = List<double>.filled(4, 0.0);
    late Float32List view1Conv;
    late List<double> view1Probs;

    for (var v = 0; v < AppConfig.ttaViews; v++) {
      // Yield to event loop so UI animations stay smooth
      await Future<void>.delayed(Duration.zero);
      final out = _tfliteService.runView(ttaViews[v]);
      if (v == 0) {
        view1Conv = out.convFeatures;
        view1Probs = out.probs;
      }
      for (var c = 0; c < 4; c++) {
        meanProbs[c] += out.probs[c] / AppConfig.ttaViews;
      }
      yield AnalysisProgress(
        completedSteps: 3 + v,
        totalSteps: totalSteps,
        statusMessage: 'Classifying view ${v + 1} of ${AppConfig.ttaViews}...',
        stage: AnalysisStage.classification,
      );
    }

    var predIdx = 0;
    for (var c = 1; c < 4; c++) {
      if (meanProbs[c] > meanProbs[predIdx]) predIdx = c;
    }
    final predictedClass = _tfliteService.classNames[predIdx];
    final confidence = meanProbs[predIdx];

    yield const AnalysisProgress(
      completedSteps: 9,
      totalSteps: totalSteps,
      statusMessage: 'Computing Grad-CAM & HSV affected regions...',
      stage: AnalysisStage.regionEstimation,
    );

    final cam7x7 = _tfliteService.computeGradCam(
      convFeatures: view1Conv,
      view1Probs: view1Probs,
      predictedClass: predIdx,
    );

    final sev = await compute(
      _severityInIsolate,
      _SeverityArgs(
        rgbBytes: decoded.rgbBytes,
        width: decoded.width,
        height: decoded.height,
        gradcam7x7: cam7x7,
        isHealthyPred: predictedClass == 'Tomato___healthy',
      ),
    );

    sw.stop();

    final result = AnalysisResult(
      disease: predictedClass,
      confidence: confidence,
      probs: meanProbs,
      affectedPct: sev.affectedPct,
      severity: sev.level,
      lowConfidence: confidence < AppConfig.lowConfidenceThreshold,
      originalWidth: decoded.width,
      originalHeight: decoded.height,
      originalRgb: decoded.rgbBytes,
      overlayRgb256: sev.overlayRgb256,
      elapsedMs: sw.elapsedMilliseconds,
    );

    yield AnalysisProgress(
      completedSteps: totalSteps,
      totalSteps: totalSteps,
      statusMessage: 'Analysis complete',
      stage: AnalysisStage.severity,
      result: result,
    );
  }
}

DecodedImage _decodeInIsolate(Uint8List bytes) {
  return ImageIo.decodeAndOrient(bytes);
}

List<Float32List> _buildTtaInIsolate(DecodedImage decoded) {
  return TtaBuilder.buildBatch(
    decoded.rgbBytes,
    decoded.width,
    decoded.height,
    size: AppConfig.inputSize,
  );
}

class _SeverityArgs {
  final Uint8List rgbBytes;
  final int width;
  final int height;
  final Float32List gradcam7x7;
  final bool isHealthyPred;

  const _SeverityArgs({
    required this.rgbBytes,
    required this.width,
    required this.height,
    required this.gradcam7x7,
    required this.isHealthyPred,
  });
}

SeverityResult _severityInIsolate(_SeverityArgs args) {
  return SeverityEstimator.analyze(
    rgbBytes: args.rgbBytes,
    width: args.width,
    height: args.height,
    gradcam7x7: args.gradcam7x7,
    isHealthyPred: args.isHealthyPred,
  );
}

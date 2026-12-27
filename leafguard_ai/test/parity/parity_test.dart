import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_litert/flutter_litert.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leafguard_ai/core/config.dart';
import 'package:leafguard_ai/ml/gradcam.dart';
import 'package:leafguard_ai/ml/image_io.dart';
import 'package:leafguard_ai/ml/severity.dart';
import 'package:leafguard_ai/ml/tta.dart';

void main() {
  test('Dart ML pipeline matches Python reference expected.json', () async {
    final expectedFile = File('tools/parity/expected.json');
    expect(expectedFile.existsSync(), isTrue,
        reason: 'tools/parity/expected.json must exist');

    final expectedJson =
        jsonDecode(expectedFile.readAsStringSync()) as Map<String, dynamic>;
    final classNames =
        (expectedJson['class_names'] as List<dynamic>).cast<String>();
    final entries = expectedJson['images'] as List<dynamic>;

    final hwStr = File(AppConfig.headWeightsAssetPath).readAsStringSync();
    final gradCam = GradCam.fromJsonString(hwStr);
    // ignore: avoid_print
    print('STEP 1: loading tflite');
    final interpreter =
        Interpreter.fromFile(File(AppConfig.modelAssetPath));
    // ignore: avoid_print
    print('STEP 2: allocateTensors');
    interpreter.allocateTensors();
    // ignore: avoid_print
    print('STEP 3: mapped');

    var probsIdx = -1;
    var convIdx = -1;
    for (var i = 0; i < 2; i++) {
      final shape = interpreter.getOutputTensor(i).shape;
      if (shape.length == 2 && shape[1] == 4) probsIdx = i;
      if (shape.length == 4 && shape[1] == 7 && shape[3] == 1280) convIdx = i;
    }
    expect(probsIdx, isNot(-1));
    expect(convIdx, isNot(-1));

    var classMatches = 0;
    var levelMatches = 0;
    var maxProbDiff = 0.0;
    var maxAreaDiff = 0.0;

    for (final raw in entries) {
      final e = raw as Map<String, dynamic>;
      final filename = e['filename'] as String;
      final imgFile = File('source_materials/reference_images/$filename');
      final decoded = ImageIo.decodeAndOrient(imgFile.readAsBytesSync());
      final tta = TtaBuilder.buildBatch(
        decoded.rgbBytes,
        decoded.width,
        decoded.height,
        size: AppConfig.inputSize,
      );

      final meanProbs = List<double>.filled(4, 0.0);
      late Float32List view1Conv;
      late List<double> view1Probs;

      for (var v = 0; v < AppConfig.ttaViews; v++) {
        interpreter.getInputTensor(0).setTo(tta[v].buffer.asUint8List());
        interpreter.invoke();
        final probsOut = Float32List(4);
        final convOut = Float32List(7 * 7 * 1280);
        interpreter.getOutputTensor(probsIdx).copyTo(probsOut.buffer.asUint8List());
        interpreter.getOutputTensor(convIdx).copyTo(convOut.buffer.asUint8List());
        if (v == 0) {
          view1Conv = convOut;
          view1Probs = probsOut.map((x) => x.toDouble()).toList();
        }
        for (var c = 0; c < 4; c++) {
          meanProbs[c] += probsOut[c] / AppConfig.ttaViews;
        }
      }

      var predIdx = 0;
      for (var c = 1; c < 4; c++) {
        if (meanProbs[c] > meanProbs[predIdx]) predIdx = c;
      }
      final predClass = classNames[predIdx];
      final expClass = e['predicted_class'] as String;
      if (predClass == expClass) classMatches++;

      final expProbs =
          (e['tta_mean_probs'] as List<dynamic>).map((x) => (x as num).toDouble()).toList();
      var imgMaxProbDiff = 0.0;
      for (var c = 0; c < 4; c++) {
        final d = (meanProbs[c] - expProbs[c]).abs();
        if (d > imgMaxProbDiff) imgMaxProbDiff = d;
      }
      maxProbDiff = math.max(maxProbDiff, imgMaxProbDiff);

      final cam = gradCam.compute7x7(
        convFeatures: view1Conv,
        view1Probs: view1Probs,
        predictedClass: predIdx,
      );
      final sev = SeverityEstimator.analyze(
        rgbBytes: decoded.rgbBytes,
        width: decoded.width,
        height: decoded.height,
        gradcam7x7: cam,
        isHealthyPred: predClass == 'Tomato___healthy',
      );

      final expArea = (e['affected_pct'] as num).toDouble();
      final expLevel = e['severity'] as String;
      final areaDiff = (sev.affectedPct - expArea).abs();
      maxAreaDiff = math.max(maxAreaDiff, areaDiff);
      if (sev.level == expLevel) levelMatches++;

      // ignore: avoid_print
      print(
        '${filename.padRight(20)} | cls=${predClass == expClass ? "OK" : "DIFF"} '
        '| dProb=${imgMaxProbDiff.toStringAsFixed(5)} '
        '| area=${sev.affectedPct.toStringAsFixed(1)}% (exp ${expArea.toStringAsFixed(1)}%, d=${areaDiff.toStringAsFixed(1)}) '
        '| lvl=${sev.level} (exp $expLevel)',
      );
    }

    interpreter.close();

    // ignore: avoid_print
    print(
      '\nSUMMARY: classMatches=$classMatches/${entries.length}, '
      'levelMatches=$levelMatches/${entries.length}, '
      'maxProbDiff=${maxProbDiff.toStringAsFixed(5)}, '
      'maxAreaDiff=${maxAreaDiff.toStringAsFixed(2)}',
    );

    expect(classMatches, entries.length);
    expect(maxProbDiff, lessThan(0.02));
    expect(levelMatches / entries.length, greaterThanOrEqualTo(0.90));
    expect(maxAreaDiff, lessThanOrEqualTo(3.0));
  });
}

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';
import '../core/config.dart';
import 'gradcam.dart';

class ModelConfigException implements Exception {
  final String message;
  const ModelConfigException(this.message);

  @override
  String toString() => message;
}

class TfliteInferenceOutput {
  final List<double> probs; // length 4
  final Float32List convFeatures; // 7 * 7 * 1280

  const TfliteInferenceOutput({
    required this.probs,
    required this.convFeatures,
  });
}

class TfliteService {
  Interpreter? _interpreter;
  GradCam? _gradCam;
  List<String>? _classNames;
  int _probsOutputIdx = -1;
  int _convOutputIdx = -1;

  bool get isLoaded => _interpreter != null && _gradCam != null;
  List<String> get classNames => _classNames ?? AppConfig.expectedClassNames;

  Future<void> ensureLoaded() async {
    if (isLoaded) return;

    // 1. Validate class_names.json order
    final namesRaw =
        await rootBundle.loadString(AppConfig.classNamesAssetPath);
    final decodedNames =
        (jsonDecode(namesRaw) as List<dynamic>).cast<String>();
    if (!listEquals(decodedNames, AppConfig.expectedClassNames)) {
      throw ModelConfigException(
        'Class names mismatch: expected ${AppConfig.expectedClassNames}, got $decodedNames',
      );
    }
    _classNames = decodedNames;

    // 2. Load head weights for analytic Grad-CAM
    final hwRaw = await rootBundle.loadString(AppConfig.headWeightsAssetPath);
    _gradCam = GradCam.fromJsonString(hwRaw);

    // 3. Load TFLite model from assets
    final options = InterpreterOptions()..threads = 4;
    _interpreter = await Interpreter.fromAsset(
      AppConfig.modelAssetPath,
      options: options,
    );
    _interpreter!.allocateTensors();

    // Dynamically map output tensor indices by shape
    for (var i = 0; i < 2; i++) {
      final shape = _interpreter!.getOutputTensor(i).shape;
      if (shape.length == 2 && shape[1] == 4) {
        _probsOutputIdx = i;
      } else if (shape.length == 4 && shape[1] == 7 && shape[3] == 1280) {
        _convOutputIdx = i;
      }
    }
    if (_probsOutputIdx == -1 || _convOutputIdx == -1) {
      throw const ModelConfigException(
        'Unexpected TFLite model output tensor shapes.',
      );
    }
  }

  /// Runs inference on a single [1, 224, 224, 3] float32 view.
  TfliteInferenceOutput runView(Float32List input224) {
    final interp = _interpreter;
    if (interp == null) {
      throw const ModelConfigException('TFLite interpreter is not loaded.');
    }

    final inputBytes = input224.buffer.asUint8List();
    interp.getInputTensor(0).setTo(inputBytes);
    interp.invoke();

    final probsOut = Float32List(4);
    final convOut = Float32List(7 * 7 * 1280);
    interp.getOutputTensor(_probsOutputIdx).copyTo(probsOut.buffer.asUint8List());
    interp.getOutputTensor(_convOutputIdx).copyTo(convOut.buffer.asUint8List());

    return TfliteInferenceOutput(
      probs: probsOut.map((e) => e.toDouble()).toList(),
      convFeatures: convOut,
    );
  }

  Float32List computeGradCam({
    required Float32List convFeatures,
    required List<double> view1Probs,
    required int predictedClass,
  }) {
    final cam = _gradCam;
    if (cam == null) {
      throw const ModelConfigException('Grad-CAM weights not loaded.');
    }
    return cam.compute7x7(
      convFeatures: convFeatures,
      view1Probs: view1Probs,
      predictedClass: predictedClass,
    );
  }

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
  }
}

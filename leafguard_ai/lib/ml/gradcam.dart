import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Analytic Grad-CAM (Path A) matching `app.py`'s `compute_gradcam`.
class GradCam {
  final List<List<double>> kernel; // [1280][4]

  GradCam(this.kernel);

  factory GradCam.fromJsonString(String jsonStr) {
    final map = jsonDecode(jsonStr) as Map<String, dynamic>;
    final rawKernel = map['kernel'] as List<dynamic>;
    final kernel = rawKernel
        .map(
          (row) =>
              (row as List<dynamic>).map((v) => (v as num).toDouble()).toList(),
        )
        .toList();
    return GradCam(kernel);
  }

  /// Computes a normalized 7x7 Grad-CAM heatmap in [0.0, 1.0].
  /// [convFeatures] is flattened [7 * 7 * 1280] NHWC from view 1.
  /// [view1Probs] is [4] softmax probabilities from view 1.
  /// [predictedClass] is the final TTA argmax class index `k`.
  Float32List compute7x7({
    required Float32List convFeatures,
    required List<double> view1Probs,
    required int predictedClass,
  }) {
    const h = 7;
    const w = 7;
    const channels = 1280;
    const numClasses = 4;

    final pk = view1Probs[predictedClass];
    final g = Float64List(numClasses);
    for (var j = 0; j < numClasses; j++) {
      final delta = j == predictedClass ? 1.0 : 0.0;
      g[j] = pk * (delta - view1Probs[j]);
    }

    final weights = Float64List(channels);
    for (var c = 0; c < channels; c++) {
      final row = kernel[c];
      var sum = 0.0;
      for (var j = 0; j < numClasses; j++) {
        sum += row[j] * g[j];
      }
      weights[c] = sum;
    }

    final cam = Float32List(h * w);
    var maxVal = 0.0;
    for (var idx = 0; idx < h * w; idx++) {
      final base = idx * channels;
      var sum = 0.0;
      for (var c = 0; c < channels; c++) {
        sum += convFeatures[base + c] * weights[c];
      }
      final relu = math.max(0.0, sum);
      cam[idx] = relu;
      if (relu > maxVal) maxVal = relu;
    }

    final denom = maxVal + 1e-8;
    for (var idx = 0; idx < h * w; idx++) {
      cam[idx] = cam[idx] / denom;
    }
    return cam;
  }
}

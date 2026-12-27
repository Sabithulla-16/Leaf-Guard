import 'dart:math' as math;
import 'dart:typed_data';

/// Pillow-compatible separable bicubic resampler (Keys kernel a = -0.5,
/// support widened by downscale factor for antialiasing).
class PillowResize {
  PillowResize._();

  static double _bicubicFilter(double x) {
    const a = -0.5;
    x = x.abs();
    if (x < 1.0) {
      return ((a + 2.0) * x - (a + 3.0)) * x * x + 1.0;
    }
    if (x < 2.0) {
      return (((x - 5.0) * x + 8.0) * x - 4.0) * a;
    }
    return 0.0;
  }

  static ({Int32List bounds, Float64List weights, int ksize}) _buildCoeffs(
    int inSize,
    int outSize,
  ) {
    final scale = inSize / outSize;
    final filterScale = math.max(scale, 1.0);
    const supportBase = 2.0;
    final support = supportBase * filterScale;
    final ksize = support.ceil() * 2 + 1;

    final bounds = Int32List(outSize * 2);
    final weights = Float64List(outSize * ksize);
    final ss = 1.0 / filterScale;

    for (var xx = 0; xx < outSize; xx++) {
      final center = (xx + 0.5) * scale;
      var xmin = (center - support + 0.5).floor();
      if (xmin < 0) xmin = 0;
      var xmax = (center + support + 0.5).floor();
      if (xmax > inSize) xmax = inSize;
      final count = xmax - xmin;

      bounds[xx * 2] = xmin;
      bounds[xx * 2 + 1] = count;

      var wSum = 0.0;
      final baseIdx = xx * ksize;
      for (var x = 0; x < count; x++) {
        final w = _bicubicFilter((x + xmin - center + 0.5) * ss);
        weights[baseIdx + x] = w;
        wSum += w;
      }
      if (wSum != 0.0) {
        for (var x = 0; x < count; x++) {
          weights[baseIdx + x] /= wSum;
        }
      }
    }
    return (bounds: bounds, weights: weights, ksize: ksize);
  }

  /// Resizes interleaved RGB uint8 [src] ([srcW]x[srcH]) to [dstW]x[dstH] RGB uint8,
  /// matching Pillow `Image.resize((dstW, dstH), Resampling.BICUBIC)`.
  static Uint8List resizeRgb(
    Uint8List src,
    int srcW,
    int srcH,
    int dstW,
    int dstH,
  ) {
    if (srcW == dstW && srcH == dstH) {
      return Uint8List.fromList(src);
    }

    // Horizontal pass: src (srcW x srcH) -> temp (dstW x srcH)
    final hCoeffs = _buildCoeffs(srcW, dstW);
    final temp = Uint8List(dstW * srcH * 3);
    for (var y = 0; y < srcH; y++) {
      final srcRow = y * srcW * 3;
      final dstRow = y * dstW * 3;
      for (var x = 0; x < dstW; x++) {
        final xmin = hCoeffs.bounds[x * 2];
        final count = hCoeffs.bounds[x * 2 + 1];
        final wBase = x * hCoeffs.ksize;
        var r = 0.0, g = 0.0, b = 0.0;
        for (var k = 0; k < count; k++) {
          final w = hCoeffs.weights[wBase + k];
          final sIdx = srcRow + (xmin + k) * 3;
          r += src[sIdx] * w;
          g += src[sIdx + 1] * w;
          b += src[sIdx + 2] * w;
        }
        final dIdx = dstRow + x * 3;
        temp[dIdx] = r.round().clamp(0, 255);
        temp[dIdx + 1] = g.round().clamp(0, 255);
        temp[dIdx + 2] = b.round().clamp(0, 255);
      }
    }

    // Vertical pass: temp (dstW x srcH) -> out (dstW x dstH)
    final vCoeffs = _buildCoeffs(srcH, dstH);
    final out = Uint8List(dstW * dstH * 3);
    for (var y = 0; y < dstH; y++) {
      final ymin = vCoeffs.bounds[y * 2];
      final count = vCoeffs.bounds[y * 2 + 1];
      final wBase = y * vCoeffs.ksize;
      final dstRow = y * dstW * 3;
      for (var x = 0; x < dstW; x++) {
        var r = 0.0, g = 0.0, b = 0.0;
        for (var k = 0; k < count; k++) {
          final w = vCoeffs.weights[wBase + k];
          final tIdx = ((ymin + k) * dstW + x) * 3;
          r += temp[tIdx] * w;
          g += temp[tIdx + 1] * w;
          b += temp[tIdx + 2] * w;
        }
        final dIdx = dstRow + x * 3;
        out[dIdx] = r.round().clamp(0, 255);
        out[dIdx + 1] = g.round().clamp(0, 255);
        out[dIdx + 2] = b.round().clamp(0, 255);
      }
    }
    return out;
  }
}

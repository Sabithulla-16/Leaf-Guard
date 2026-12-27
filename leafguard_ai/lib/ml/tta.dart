import 'dart:typed_data';
import 'pillow_resize.dart';

/// Builds the exact 6-view Test-Time Augmentation (TTA) batch matching app.py.
class TtaBuilder {
  TtaBuilder._();

  /// Takes an arbitrary-size RGB uint8 image and produces 6 float32 views of
  /// shape [size x size x 3] with values in [0.0, 255.0].
  static List<Float32List> buildBatch(
    Uint8List rgbBytes,
    int srcW,
    int srcH, {
    int size = 224,
  }) {
    final base = PillowResize.resizeRgb(rgbBytes, srcW, srcH, size, size);

    final v1 = _toFloat32(base);
    final v2 = _toFloat32(_flipHorizontal(base, size));
    final v3 = _toFloat32(_flipVertical(base, size));
    final v4 = _toFloat32(_rotate90Ccw(base, size));
    final v5 = _toFloat32(_zoom8Percent(base, size));
    final v6 = _toFloat32(_brightness110(base));

    return [v1, v2, v3, v4, v5, v6];
  }

  static Float32List _toFloat32(Uint8List u8) {
    final f = Float32List(u8.length);
    for (var i = 0; i < u8.length; i++) {
      f[i] = u8[i].toDouble();
    }
    return f;
  }

  static Uint8List _flipHorizontal(Uint8List src, int s) {
    final out = Uint8List(src.length);
    for (var y = 0; y < s; y++) {
      for (var x = 0; x < s; x++) {
        final sIdx = (y * s + x) * 3;
        final dIdx = (y * s + (s - 1 - x)) * 3;
        out[dIdx] = src[sIdx];
        out[dIdx + 1] = src[sIdx + 1];
        out[dIdx + 2] = src[sIdx + 2];
      }
    }
    return out;
  }

  static Uint8List _flipVertical(Uint8List src, int s) {
    final out = Uint8List(src.length);
    for (var y = 0; y < s; y++) {
      final sRow = y * s * 3;
      final dRow = (s - 1 - y) * s * 3;
      for (var x = 0; x < s * 3; x++) {
        out[dRow + x] = src[sRow + x];
      }
    }
    return out;
  }

  /// Pillow `Image.ROTATE_90` rotates 90 degrees counter-clockwise.
  static Uint8List _rotate90Ccw(Uint8List src, int s) {
    final out = Uint8List(src.length);
    for (var yOut = 0; yOut < s; yOut++) {
      for (var xOut = 0; xOut < s; xOut++) {
        final yIn = xOut;
        final xIn = s - 1 - yOut;
        final sIdx = (yIn * s + xIn) * 3;
        final dIdx = (yOut * s + xOut) * 3;
        out[dIdx] = src[sIdx];
        out[dIdx + 1] = src[sIdx + 1];
        out[dIdx + 2] = src[sIdx + 2];
      }
    }
    return out;
  }

  /// Crop an 8% margin on every side (m = int(size * 0.08)) and resize back.
  static Uint8List _zoom8Percent(Uint8List src, int s) {
    final m = (s * 0.08).toInt();
    final cropSize = s - 2 * m;
    final cropped = Uint8List(cropSize * cropSize * 3);
    for (var y = 0; y < cropSize; y++) {
      final sRow = ((y + m) * s + m) * 3;
      final dRow = y * cropSize * 3;
      for (var i = 0; i < cropSize * 3; i++) {
        cropped[dRow + i] = src[sRow + i];
      }
    }
    return PillowResize.resizeRgb(cropped, cropSize, cropSize, s, s);
  }

  /// Pillow `ImageEnhance.Brightness(img).enhance(1.10)`.
  static Uint8List _brightness110(Uint8List src) {
    final out = Uint8List(src.length);
    for (var i = 0; i < src.length; i++) {
      out[i] = (src[i] * 1.10).round().clamp(0, 255);
    }
    return out;
  }
}

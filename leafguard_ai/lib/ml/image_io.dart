import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;

class DecodedImage {
  final Uint8List rgbBytes; // width * height * 3
  final int width;
  final int height;

  const DecodedImage({
    required this.rgbBytes,
    required this.width,
    required this.height,
  });
}

class ImageQualityMetrics {
  final double meanBrightness; // 0..255
  final double laplacianVariance; // sharpness proxy

  const ImageQualityMetrics({
    required this.meanBrightness,
    required this.laplacianVariance,
  });

  bool get isTooDark => meanBrightness < 45;
  bool get isTooBright => meanBrightness > 225;
  bool get isBlurry => laplacianVariance < 40;
}

class ImageIo {
  ImageIo._();

  /// Decodes image bytes, bakes EXIF orientation, and returns raw RGB uint8 bytes.
  /// If either dimension exceeds [maxDim] (default 2048), downscales proportionally
  /// for processing safety while keeping aspect ratio.
  static DecodedImage decodeAndOrient(Uint8List bytes, {int maxDim = 2048}) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const FormatException('Unable to decode image file.');
    }
    var oriented = img.bakeOrientation(decoded);
    if (oriented.width > maxDim || oriented.height > maxDim) {
      if (oriented.width >= oriented.height) {
        oriented = img.copyResize(oriented, width: maxDim);
      } else {
        oriented = img.copyResize(oriented, height: maxDim);
      }
    }
    final w = oriented.width;
    final h = oriented.height;
    final rgb = Uint8List(w * h * 3);
    var i = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = oriented.getPixel(x, y);
        rgb[i++] = p.r.toInt().clamp(0, 255);
        rgb[i++] = p.g.toInt().clamp(0, 255);
        rgb[i++] = p.b.toInt().clamp(0, 255);
      }
    }
    return DecodedImage(rgbBytes: rgb, width: w, height: h);
  }

  /// Encodes raw RGB uint8 bytes to JPEG and writes to [outFile].
  static Future<void> saveRgbAsJpeg(
    Uint8List rgbBytes,
    int width,
    int height,
    File outFile, {
    int quality = 92,
  }) async {
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgbBytes.buffer,
      numChannels: 3,
      order: img.ChannelOrder.rgb,
    );
    final jpg = img.encodeJpg(image, quality: quality);
    await outFile.writeAsBytes(jpg, flush: true);
  }

  /// Creates a square-ish thumbnail (max width 256) and writes JPEG.
  static Future<void> saveThumbnail(
    Uint8List rgbBytes,
    int width,
    int height,
    File outFile, {
    int thumbWidth = 256,
  }) async {
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: rgbBytes.buffer,
      numChannels: 3,
      order: img.ChannelOrder.rgb,
    );
    final resized = img.copyResize(image, width: thumbWidth);
    final jpg = img.encodeJpg(resized, quality: 85);
    await outFile.writeAsBytes(jpg, flush: true);
  }

  /// Computes real brightness and Laplacian variance (sharpness) on a 256px sample.
  static ImageQualityMetrics measureQuality(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      return const ImageQualityMetrics(
        meanBrightness: 128,
        laplacianVariance: 100,
      );
    }
    final small = img.copyResize(decoded, width: 256, height: 256);
    final gray = Float64List(256 * 256);
    var sumLuma = 0.0;
    for (var y = 0; y < 256; y++) {
      for (var x = 0; x < 256; x++) {
        final p = small.getPixel(x, y);
        final l = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
        gray[y * 256 + x] = l;
        sumLuma += l;
      }
    }
    final meanLuma = sumLuma / (256 * 256);

    // 3x3 discrete Laplacian: [0,1,0; 1,-4,1; 0,1,0]
    var sumLap = 0.0;
    var sumLapSq = 0.0;
    var count = 0;
    for (var y = 1; y < 255; y++) {
      for (var x = 1; x < 255; x++) {
        final idx = y * 256 + x;
        final lap = gray[idx - 256] +
            gray[idx + 256] +
            gray[idx - 1] +
            gray[idx + 1] -
            4.0 * gray[idx];
        sumLap += lap;
        sumLapSq += lap * lap;
        count++;
      }
    }
    final meanLap = sumLap / count;
    final variance = (sumLapSq / count) - (meanLap * meanLap);
    return ImageQualityMetrics(
      meanBrightness: meanLuma,
      laplacianVariance: variance,
    );
  }
}

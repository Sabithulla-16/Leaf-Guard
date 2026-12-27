import 'dart:math' as math;
import 'dart:typed_data';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import '../core/config.dart';

class NoLeafDetectedException implements Exception {
  final double leafFraction;
  const NoLeafDetectedException(this.leafFraction);

  @override
  String toString() =>
      'No clear leaf found (${(leafFraction * 100).toStringAsFixed(1)}% leaf area).';
}

class SeverityResult {
  final double affectedPct;
  final String level;
  final double leafFraction;
  final Uint8List overlayRgb256; // 256 * 256 * 3 uint8 RGB

  const SeverityResult({
    required this.affectedPct,
    required this.level,
    required this.leafFraction,
    required this.overlayRgb256,
  });
}

/// Exact OpenCV port of `severity.py`.
class SeverityEstimator {
  SeverityEstimator._();

  static SeverityResult analyze({
    required Uint8List rgbBytes,
    required int width,
    required int height,
    required Float32List gradcam7x7,
    required bool isHealthyPred,
    double alpha = 0.5,
  }) {
    const size = AppConfig.analysisSize; // 256
    const nPx = size * size;

    final srcMat = cv.Mat.fromList(height, width, cv.MatType.CV_8UC3, rgbBytes);
    final img = cv.resize(srcMat, (size, size), interpolation: cv.INTER_LINEAR);
    srcMat.dispose();

    final denoised = cv.bilateralFilter(img, 5, 35.0, 35.0);

    // normalize_shadows: LAB -> CLAHE on L -> RGB
    final lab = cv.cvtColor(denoised, cv.COLOR_RGB2Lab);
    denoised.dispose();
    final labChannels = cv.split(lab);
    lab.dispose();
    final clahe = cv.createCLAHE(clipLimit: 2.5, tileGridSize: (8, 8));
    final lEq = clahe.apply(labChannels[0]);
    clahe.dispose();
    labChannels[0].dispose();
    final mergedLab = cv.merge(cv.VecMat.fromList([lEq, labChannels[1], labChannels[2]]));
    lEq.dispose();
    labChannels[1].dispose();
    labChannels[2].dispose();
    final normRgb = cv.cvtColor(mergedLab, cv.COLOR_Lab2RGB);
    mergedLab.dispose();

    final hsv = cv.cvtColor(normRgb, cv.COLOR_RGB2HSV);

    final normData = normRgb.data; // 256*256*3 RGB
    final hsvData = hsv.data; // 256*256*3 HSV (H:0-179, S:0-255, V:0-255)
    normRgb.dispose();
    hsv.dispose();

    // leaf_mask: plant_hue | plant_exg
    final rawLeafBytes = Uint8List(nPx);
    for (var i = 0; i < nPx; i++) {
      final p = i * 3;
      final r = normData[p];
      final g = normData[p + 1];
      final b = normData[p + 2];
      final h = hsvData[p];
      final s = hsvData[p + 1];
      final v = hsvData[p + 2];

      final exg = 2 * g - r - b;
      final plantHue = h >= 15 && h <= 95 && s > 25 && v > 20;
      final plantExg = exg > 10 && v > 20;
      rawLeafBytes[i] = (plantHue || plantExg) ? 255 : 0;
    }

    final rawLeafMat = cv.Mat.fromList(size, size, cv.MatType.CV_8UC1, rawLeafBytes);
    final kClose = cv.getStructuringElement(cv.MORPH_ELLIPSE, (13, 13));
    final kOpen5 = cv.getStructuringElement(cv.MORPH_ELLIPSE, (5, 5));
    final closed = cv.morphologyEx(rawLeafMat, cv.MORPH_CLOSE, kClose);
    rawLeafMat.dispose();
    kClose.dispose();
    final opened = cv.morphologyEx(closed, cv.MORPH_OPEN, kOpen5);
    closed.dispose();
    kOpen5.dispose();

    final (contours, hierarchy) =
        cv.findContours(opened, cv.RETR_EXTERNAL, cv.CHAIN_APPROX_SIMPLE);
    opened.dispose();
    hierarchy.dispose();

    final leafMat = cv.Mat.zeros(size, size, cv.MatType.CV_8UC1);
    var largestIdx = -1;
    var largestArea = 0.0;
    for (var i = 0; i < contours.length; i++) {
      final area = cv.contourArea(contours[i]);
      if (area > largestArea) {
        largestArea = area;
        largestIdx = i;
      }
    }
    if (largestIdx >= 0 && largestArea > 300.0) {
      cv.drawContours(
        leafMat,
        contours,
        largestIdx,
        cv.Scalar.all(255),
        thickness: cv.FILLED,
      );
    }

    final leafData = leafMat.data;
    var leafPx = 0;
    for (var i = 0; i < nPx; i++) {
      if (leafData[i] > 0) leafPx++;
    }
    final leafFraction = leafPx / nPx;
    if (leafFraction < AppConfig.minLeafFraction) {
      contours.dispose();
      leafMat.dispose();
      img.dispose();
      throw NoLeafDetectedException(leafFraction);
    }

    // Resize 7x7 Grad-CAM to 256x256 with INTER_CUBIC
    final camMat7 = cv.Mat.fromList(7, 7, cv.MatType.CV_32FC1, gradcam7x7);
    final camMat256 =
        cv.resize(camMat7, (size, size), interpolation: cv.INTER_CUBIC);
    camMat7.dispose();
    final cam256Floats = camMat256.data.buffer.asFloat32List();
    camMat256.dispose();

    // Combine healthy, glare, camGate, strong_lesion
    final diseaseBytes = Uint8List(nPx);
    for (var i = 0; i < nPx; i++) {
      if (leafData[i] == 0) continue;
      final p = i * 3;
      final h = hsvData[p];
      final s = hsvData[p + 1];
      final v = hsvData[p + 2];

      final isGlare = s < 20 && v > 242;
      if (isGlare) continue;

      final isHealthy =
          h >= 38 && h <= 88 && s >= 30 && s <= 255 && v >= 25 && v <= 255;
      final isCandidate = !isHealthy;
      final camGate = cam256Floats[i] >= AppConfig.camGate;
      final strongLesion =
          (h >= 16 && h <= 36 && s > 45) || (v < 65);

      if ((isCandidate && camGate) || strongLesion) {
        diseaseBytes[i] = 255;
      }
    }
    leafMat.dispose();

    final diseaseMatRaw =
        cv.Mat.fromList(size, size, cv.MatType.CV_8UC1, diseaseBytes);
    final kOpen3 = cv.getStructuringElement(cv.MORPH_ELLIPSE, (3, 3));
    final diseaseOpened = cv.morphologyEx(diseaseMatRaw, cv.MORPH_OPEN, kOpen3);
    diseaseMatRaw.dispose();
    kOpen3.dispose();

    // remove_small_specks(min_area=15) via connectedComponentsWithStats
    final labels = cv.Mat.empty();
    final stats = cv.Mat.empty();
    final centroids = cv.Mat.empty();
    final numLabels = cv.connectedComponentsWithStats(
      diseaseOpened,
      labels,
      stats,
      centroids,
      8,
      cv.MatType.CV_32S,
      cv.CCL_DEFAULT,
    );
    diseaseOpened.dispose();
    centroids.dispose();

    final cleanDisease = Uint8List(nPx);
    final labelData = labels.data.buffer.asInt32List();
    var diseasePx = 0;
    // stats is (numLabels x 5) CV_32S; col 4 is CC_STAT_AREA
    final keepLabel = List<bool>.filled(numLabels, false);
    for (var idx = 1; idx < numLabels; idx++) {
      final area = stats.at<int>(idx, cv.CC_STAT_AREA);
      if (area >= 15) {
        keepLabel[idx] = true;
      }
    }
    labels.dispose();
    stats.dispose();

    for (var i = 0; i < nPx; i++) {
      final lbl = labelData[i];
      if (lbl > 0 && keepLabel[lbl]) {
        cleanDisease[i] = 255;
        diseasePx++;
      }
    }

    var pct = 100.0 * diseasePx / math.max(leafPx, 1);
    if (isHealthyPred && pct < 5.0) {
      pct = 0.0;
      cleanDisease.fillRange(0, nPx, 0);
    }

    // Build overlay on 256x256 RGB image
    final imgData = Uint8List.fromList(img.data);
    for (var i = 0; i < nPx; i++) {
      if (cleanDisease[i] > 0) {
        final p = i * 3;
        imgData[p] = (alpha * 255.0 + (1.0 - alpha) * imgData[p]).toInt();
        imgData[p + 1] = ((1.0 - alpha) * imgData[p + 1]).toInt();
        imgData[p + 2] = ((1.0 - alpha) * imgData[p + 2]).toInt();
      }
    }
    img.dispose();

    // Draw orange leaf contour (0, 180, 255) on overlay
    final overlayMat = cv.Mat.fromList(size, size, cv.MatType.CV_8UC3, imgData);
    if (largestIdx >= 0 && largestArea > 300.0) {
      cv.drawContours(
        overlayMat,
        contours,
        largestIdx,
        cv.Scalar(0, 180, 255, 255),
        thickness: 1,
      );
    }
    contours.dispose();
    final overlayBytes = Uint8List.fromList(overlayMat.data);
    overlayMat.dispose();

    final roundedPct = (pct * 10).roundToDouble() / 10.0;
    return SeverityResult(
      affectedPct: roundedPct,
      level: AppConfig.severityLevel(pct),
      leafFraction: leafFraction,
      overlayRgb256: overlayBytes,
    );
  }
}

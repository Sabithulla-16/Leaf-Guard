import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:leafguard_ai/core/config.dart';
import 'package:leafguard_ai/data/models/scan_record.dart';
import 'package:leafguard_ai/ml/gradcam.dart';
import 'package:leafguard_ai/ml/pillow_resize.dart';
import 'package:leafguard_ai/ml/tta.dart';

void main() {
  group('Config & Class Order Guard', () {
    test('bundled class_names.json matches expected 4 classes in exact order', () {
      final raw = File(AppConfig.classNamesAssetPath).readAsStringSync();
      final decoded = (jsonDecode(raw) as List<dynamic>).cast<String>();
      expect(decoded, equals(AppConfig.expectedClassNames));
    });

    test('severityLevel maps thresholds 5/15/35 accurately', () {
      expect(AppConfig.severityLevel(0.0), 'Healthy / Trace');
      expect(AppConfig.severityLevel(4.9), 'Healthy / Trace');
      expect(AppConfig.severityLevel(5.0), 'Low');
      expect(AppConfig.severityLevel(14.9), 'Low');
      expect(AppConfig.severityLevel(15.0), 'Medium');
      expect(AppConfig.severityLevel(34.9), 'Medium');
      expect(AppConfig.severityLevel(35.0), 'High');
      expect(AppConfig.severityLevel(100.0), 'High');
    });
  });

  group('ScanRecord & Report ID', () {
    test('generateReportId follows LG-YYYYMMDD-XXXX format', () {
      final dt = DateTime(2026, 12, 9, 10, 30);
      final id = ScanRecord.generateReportId(dt, 'ab12-cd34-ef56');
      expect(id, equals('LG-20261209-AB12'));
      expect(RegExp(r'^LG-\d{8}-[A-Z0-9]{4}$').hasMatch(id), isTrue);
    });

    test('ScanRecord toMap and fromMap round-trip cleanly', () {
      final rec = ScanRecord(
        id: 'scan-1',
        reportId: 'LG-20261209-ABCD',
        createdAt: 1700000000000,
        source: 'camera',
        filename: 'leaf.jpg',
        width: 800,
        height: 600,
        disease: 'Tomato___Early_blight',
        confidence: 0.88,
        probs: [0.02, 0.88, 0.05, 0.05],
        affectedPct: 18.5,
        severity: 'Medium',
        lowConfidence: false,
        originalPath: '/tmp/orig.jpg',
        processedPath: '/tmp/proc.jpg',
        thumbPath: '/tmp/thumb.jpg',
        modelName: 'EfficientNetB0',
        modelVersion: '1.0.0',
      );
      final roundTrip = ScanRecord.fromMap(rec.toMap());
      expect(roundTrip.id, rec.id);
      expect(roundTrip.reportId, rec.reportId);
      expect(roundTrip.disease, rec.disease);
      expect(roundTrip.confidence, closeTo(0.88, 1e-6));
      expect(roundTrip.probs.length, 4);
      expect(roundTrip.affectedPct, closeTo(18.5, 1e-6));
      expect(roundTrip.lowConfidence, isFalse);
    });
  });

  group('Preprocessing, TTA & Analytic Grad-CAM', () {
    test('PillowResize preserves solid color and outputs exact dimensions', () {
      final src = Uint8List(100 * 80 * 3);
      for (var i = 0; i < src.length; i += 3) {
        src[i] = 40;
        src[i + 1] = 160;
        src[i + 2] = 70;
      }
      final out = PillowResize.resizeRgb(src, 100, 80, 224, 224);
      expect(out.length, 224 * 224 * 3);
      expect(out[0], inInclusiveRange(39, 41));
      expect(out[1], inInclusiveRange(159, 161));
      expect(out[2], inInclusiveRange(69, 71));
    });

    test('TtaBuilder produces 6 views of 224x224x3 with brightness scaling', () {
      final src = Uint8List(224 * 224 * 3);
      for (var i = 0; i < src.length; i += 3) {
        src[i] = 100;
        src[i + 1] = 100;
        src[i + 2] = 100;
      }
      final views = TtaBuilder.buildBatch(src, 224, 224, size: 224);
      expect(views.length, 6);
      for (final v in views) {
        expect(v.length, 224 * 224 * 3);
      }
      // View 6 is brightness * 1.10 -> 110
      expect(views[5][0], closeTo(110.0, 1.0));
    });

    test('GradCam computes normalized 7x7 heatmap in [0, 1]', () {
      final kernel = List.generate(
        1280,
        (c) => [c == 0 ? 1.0 : 0.0, 0.0, 0.0, 0.0],
      );
      final cam = GradCam(kernel);
      final conv = Float32List(7 * 7 * 1280);
      conv[0] = 5.0; // pixel (0,0) channel 0
      conv[1280] = 10.0; // pixel (0,1) channel 0 (max)

      final heatmap = cam.compute7x7(
        convFeatures: conv,
        view1Probs: [0.8, 0.1, 0.05, 0.05],
        predictedClass: 0,
      );
      expect(heatmap.length, 49);
      expect(heatmap[1], closeTo(1.0, 1e-4));
      expect(heatmap[0], closeTo(0.5, 1e-4));
      for (final v in heatmap) {
        expect(v, inInclusiveRange(0.0, 1.0));
      }
    });
  });
}

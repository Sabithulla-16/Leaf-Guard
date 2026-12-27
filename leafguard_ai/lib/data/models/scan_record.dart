import 'dart:convert';
import 'package:intl/intl.dart';

class ScanRecord {
  final String id;
  final String reportId;
  final int createdAt; // millisecondsSinceEpoch
  final String source; // 'camera' | 'gallery'
  final String filename;
  final int width;
  final int height;
  final String disease; // raw class name e.g. Tomato___Early_blight
  final double confidence; // 0.0 - 1.0
  final List<double> probs; // 4 probabilities
  final double affectedPct; // 0.0 - 100.0
  final String severity; // Healthy / Trace | Low | Medium | High
  final bool lowConfidence;
  final String originalPath;
  final String processedPath;
  final String thumbPath;
  final String modelName;
  final String modelVersion;

  const ScanRecord({
    required this.id,
    required this.reportId,
    required this.createdAt,
    required this.source,
    required this.filename,
    required this.width,
    required this.height,
    required this.disease,
    required this.confidence,
    required this.probs,
    required this.affectedPct,
    required this.severity,
    required this.lowConfidence,
    required this.originalPath,
    required this.processedPath,
    required this.thumbPath,
    required this.modelName,
    required this.modelVersion,
  });

  bool get isHealthy => disease == 'Tomato___healthy';

  DateTime get createdDate => DateTime.fromMillisecondsSinceEpoch(createdAt);

  Map<String, dynamic> toMap() => {
        'id': id,
        'report_id': reportId,
        'created_at': createdAt,
        'source': source,
        'filename': filename,
        'width': width,
        'height': height,
        'disease': disease,
        'confidence': confidence,
        'probs_json': jsonEncode(probs),
        'affected_pct': affectedPct,
        'severity': severity,
        'low_confidence': lowConfidence ? 1 : 0,
        'original_path': originalPath,
        'processed_path': processedPath,
        'thumb_path': thumbPath,
        'model_name': modelName,
        'model_version': modelVersion,
      };

  factory ScanRecord.fromMap(Map<String, dynamic> map) {
    final decoded = jsonDecode(map['probs_json'] as String) as List<dynamic>;
    return ScanRecord(
      id: map['id'] as String,
      reportId: map['report_id'] as String,
      createdAt: map['created_at'] as int,
      source: map['source'] as String,
      filename: map['filename'] as String,
      width: map['width'] as int,
      height: map['height'] as int,
      disease: map['disease'] as String,
      confidence: (map['confidence'] as num).toDouble(),
      probs: decoded.map((e) => (e as num).toDouble()).toList(),
      affectedPct: (map['affected_pct'] as num).toDouble(),
      severity: map['severity'] as String,
      lowConfidence: (map['low_confidence'] as int) == 1,
      originalPath: map['original_path'] as String,
      processedPath: map['processed_path'] as String,
      thumbPath: map['thumb_path'] as String,
      modelName: map['model_name'] as String,
      modelVersion: map['model_version'] as String,
    );
  }

  /// Generates a report ID in format `LG-YYYYMMDD-XXXX`.
  static String generateReportId(DateTime dt, String uniqueId) {
    final datePart = DateFormat('yyyyMMdd').format(dt);
    final suffix = uniqueId
        .replaceAll('-', '')
        .toUpperCase()
        .padRight(4, '0')
        .substring(0, 4);
    return 'LG-$datePart-$suffix';
  }
}

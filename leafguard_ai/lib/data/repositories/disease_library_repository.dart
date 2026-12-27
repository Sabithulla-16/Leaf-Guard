import 'dart:convert';
import 'package:flutter/services.dart';
import '../../core/config.dart';

class DiseaseCondition {
  final String id;
  final String name;
  final String scientificName;
  final String colorHex;
  final String imageAsset;
  final String summary;
  final List<String> symptoms;
  final List<String> causesAndConditions;
  final List<String> prevention;
  final List<String> management;
  final String whenToSeekHelp;

  const DiseaseCondition({
    required this.id,
    required this.name,
    required this.scientificName,
    required this.colorHex,
    required this.imageAsset,
    required this.summary,
    required this.symptoms,
    required this.causesAndConditions,
    required this.prevention,
    required this.management,
    required this.whenToSeekHelp,
  });

  factory DiseaseCondition.fromJson(Map<String, dynamic> json) {
    return DiseaseCondition(
      id: json['id'] as String,
      name: json['name'] as String,
      scientificName: json['scientific_name'] as String,
      colorHex: json['color_hex'] as String,
      imageAsset: json['image_asset'] as String,
      summary: json['summary'] as String,
      symptoms: (json['symptoms'] as List<dynamic>).cast<String>(),
      causesAndConditions:
          (json['causes_and_conditions'] as List<dynamic>).cast<String>(),
      prevention: (json['prevention'] as List<dynamic>).cast<String>(),
      management: (json['management'] as List<dynamic>).cast<String>(),
      whenToSeekHelp: json['when_to_seek_help'] as String,
    );
  }

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        scientificName.toLowerCase().contains(q) ||
        summary.toLowerCase().contains(q) ||
        symptoms.any((s) => s.toLowerCase().contains(q)) ||
        prevention.any((s) => s.toLowerCase().contains(q));
  }
}

class DiseaseLibraryData {
  final List<DiseaseCondition> conditions;
  final List<String> didYouKnow;

  const DiseaseLibraryData({
    required this.conditions,
    required this.didYouKnow,
  });

  DiseaseCondition? byId(String id) {
    for (final c in conditions) {
      if (c.id == id) return c;
    }
    return null;
  }
}

class DiseaseLibraryRepository {
  DiseaseLibraryData? _cache;

  Future<DiseaseLibraryData> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString(AppConfig.diseaseLibraryAssetPath);
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final conditions = (map['conditions'] as List<dynamic>)
        .map((e) => DiseaseCondition.fromJson(e as Map<String, dynamic>))
        .toList();
    final tips = (map['did_you_know'] as List<dynamic>).cast<String>();
    _cache = DiseaseLibraryData(conditions: conditions, didYouKnow: tips);
    return _cache!;
  }
}

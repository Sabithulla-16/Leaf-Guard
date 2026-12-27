/// Central configuration constants for LeafGuard AI.
class AppConfig {
  AppConfig._();

  static const String appName = 'LeafGuard AI';
  static const String appVersion = '1.0.0';

  // ML Pipeline Constants (must match Python reference)
  static const int inputSize = 224;
  static const int ttaViews = 6;
  static const double lowConfidenceThreshold = 0.75;
  static const double minLeafFraction = 0.08;
  static const double camGate = 0.22;
  static const int analysisSize = 256;

  // Severity thresholds (%)
  static const double severityTraceMax = 5.0;
  static const double severityLowMax = 15.0;
  static const double severityMediumMax = 35.0;

  // Model metadata
  static const String modelName = 'EfficientNetB0';
  static const String modelVersion = '1.0.0';
  static const String modelAssetPath = 'assets/model/leafguard_effnetb0.tflite';
  static const String classNamesAssetPath = 'assets/model/class_names.json';
  static const String headWeightsAssetPath = 'assets/model/head_weights.json';
  static const String diseaseLibraryAssetPath = 'assets/library/disease_library.json';

  static const List<String> expectedClassNames = [
    'Tomato___healthy',
    'Tomato___Early_blight',
    'Tomato___Late_blight',
    'Tomato___Leaf_Mold',
  ];

  // Required UI wording & disclaimers (Spec Overrides)
  static const String stage1Label =
      'Disease Classification — EfficientNetB0 (6-view test-time augmentation)';
  static const String stage2Label =
      'Affected Region Estimation — Grad-CAM + HSV';
  static const String stage3Label = 'Severity Assessment';

  static const String affectedAreaMethodNote =
      "Suspected affected regions, estimated with colour analysis guided by the model's attention map. This is an estimate, not trained pixel-level segmentation.";

  static const String lowConfidenceBanner =
      'Uncertain result — retake on a plain background';

  static const String disclaimerText =
      'LeafGuard AI gives an estimate to support decisions. It is not a professional diagnosis. Consult a local agricultural extension officer for treatment.';

  static const String modelPerformanceLab =
      'PlantVillage lab images: 95.0% (6-view TTA; 92.8% single view)';
  static const String modelPerformanceReal =
      'Real-world photos (PlantDoc): 66.7%';
  static const String modelPerformanceNote =
      'Accuracy is lower on real-world photos. Use a single leaf, plain background, good light.';

  static String formatDiseaseName(String rawClass) {
    switch (rawClass) {
      case 'Tomato___healthy':
        return 'Healthy';
      case 'Tomato___Early_blight':
        return 'Early Blight';
      case 'Tomato___Late_blight':
        return 'Late Blight';
      case 'Tomato___Leaf_Mold':
        return 'Leaf Mold';
      default:
        return rawClass.replaceAll('___', ' - ').replaceAll('_', ' ');
    }
  }

  static String severityLevel(double pct) {
    if (pct < severityTraceMax) return 'Healthy / Trace';
    if (pct < severityLowMax) return 'Low';
    if (pct < severityMediumMax) return 'Medium';
    return 'High';
  }
}

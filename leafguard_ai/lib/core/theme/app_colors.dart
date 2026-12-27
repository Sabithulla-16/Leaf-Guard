import 'package:flutter/material.dart';

/// Botanical Emerald design tokens.
class AppColors {
  AppColors._();

  // Brand & Core Palette
  static const Color deepForest = Color(0xFF123B2A);
  static const Color botanicalGreen = Color(0xFF1F7A4D);
  static const Color freshEmerald = Color(0xFF35A86B);
  static const Color softLime = Color(0xFFB8D986);
  static const Color softLimeDark = Color(0xFF5A8A2D);

  // Light surfaces & text
  static const Color warmWhite = Color(0xFFF7F9F4);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color charcoal = Color(0xFF26332C);
  static const Color mutedSage = Color(0xFF82958A);
  static const Color borderGreen = Color(0xFFE2EAE2);

  // Dark surfaces & text
  static const Color darkBackground = Color(0xFF0E241A);
  static const Color darkCard = Color(0xFF173628);
  static const Color darkBorder = Color(0xFF274D3B);
  static const Color darkTextPrimary = Color(0xFFEBF3EE);
  static const Color darkTextSecondary = Color(0xFFA3B8AC);

  // Disease semantic colors
  static const Color diseaseHealthy = Color(0xFF269B62);
  static const Color diseaseEarlyBlight = Color(0xFFE5A23C);
  static const Color diseaseLateBlight = Color(0xFFD96858);
  static const Color diseaseLeafMold = Color(0xFF9270BD);

  // Severity colors
  static const Color severityTrace = diseaseHealthy;
  static const Color severityLow = softLimeDark;
  static const Color severityMedium = diseaseEarlyBlight;
  static const Color severityHigh = diseaseLateBlight;

  static Color forDisease(String rawClass) {
    switch (rawClass) {
      case 'Tomato___healthy':
        return diseaseHealthy;
      case 'Tomato___Early_blight':
        return diseaseEarlyBlight;
      case 'Tomato___Late_blight':
        return diseaseLateBlight;
      case 'Tomato___Leaf_Mold':
        return diseaseLeafMold;
      default:
        return botanicalGreen;
    }
  }

  static Color forSeverity(String severity) {
    switch (severity) {
      case 'Healthy / Trace':
        return severityTrace;
      case 'Low':
        return severityLow;
      case 'Medium':
        return severityMedium;
      case 'High':
        return severityHigh;
      default:
        return botanicalGreen;
    }
  }
}

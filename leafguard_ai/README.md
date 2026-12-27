# LeafGuard AI

Fully offline AI-powered tomato leaf disease detection and severity estimation mobile application built with Flutter and TensorFlow Lite (LiteRT).

## Features
- **On-Device Disease Classification:** EfficientNetB0 with 6-view Test-Time Augmentation (Healthy, Early Blight, Late Blight, Leaf Mold).
- **Affected Region Estimation:** Grad-CAM-guided HSV color analysis using OpenCV (`opencv_dart`), producing an affected-area percentage, severity level (`Healthy / Trace`, `Low`, `Medium`, `High`), and visual overlay.
- **100% Offline:** No backend, no account, and no internet connection required for inference, disease library, scan history, or PDF reports.
- **Scan History & PDF Reports:** Local SQLite storage with search, filtering, date grouping, and shareable PDF report generation.

## Setup & Model Export
1. Export the Keras model to TFLite float32 and generate the Python parity baseline:
   ```bash
   python tools/convert_model.py
   python tools/reference_run.py
   ```
2. Install Flutter dependencies and run tests:
   ```bash
   flutter pub get
   flutter analyze
   flutter test
   ```
3. Build release APK:
   ```bash
   flutter build apk --release
   ```

## Documentation
- [Architecture](docs/ARCHITECTURE.md)
- [Parity Report](docs/PARITY.md)
- [Known Limitations](docs/KNOWN_LIMITATIONS.md)
- [Asset Attribution](assets/ATTRIBUTION.md)

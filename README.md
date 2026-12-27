<div align="center">
  <img src="leafguard_ai/assets/images/app_icon.png" alt="LeafGuard AI App Icon" width="128" height="128" />

  <h1>LeafGuard AI</h1>

  <p>
    <strong>100% Offline Tomato Leaf Disease Detection &amp; Severity Estimation</strong>
  </p>

  <p>
    <a href="https://github.com/Sabithulla-16/Leaf-Guard/releases/download/v1.0.0/LeafGuard-AI-v1.0.0.apk">
      <img src="https://img.shields.io/badge/Download-APK%20v1.0.0-123B2A?style=for-the-badge&logo=android&logoColor=white" alt="Download APK v1.0.0" />
    </a>
    <img src="https://img.shields.io/badge/Flutter-3.41+-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/badge/Dart-3.11+-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart" />
    <img src="https://img.shields.io/badge/LiteRT-TFLite%20Float32-FF6F00?style=for-the-badge&logo=tensorflow&logoColor=white" alt="LiteRT / TFLite" />
    <img src="https://img.shields.io/badge/OpenCV-DartCV4-5C3EE8?style=for-the-badge&logo=opencv&logoColor=white" alt="OpenCV" />
    <img src="https://img.shields.io/badge/Python-3.10+-3776AB?style=for-the-badge&logo=python&logoColor=white" alt="Python" />
    <img src="https://img.shields.io/badge/Offline-100%25-2E7D32?style=for-the-badge" alt="100% Offline" />
    <img src="https://img.shields.io/badge/Android-API%2026+-3DDC84?style=for-the-badge&logo=android&logoColor=white" alt="Android API 26+" />
  </p>

  <p>
    <a href="#about">About</a> &bull;
    <a href="#key-features">Features</a> &bull;
    <a href="#architecture--how-it-works">Architecture</a> &bull;
    <a href="#performance--parity">Performance</a> &bull;
    <a href="#installation--apk-download">Download APK</a> &bull;
    <a href="#local-setup--development">Local Setup</a> &bull;
    <a href="#repository-structure">Structure</a>
  </p>
</div>

---

## About

**LeafGuard AI** is an end-to-end, fully offline plant pathology assistant designed for **tomato leaf disease classification and affected-area severity estimation**. Built for farmers, gardeners, students, and researchers who need reliable decision support without internet access or cloud servers, the project combines:

- A **Python / TensorFlow reference implementation** (`app.py`, `severity.py`, `train.py`) for model training, experimentation, and TFLite export.
- A production **Flutter + TensorFlow Lite (LiteRT) Android mobile application** (`leafguard_ai/`) that runs the entire ML + computer vision pipeline **directly on-device**.

When you capture or upload a tomato leaf photo, LeafGuard AI returns:
1. **Disease Classification:** `Healthy`, `Early Blight`, `Late Blight`, or `Leaf Mold` using EfficientNetB0 with **6-view Test-Time Augmentation (TTA)**.
2. **Prediction Confidence:** Mean softmax probability across the 6 augmented views (with a low-confidence warning below `75%`).
3. **Suspected Affected-Region Overlay:** Exact analytic **Grad-CAM** guided HSV color analysis powered by **OpenCV**.
4. **Affected Leaf Area % & Severity Band:** `Healthy / Trace` (`< 5%`), `Low` (`5–15%`), `Medium` (`15–35%`), or `High` (`≥ 35%`).
5. **Offline History, Disease Library & PDF Reports:** Persistent SQLite scan logs, offline care guidance, and shareable PDF reports.

> **Disclaimer:** Classification confidence and affected-area percentage are separate measurements. LeafGuard AI is intended for educational and decision-support purposes only and is not a substitute for professional agricultural diagnosis.

---

## Key Features

- **100% On-Device & Offline:** Zero internet dependency, zero cloud uploads, zero API keys — inference, computer vision, history, and PDF generation all execute locally.
- **6-View Test-Time Augmentation (TTA):** Stabilizes predictions across original, horizontal/vertical flips, 90° CCW rotation, 8% zoom crop, and brightness adjustment.
- **Exact Analytic Grad-CAM (Path A):** Computes activation maps directly from the exported `top_activation` (`7×7×1280`) feature tensor and classification head weights (`head_weights.json`) without requiring `GradientTape` on mobile (`Pearson r = 1.000000`).
- **Shadow-Normalized OpenCV Severity Pipeline:** Bilateral denoising, LAB CLAHE illumination equalization, HSV/Excess-Green leaf masking, glare rejection, non-leaf guard (`< 8%` frame area), and contour overlay rendering.
- **9 Complete Mobile Screens:**
  - **Home:** Quick Scan/Gallery actions, Supported Conditions cards, Recent Activity, and offline plant-care tips.
  - **Leaf Scanner:** Live CameraX viewfinder with framing guide, flash toggle, gallery picker, and permission recovery.
  - **Image Preview:** Fullscreen zoomable preview with EXIF-aware resolution, brightness, and Laplacian sharpness checks.
  - **AI Analysis:** Live stage-by-stage progress stream (EfficientNetB0 6-view TTA → Grad-CAM + HSV → Severity) plus non-leaf rejection.
  - **Analysis Results:** Original vs. Analyzed overlay toggle, separate Confidence and Affected Area cards, low-confidence warning banner (`< 75%`), recommendations, and save-to-history prompt.
  - **Disease Library & Detail:** Searchable offline guide (`disease_library.json`) with symptoms, favorable conditions, prevention, and management tips.
  - **Scan History:** SQLite-backed list with Today/Yesterday/Earlier grouping, stats, disease filter chips, search, and delete with file cleanup.
  - **Scan Details:** Instant load from SQLite without re-running inference, offline PDF report generation (`pdf`), and native sharing (`share_plus`).
  - **Profile & Settings:** Local profile name, Light/Dark/System theme, Model Performance summary, real storage usage, Clear History, and attribution.

---

## Architecture & How It Works

LeafGuard AI executes **two parallel on-device pipelines** with verified preprocessing parity between Python and Dart:

```mermaid
flowchart LR
    A["Input Image\n(EXIF-baked RGB)"] --> B["Pillow-Compatible\nBicubic Resize (224x224)\nKeys a = -0.5"]
    A --> F["OpenCV Pipeline (256x256)\nBilateral Filter -> LAB CLAHE -> RGB->HSV"]

    B --> C["6-View TTA\nOrig · H-Flip · V-Flip\nRot90 CCW · 8% Zoom · Bright x1.10"]
    C --> D["EfficientNetB0\n(TFLite float32, 0-255 RGB)"]
    D --> E["Mean Softmax Probs\nClass & Confidence"]
    D --> G["View-1 top_activation\n(7x7x1280)"]

    G --> H["Analytic Grad-CAM\n(head_weights.json 1280x4)"]
    H --> I["Leaf Mask & Healthy Mask\nGlare Rejection + 8% Leaf Guard"]
    F --> I
    I --> J["Grad-CAM >= 0.22 OR Strong Lesion\nMorph Open 3x3 · Despeckle >= 15 px"]
    J --> K["Affected Area %\nSeverity Band + Red/Contour Overlay"]
```

### App Architecture (`leafguard_ai/lib/`)

| Layer | Directory | Responsibilities |
|---|---|---|
| **Core** | `lib/core/` | App configuration, Botanical Emerald theme, `go_router` navigation, Riverpod providers, offline PDF report service (`report_service.dart`), shared widgets |
| **Data** | `lib/data/` | SQLite v1 database (`DatabaseHelper`, `ScanRepository`), `PreferencesService`, offline `DiseaseLibraryRepository`, `ScanRecord` model |
| **ML / CV** | `lib/ml/` | `image_io.dart` (EXIF baking), `pillow_resize.dart` (Keys bicubic `a=-0.5`), `tta.dart` (6 views), `tflite_service.dart` (LiteRT), `gradcam.dart` (Path A), `severity.dart` (`opencv_dart`), `analysis_pipeline.dart` |
| **Features** | `lib/features/` | 9 screens across Home, Scanner, Preview, Analysis, Results, Library, History, Scan Details, and Profile |

### Pipeline Details

1. **Input Preprocessing (`image_io.dart`, `pillow_resize.dart`)**
   - Decodes image bytes and bakes EXIF orientation so rotated camera photos are upright.
   - Implements a separable **Keys bicubic resampler (`a = -0.5`)** with support widened by the downscale factor, matching Pillow's antialiased `Image.resize((224, 224))`.
   - Passes `float32` RGB values in `[0, 255]` directly into EfficientNetB0 (normalization layers are embedded in the model).
2. **6-View Test-Time Augmentation (`tta.dart`)**
   - Averages softmax probabilities over: Original, Horizontal Flip, Vertical Flip, 90° CCW Rotation, 8% Margin Crop + Resize, and Brightness ×1.10.
3. **Analytic Grad-CAM (`gradcam.dart`)**
   - Because the Keras classification head is `GlobalAveragePooling2D → Dropout(0.35) → Dense(4, softmax)`, `tools/convert_model.py` exports a multi-output TFLite model returning both `probs [1, 4]` and `conv_features [1, 7, 7, 1280]` alongside `head_weights.json` (`[1280, 4]`), enabling exact analytic Grad-CAM on-device (`Pearson r = 1.000000`).
4. **Severity Estimation (`severity.dart`)**
   - Ports `severity.py` 1:1 using `opencv_dart` (`dartcv4`).
   - Rejects non-leaf/blank images if the detected leaf mask occupies `< 8%` of the `256×256` frame.
   - Severity bands: `< 5%` **Healthy / Trace**, `5–15%` **Low**, `15–35%` **Medium**, `≥ 35%` **High**.

---

## Performance & Parity

| Metric | Result |
|---|---|
| **Backbone** | EfficientNetB0 (4 tomato classes, `15.35 MB` TFLite float32) |
| **PlantVillage (lab images)** | **95.0%** (6-view TTA) / **92.78%** (single view) |
| **PlantDoc (real-world photos)** | **66.67%** |
| **TFLite vs Keras `Max \|Δprob\|`** | `1.192e-06` *(target `< 1e-3`)* ✅ |
| **TFLite vs Keras `Max \|Δconv\|`** | `3.469e-05` *(target `< 1e-2`)* ✅ |
| **Analytic Grad-CAM vs `GradientTape`** | `Pearson r = 1.000000` *(target `> 0.99`)* ✅ |

For full parity details across 14 reference PlantDoc images, see [`leafguard_ai/docs/PARITY.md`](leafguard_ai/docs/PARITY.md).

---

## Installation & APK Download

A pre-built **Android Release APK** (`v1.0.0`, `minSdk 26` / Android 8.0+) is included in this repository via **Git LFS**:

- **Direct Release Download:** [LeafGuard-AI-v1.0.0.apk (v1.0.0)](https://github.com/Sabithulla-16/Leaf-Guard/releases/download/v1.0.0/LeafGuard-AI-v1.0.0.apk) (~137 MB)
- **Release Page:** [GitHub Releases](https://github.com/Sabithulla-16/Leaf-Guard/releases/tag/v1.0.0)
- **Repository Copy (Git LFS):** [`releases/LeafGuard-AI-v1.0.0.apk`](releases/LeafGuard-AI-v1.0.0.apk)

### Install via Phone Browser
1. Download [`LeafGuard-AI-v1.0.0.apk`](https://github.com/Sabithulla-16/Leaf-Guard/releases/download/v1.0.0/LeafGuard-AI-v1.0.0.apk) from the [v1.0.0 Release](https://github.com/Sabithulla-16/Leaf-Guard/releases/tag/v1.0.0) page on your Android device.
2. Open the downloaded APK and allow **Install unknown apps** for your browser/file manager if prompted.
3. Launch **LeafGuard AI** — no internet connection is required after installation.

### Install via ADB
```bash
git lfs pull
adb devices
adb install -r releases/LeafGuard-AI-v1.0.0.apk
```
*(On Xiaomi/POCO/MIUI devices, enable **Developer options → Install via USB** if prompted.)*

---

## Local Setup & Development

### Prerequisites
- **Flutter** `3.41.2+` (Dart `3.11.0+`)
- **Android SDK** (API 35/36) & **Android NDK** `27.0.12077973`
- **Python** `3.10+` *(optional — only needed for training, Gradio demo, or re-exporting TFLite)*
- **Git LFS** *(if cloning the pre-built APK)*

### 1. Clone the Repository
```bash
git clone https://github.com/Sabithulla-16/Leaf-Guard.git
cd Leaf-Guard
git lfs pull   # optional: downloads the pre-built APK
```

### 2. Run / Build the Flutter Android App (`leafguard_ai/`)
```bash
cd leafguard_ai
flutter pub get

# Static analysis & unit/widget tests
flutter analyze
flutter test test/unit test/widget test/widget_test.dart

# Build release APK
flutter build apk --release
```
The compiled APK will be generated at:
```text
leafguard_ai/build/app/outputs/flutter-apk/app-release.apk
```

To install directly to a connected device:
```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

### 3. Run the Python Reference Pipeline *(Optional)*
```bash
# Create & activate a virtual environment
python -m venv .venv
# Windows (PowerShell):
.\.venv\Scripts\Activate.ps1
# Linux / macOS:
# source .venv/bin/activate

pip install -r requirements.txt

# Launch the Gradio reference web demo (requires a trained .keras model in outputs/)
python app.py

# Test the standalone OpenCV severity estimator on a leaf image
python severity.py path/to/leaf.jpg

# Train EfficientNetB0 from scratch
python download_dataset.py
python train.py

# Re-export Keras -> multi-output TFLite + head_weights.json + parity check
python leafguard_ai/tools/convert_model.py
```

---

## Repository Structure

```text
Leaf-Guard/
├── app.py                          # Python Gradio reference demo (6-view TTA + Grad-CAM + HSV)
├── severity.py                     # Python OpenCV Grad-CAM + shadow-normalized HSV module
├── train.py                        # EfficientNetB0 training & evaluation script
├── download_dataset.py             # Dataset downloader
├── requirements.txt                # Python dependencies
├── releases/
│   └── LeafGuard-AI-v1.0.0.apk     # Pre-built Android release APK (tracked with Git LFS)
└── leafguard_ai/                   # Flutter Android application
    ├── lib/
    │   ├── core/                   # Config, theme, GoRouter, Riverpod, PDF/share service
    │   ├── data/                   # SQLite DB, ScanRepository, Preferences, DiseaseLibrary
    │   ├── ml/                     # On-device Dart ML pipeline (Resize, TTA, LiteRT, Grad-CAM, OpenCV)
    │   └── features/               # 9 application screens
    ├── assets/
    │   ├── model/                  # leafguard_effnetb0.tflite, head_weights.json, class_names.json
    │   ├── library/                # Offline disease_library.json
    │   ├── images/                 # App icon & UI condition imagery
    │   ├── fonts/                  # Bundled Inter & Manrope fonts (SIL OFL 1.1)
    │   └── ATTRIBUTION.md
    ├── android/ & ios/             # Native platform configurations
    ├── tools/
    │   ├── convert_model.py        # Keras -> multi-output TFLite exporter + parity check
    │   ├── reference_run.py        # Python reference baseline generator
    │   └── parity/expected.json    # Verified baseline metrics
    ├── test/                       # Unit, widget, and parity tests
    └── docs/                       # ARCHITECTURE.md, PARITY.md, KNOWN_LIMITATIONS.md
```

*(Training outputs, raw datasets, test/scratch images, and presentation files are intentionally excluded from version control.)*

---

## Known Limitations

- **Real-world accuracy:** `66.67%` on real-world PlantDoc photos vs. `95.0%` on lab PlantVillage images. For best results, photograph a single tomato leaf against a plain background in even natural light.
- **Estimate-only segmentation:** Highlighted regions are produced via Grad-CAM-guided HSV analysis, not pixel-level supervised segmentation.
- **Supported classes:** Covers 4 tomato leaf conditions (`Healthy`, `Early Blight`, `Late Blight`, `Leaf Mold`). Non-tomato leaves and other pests/deficiencies are out of scope.
- **iOS testing:** iOS project files are included, but compilation and device testing require macOS + Xcode.

See [`leafguard_ai/docs/KNOWN_LIMITATIONS.md`](leafguard_ai/docs/KNOWN_LIMITATIONS.md) for more details.

---

## Attribution

- **Dataset Imagery:** Sample tomato leaf photos are from the [PlantDoc Dataset](https://github.com/pratikkayal/PlantDoc-Dataset) (CC BY 4.0) by Singh et al.
- **Model Backbone:** EfficientNetB0 fine-tuned on PlantVillage tomato leaf classes, deployed via TensorFlow Lite / LiteRT.
- **Typography:** **Inter** and **Manrope** bundled under the SIL Open Font License 1.1.
- See [`leafguard_ai/assets/ATTRIBUTION.md`](leafguard_ai/assets/ATTRIBUTION.md) for complete credits.

<div align="center">
  <br />
  <sub>Built with Flutter, LiteRT, OpenCV, and EfficientNetB0 by <a href="https://github.com/Sabithulla-16">Mohammed Sabithulla Sharieff</a>.</sub>
</div>

# Asset & Dataset Attribution

## PlantDoc Dataset Imagery
- **Source:** PlantDoc Dataset (https://github.com/pratikkayal/PlantDoc-Dataset)
- **Authors:** Davinder Singh, Naman Jain, Pranjali Jain, Pratik Kayal, Sudhakar Kumawat, Nipun Batra
- **License:** Creative Commons Attribution 4.0 International (CC BY 4.0)
- **Usage in LeafGuard AI:**
  - `assets/images/hero_tomato_leaf.jpg` (from `test/Tomato leaf`)
  - `assets/images/sample_healthy.jpg` (from `test/Tomato leaf`)
  - `source_materials/reference_images/*` (used for offline parity verification)

## Pretrained Model Backbone
- **Backbone:** EfficientNetB0 (fine-tuned on PlantVillage tomato leaf classes)
- **Runtime:** TensorFlow Lite / LiteRT (on-device)
- **Image Processing:** OpenCV (`opencv_dart`) + Grad-CAM-guided HSV analysis

## Bundled Typography
- **Inter** and **Manrope** (SIL Open Font License 1.1) bundled in `assets/fonts/` for offline rendering.

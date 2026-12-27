"""
tools/reference_run.py
Runs the exact Python reference pipeline (app.py + severity.py logic) on
all images in source_materials/reference_images/ and writes tools/parity/expected.json.
"""
import json
import os
import sys
from pathlib import Path

os.environ.setdefault("TF_ENABLE_ONEDNN_OPTS", "0")

import numpy as np
import tensorflow as tf
from PIL import Image, ImageEnhance, ImageOps

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "source_materials"))
from severity import analyze  # noqa: E402


def patch_keras_deserialization():
    try:
        from keras.src.initializers.initializer import Initializer

        @classmethod
        def _fc(cls, config):
            config = {
                k: v
                for k, v in config.items()
                if k not in ("input_axes", "output_axes")
            }
            return cls(**config)

        Initializer.from_config = _fc
    except Exception:
        pass

    try:
        from keras.src.layers.normalization.batch_normalization import BatchNormalization

        orig_bn_fc = BatchNormalization.from_config.__func__

        @classmethod
        def _bn_fc(cls, config):
            config = {
                k: v
                for k, v in config.items()
                if k not in ("renorm", "renorm_clipping", "renorm_momentum")
            }
            return orig_bn_fc(cls, config)

        BatchNormalization.from_config = _bn_fc
    except Exception:
        pass

    try:
        from keras.src.layers.layer import Layer

        orig_layer_fc = Layer.from_config.__func__

        @classmethod
        def _layer_fc(cls, config):
            config = {k: v for k, v in config.items() if k != "quantization_config"}
            return orig_layer_fc(cls, config)

        Layer.from_config = _layer_fc
    except Exception:
        pass


def load_model_and_classes():
    model_path = ROOT / "source_materials" / "plant_model_effnetb0.keras"
    names_path = ROOT / "source_materials" / "class_names.json"
    patch_keras_deserialization()
    model = tf.keras.models.load_model(model_path, compile=False)
    with open(names_path, "r", encoding="utf-8") as f:
        names = json.load(f)
    return model, names


def build_gradcam_model(full_model):
    backbone = next(
        (
            layer
            for layer in full_model.layers
            if isinstance(layer, tf.keras.Model)
            and ("efficientnet" in layer.name.lower() or "mobilenet" in layer.name.lower())
        ),
        None,
    )
    target_layer_name = (
        "top_activation"
        if any(l.name == "top_activation" for l in backbone.layers)
        else backbone.layers[-1].name
    )
    last_conv = backbone.get_layer(target_layer_name)
    backbone_extractor = tf.keras.Model(backbone.input, [last_conv.output, backbone.output])

    inp = tf.keras.Input(shape=(224, 224, 3))
    x = inp
    for layer in full_model.layers:
        if layer.name == backbone.name:
            break
        if isinstance(layer, tf.keras.layers.InputLayer):
            continue
        x = layer(x, training=False)

    conv_out, feat_out = backbone_extractor(x, training=False)
    head_x = feat_out
    after_backbone = False
    for layer in full_model.layers:
        if layer.name == backbone.name:
            after_backbone = True
            continue
        if after_backbone:
            head_x = layer(head_x, training=False)
    return tf.keras.Model(inp, [conv_out, head_x])


def make_tta_batch(pil_img, size=(224, 224)):
    img_224 = pil_img.resize(size)
    m = int(size[0] * 0.08)
    zoom = img_224.crop((m, m, size[0] - m, size[1] - m)).resize(size)
    views = [
        img_224,
        img_224.transpose(Image.FLIP_LEFT_RIGHT),
        img_224.transpose(Image.FLIP_TOP_BOTTOM),
        img_224.transpose(Image.ROTATE_90),
        zoom,
        ImageEnhance.Brightness(img_224).enhance(1.10),
    ]
    return np.stack([np.array(v, dtype=np.float32) for v in views], axis=0)


def compute_gradcam(gradcam_model, img_224_float, class_idx):
    tensor = tf.convert_to_tensor(img_224_float[None], dtype=tf.float32)
    with tf.GradientTape() as tape:
        conv_outputs, predictions = gradcam_model(tensor, training=False)
        loss = predictions[:, class_idx]
    grads = tape.gradient(loss, conv_outputs)
    pooled_grads = tf.reduce_mean(grads, axis=(0, 1, 2))
    heatmap = tf.reduce_sum(conv_outputs[0] * pooled_grads, axis=-1)
    return (tf.maximum(heatmap, 0) / (tf.reduce_max(heatmap) + 1e-8)).numpy()


def main():
    ref_dir = ROOT / "source_materials" / "reference_images"
    out_path = ROOT / "tools" / "parity" / "expected.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    exts = {".jpg", ".jpeg", ".png"}
    images = sorted([p for p in ref_dir.iterdir() if p.is_file() and p.suffix.lower() in exts])
    if not images:
        raise SystemExit(f"No reference images found in {ref_dir}")

    model, names = load_model_and_classes()
    gradcam_model = build_gradcam_model(model)

    results = []
    for p in images:
        pil = ImageOps.exif_transpose(Image.open(p)).convert("RGB")
        w, h = pil.size
        rgb = np.array(pil, dtype=np.uint8)

        tta_batch = make_tta_batch(pil, size=(224, 224))
        probs_views = model.predict(tta_batch, verbose=0)
        mean_probs = np.mean(probs_views, axis=0)
        idx = int(mean_probs.argmax())
        raw_label = names[idx]
        conf = float(mean_probs[idx])

        cam_7x7 = compute_gradcam(gradcam_model, tta_batch[0], idx)
        pct, lvl, _, _ = analyze(
            rgb,
            gradcam_7x7=cam_7x7,
            is_healthy_pred=(raw_label == "Tomato___healthy"),
        )

        entry = {
            "filename": p.name,
            "width": w,
            "height": h,
            "tta_mean_probs": [float(x) for x in mean_probs],
            "predicted_index": idx,
            "predicted_class": raw_label,
            "confidence": conf,
            "gradcam_7x7": [[float(v) for v in row] for row in cam_7x7],
            "affected_pct": float(pct),
            "severity": lvl,
        }
        results.append(entry)
        print(
            f"{p.name:40s} {w}x{h:4d} -> {raw_label:22s} conf={conf:.4f} area={pct:5.1f}% ({lvl})"
        )

    with open(out_path, "w", encoding="utf-8") as f:
        json.dump({"class_names": names, "images": results}, f, indent=2)
    print(f"\nWrote {len(results)} entries to {out_path}")


if __name__ == "__main__":
    main()

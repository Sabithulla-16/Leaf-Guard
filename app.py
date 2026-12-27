"""
app.py - Gradio demo: upload a leaf -> EfficientNetB0 (TTA) disease, confidence, Grad-CAM+HSV severity & overlay.
Run:  python app.py      (needs outputs_effnet/plant_model_effnetb0.keras + class_names.json)
"""
import json
import os
import gradio as gr
import numpy as np
import tensorflow as tf
from PIL import Image, ImageEnhance

from severity import analyze


def load_model_and_classes():
    candidates = [
        ("outputs_effnet/plant_model_effnetb0.keras", "outputs_effnet/class_names.json"),
        ("outputs/plant_model_effnetb0.keras", "outputs/class_names.json"),
        ("outputs/plant_model.keras", "outputs/class_names.json"),
    ]
    for model_p, names_p in candidates:
        if os.path.exists(model_p) and os.path.exists(names_p):
            mdl = tf.keras.models.load_model(model_p, compile=False)
            with open(names_p, "r", encoding="utf-8") as f:
                cls_names = json.load(f)
            print(f"Loaded model: {model_p}")
            return mdl, cls_names
    raise FileNotFoundError(
        "Model not found. Place plant_model_effnetb0.keras and class_names.json in outputs_effnet/ or outputs/."
    )


def build_gradcam_model(full_model):
    """Builds sub-graph returning (last_conv_feature_maps, final_predictions) for EfficientNetB0/MobileNetV2."""
    backbone = next(
        (
            layer for layer in full_model.layers
            if isinstance(layer, tf.keras.Model)
            and ("efficientnet" in layer.name.lower() or "mobilenet" in layer.name.lower())
        ),
        None,
    )
    if backbone is None:
        return None

    target_layer_name = (
        "top_activation"
        if any(l.name == "top_activation" for l in backbone.layers)
        else backbone.layers[-1].name
    )
    last_conv = backbone.get_layer(target_layer_name)
    backbone_extractor = tf.keras.Model(backbone.input, [last_conv.output, backbone.output])

    inp = tf.keras.Input(shape=(224, 224, 3))
    conv_out, feat_out = backbone_extractor(inp, training=False)

    x = feat_out
    after_backbone = False
    for layer in full_model.layers:
        if layer.name == backbone.name:
            after_backbone = True
            continue
        if after_backbone:
            x = layer(x, training=False)

    return tf.keras.Model(inp, [conv_out, x])


MODEL, NAMES = load_model_and_classes()
GRADCAM_MODEL = build_gradcam_model(MODEL)

TIPS = {
    "early_blight": "Remove infected leaves, rotate crops, apply a recommended fungicide.",
    "late_blight": "Act fast: remove infected plants, avoid overhead watering, use fungicide.",
    "leaf_mold": "Improve ventilation, reduce humidity, remove infected foliage.",
    "healthy": "No disease detected. Keep monitoring.",
}


def tip_for(name):
    n = name.lower()
    return next((v for k, v in TIPS.items() if k in n), "Consult a local agronomist.")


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


def compute_gradcam(img_224_float, class_idx):
    if GRADCAM_MODEL is None:
        return None
    tensor = tf.convert_to_tensor(img_224_float[None], dtype=tf.float32)
    with tf.GradientTape() as tape:
        conv_outputs, predictions = GRADCAM_MODEL(tensor, training=False)
        loss = predictions[:, class_idx]
    grads = tape.gradient(loss, conv_outputs)
    pooled_grads = tf.reduce_mean(grads, axis=(0, 1, 2))
    heatmap = tf.reduce_sum(conv_outputs[0] * pooled_grads, axis=-1)
    return (tf.maximum(heatmap, 0) / (tf.reduce_max(heatmap) + 1e-8)).numpy()


def predict(img):
    if img is None:
        return "Upload a leaf image.", None

    pil_rgb = Image.fromarray(img).convert("RGB")
    rgb = np.array(pil_rgb, dtype=np.uint8)

    tta_batch = make_tta_batch(pil_rgb, size=(224, 224))
    probs = np.mean(MODEL.predict(tta_batch, verbose=0), axis=0)
    i = int(probs.argmax())
    raw_label = NAMES[i]

    cam_7x7 = compute_gradcam(tta_batch[0], i)
    pct, lvl, overlay, _ = analyze(
        rgb,
        gradcam_7x7=cam_7x7,
        is_healthy_pred=(raw_label == "Tomato___healthy"),
    )

    name = raw_label.replace("___", " - ").replace("_", " ")
    text = (
        f"Disease: {name}\n"
        f"Confidence: {probs[i]*100:.1f}%\n"
        f"Affected area: {pct}%\n"
        f"Severity: {lvl}\n"
        f"Tip: {tip_for(raw_label)}"
    )
    return text, overlay


demo = gr.Interface(
    fn=predict,
    inputs=gr.Image(type="numpy", label="Leaf image"),
    outputs=[gr.Textbox(label="Result"), gr.Image(label="Infected region (red)")],
    title="Plant Disease Detection (MX09)",
    description="EfficientNetB0 (6-view TTA) classification + Grad-CAM & HSV-based severity estimation.",
)

if __name__ == "__main__":
    demo.launch(share=os.environ.get("SHARE") == "1")  # SHARE=1 gives a public link (Colab)



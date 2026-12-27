"""
tools/convert_model.py
Inspect plant_model_effnetb0.keras, export multi-output TFLite (float32),
extract head_weights.json (Path A analytic Grad-CAM), and verify TFLite vs Keras parity.
"""
import json
import os
import shutil
from pathlib import Path

os.environ.setdefault("TF_ENABLE_ONEDNN_OPTS", "0")

import numpy as np
import tensorflow as tf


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
    except Exception as e:
        print(f"Initializer patch skipped: {e}")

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
    except Exception as e:
        print(f"BatchNormalization patch skipped: {e}")

    try:
        from keras.src.layers.core.dense import Dense

        orig_dense_fc = Dense.from_config.__func__

        @classmethod
        def _dense_fc(cls, config):
            config = {k: v for k, v in config.items() if k != "quantization_config"}
            return orig_dense_fc(cls, config)

        Dense.from_config = _dense_fc
    except Exception as e:
        print(f"Dense patch skipped: {e}")

    try:
        from keras.src.layers.layer import Layer

        orig_layer_fc = Layer.from_config.__func__

        @classmethod
        def _layer_fc(cls, config):
            config = {k: v for k, v in config.items() if k != "quantization_config"}
            return orig_layer_fc(cls, config)

        Layer.from_config = _layer_fc
    except Exception as e:
        print(f"Layer patch skipped: {e}")


def main():
    root = Path(__file__).resolve().parent.parent
    model_path = root / "source_materials" / "plant_model_effnetb0.keras"
    names_path = root / "source_materials" / "class_names.json"
    out_dir = root / "assets" / "model"
    out_dir.mkdir(parents=True, exist_ok=True)

    try:
        model = tf.keras.models.load_model(model_path, compile=False)
    except Exception as e:
        print(f"Direct load failed ({e}), applying Keras deserialization patches...")
        patch_keras_deserialization()
        model = tf.keras.models.load_model(model_path, compile=False)

    print("=== FULL MODEL LAYERS ===")
    for idx, layer in enumerate(model.layers):
        print(f"[{idx}] {layer.name} ({layer.__class__.__name__}) -> output_shape={getattr(layer, 'output_shape', 'N/A')}")

    backbone = next(
        (
            layer
            for layer in model.layers
            if isinstance(layer, tf.keras.Model)
            and ("efficientnet" in layer.name.lower() or "mobilenet" in layer.name.lower())
        ),
        None,
    )
    if backbone is None:
        raise RuntimeError("Could not find EfficientNet/MobileNet backbone layer.")

    print(f"\nBackbone: {backbone.name}, input={backbone.input_shape}, output={backbone.output_shape}")

    # Inspect head layers after backbone
    head_layers = []
    after_backbone = False
    for layer in model.layers:
        if layer.name == backbone.name:
            after_backbone = True
            continue
        if after_backbone:
            head_layers.append(layer)

    print("\n=== HEAD LAYERS ===")
    for hl in head_layers:
        print(f"  - {hl.name} ({hl.__class__.__name__}) config={hl.get_config() if hasattr(hl, 'get_config') else {}}")

    # Determine Path A vs Path B
    non_dropout_head = [l for l in head_layers if not isinstance(l, tf.keras.layers.Dropout)]
    is_path_a = (
        len(non_dropout_head) == 2
        and isinstance(non_dropout_head[0], tf.keras.layers.GlobalAveragePooling2D)
        and isinstance(non_dropout_head[1], tf.keras.layers.Dense)
        and non_dropout_head[1].units == 4
    )
    print(f"\nGrad-CAM Path: {'A (Analytic CAM)' if is_path_a else 'B (In-graph GradientTape)'}")

    target_layer_name = (
        "top_activation"
        if any(l.name == "top_activation" for l in backbone.layers)
        else backbone.layers[-1].name
    )
    last_conv = backbone.get_layer(target_layer_name)
    print(f"Target conv layer: {target_layer_name}, shape={last_conv.output.shape}")

    backbone_extractor = tf.keras.Model(
        backbone.input, [last_conv.output, backbone.output], name="backbone_extractor"
    )

    inp = tf.keras.Input(shape=(224, 224, 3), dtype=tf.float32, name="image")
    # Pass through any pre-backbone layers (e.g. augmentation, rescaling) in inference mode
    x = inp
    for layer in model.layers:
        if layer.name == backbone.name:
            break
        if isinstance(layer, tf.keras.layers.InputLayer):
            continue
        print(f"Pre-backbone layer: {layer.name} ({layer.__class__.__name__})")
        x = layer(x, training=False)

    conv_out, feat_out = backbone_extractor(x, training=False)
    head_x = feat_out
    for layer in head_layers:
        head_x = layer(head_x, training=False)

    export_model = tf.keras.Model(inp, {"probs": head_x, "conv_features": conv_out}, name="leafguard_export")

    # Save head weights if Path A
    if is_path_a:
        dense_layer = non_dropout_head[1]
        weights = dense_layer.get_weights()
        W = weights[0]  # (1280, 4)
        b = weights[1] if len(weights) > 1 else np.zeros((4,), dtype=np.float32)
        hw_path = out_dir / "head_weights.json"
        with open(hw_path, "w", encoding="utf-8") as f:
            json.dump(
                {
                    "kernel_shape": list(W.shape),
                    "kernel": W.tolist(),
                    "bias": b.tolist(),
                },
                f,
            )
        print(f"Saved head weights to {hw_path}, shape={W.shape}")

    # Convert to TFLite (float32)
    converter = tf.lite.TFLiteConverter.from_keras_model(export_model)
    converter.optimizations = []
    tflite_bytes = converter.convert()

    tflite_path = out_dir / "leafguard_effnetb0.tflite"
    tflite_path.write_bytes(tflite_bytes)
    shutil.copy2(names_path, out_dir / "class_names.json")
    print(f"Saved TFLite model to {tflite_path} ({len(tflite_bytes) / (1024*1024):.2f} MB)")

    # Parity check: TFLite vs Keras
    interpreter = tf.lite.Interpreter(model_path=str(tflite_path))
    interpreter.allocate_tensors()
    in_details = interpreter.get_input_details()
    out_details = interpreter.get_output_details()
    print("\n=== TFLITE TENSORS ===")
    print("Inputs:", [(d["name"], d["shape"].tolist(), str(d["dtype"])) for d in in_details])
    print("Outputs:", [(d["name"], d["shape"].tolist(), str(d["dtype"])) for d in out_details])

    rng = np.random.default_rng(42)
    test_img = rng.uniform(0, 255, size=(1, 224, 224, 3)).astype(np.float32)

    keras_probs = model(test_img, training=False).numpy()
    keras_export = export_model(test_img, training=False)
    keras_conv = keras_export["conv_features"].numpy()

    interpreter.set_tensor(in_details[0]["index"], test_img)
    interpreter.invoke()

    # Map outputs by shape
    tflite_probs = None
    tflite_conv = None
    for d in out_details:
        arr = interpreter.get_tensor(d["index"])
        if arr.ndim == 2 and arr.shape[-1] == 4:
            tflite_probs = arr
        elif arr.ndim == 4:
            tflite_conv = arr

    max_prob_diff = float(np.max(np.abs(keras_probs - tflite_probs)))
    max_conv_diff = float(np.max(np.abs(keras_conv - tflite_conv)))

    # Grad-CAM parity: GradientTape vs Analytic
    class_idx = int(np.argmax(keras_probs[0]))
    with tf.GradientTape() as tape:
        tensor = tf.convert_to_tensor(test_img)
        res = export_model(tensor, training=False)
        loss = res["probs"][:, class_idx]
    grads = tape.gradient(loss, res["conv_features"])
    pooled_grads = tf.reduce_mean(grads, axis=(0, 1, 2)).numpy()
    tape_cam = np.sum(keras_conv[0] * pooled_grads, axis=-1)
    tape_cam = np.maximum(tape_cam, 0) / (np.max(tape_cam) + 1e-8)

    if is_path_a:
        p = tflite_probs[0]
        g = np.array([-p[class_idx] * p[j] for j in range(4)], dtype=np.float32)
        g[class_idx] = p[class_idx] * (1.0 - p[class_idx])
        a_c = W @ g
        analytic_cam = np.sum(tflite_conv[0] * a_c, axis=-1)
        analytic_cam = np.maximum(analytic_cam, 0) / (np.max(analytic_cam) + 1e-8)
        pearson_r = float(np.corrcoef(tape_cam.flatten(), analytic_cam.flatten())[0, 1])
    else:
        pearson_r = 0.0

    print("\n=== PARITY RESULTS (TFLite vs Keras) ===")
    print(f"Max |delta prob|: {max_prob_diff:.6e} (target < 1e-3)")
    print(f"Max |delta conv|: {max_conv_diff:.6e} (target < 1e-2)")
    print(f"CAM Pearson r:    {pearson_r:.6f} (target > 0.99)")


if __name__ == "__main__":
    main()

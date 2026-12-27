"""
train.py - Train a MobileNetV2 plant-disease classifier (transfer learning).

Run in Google Colab (GPU) or locally:
    python train.py --download                      # auto-download dataset, then train
    python train.py --data_dir /path/to/PlantVillage  # use a folder you already have

Outputs (in ./outputs):
    plant_model.keras, class_names.json, training_curves.png,
    confusion_matrix.png, classification_report.txt, metrics.json
"""
import argparse, json, random, re
from pathlib import Path

import numpy as np
import tensorflow as tf
from sklearn.metrics import classification_report, confusion_matrix
from sklearn.model_selection import train_test_split
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

IMG_SIZE = 224
IMG_EXT = {".jpg", ".jpeg", ".png"}

# Default: 4 tomato classes (fast + visually distinct). Names are matched
# after normalising, so "Tomato___Early_blight" == "tomato_early_blight".
DEFAULT_CLASSES = [
    "tomato_healthy",
    "tomato_early_blight",
    "tomato_late_blight",
    "tomato_leaf_mold",
]


def norm(name: str) -> str:
    return re.sub(r"_+", "_", re.sub(r"[^a-z0-9]+", "_", name.lower())).strip("_")


def locate_class_root(root: Path) -> Path:
    """Descend into wrapper folders (e.g. 'color') until class folders appear."""
    for _ in range(4):
        subs = [d for d in root.iterdir() if d.is_dir()]
        if any(norm(d.name).startswith("tomato") or "___" in d.name for d in subs):
            return root
        if (root / "color").is_dir():
            root = root / "color"
        elif len(subs) == 1:
            root = subs[0]
        else:
            # pick the child that holds the most sub-folders
            root = max(subs, key=lambda d: sum(1 for x in d.iterdir() if x.is_dir()))
    return root


def collect(root: Path, wanted, max_per_class, seed):
    rng = random.Random(seed)
    class_dirs = {norm(d.name): d for d in root.iterdir() if d.is_dir()}
    missing = [w for w in wanted if w not in class_dirs]
    if missing:
        raise SystemExit(f"Classes not found: {missing}\nAvailable: {sorted(class_dirs)}")
    paths, labels, names = [], [], []
    for idx, w in enumerate(wanted):
        files = [p for p in class_dirs[w].iterdir() if p.suffix.lower() in IMG_EXT]
        rng.shuffle(files)
        files = files[:max_per_class]
        paths += [str(p) for p in files]
        labels += [idx] * len(files)
        names.append(class_dirs[w].name)
        print(f"  {class_dirs[w].name}: {len(files)} images")
    return np.array(paths), np.array(labels), names


def make_ds(paths, labels, batch, training):
    def load(path, label):
        img = tf.io.decode_image(tf.io.read_file(path), channels=3, expand_animations=False)
        img = tf.image.resize(img, (IMG_SIZE, IMG_SIZE))
        img.set_shape((IMG_SIZE, IMG_SIZE, 3))
        return img, label

    ds = tf.data.Dataset.from_tensor_slices((paths, labels))
    if training:
        ds = ds.shuffle(len(paths), seed=42)
    ds = ds.map(load, num_parallel_calls=tf.data.AUTOTUNE).batch(batch)
    return ds.prefetch(tf.data.AUTOTUNE)


def build_model(num_classes):
    augment = tf.keras.Sequential(
        [
            tf.keras.layers.RandomFlip("horizontal_and_vertical"),
            tf.keras.layers.RandomRotation(0.15),
            tf.keras.layers.RandomZoom(0.15),
            tf.keras.layers.RandomContrast(0.15),
        ],
        name="augmentation",
    )
    base = tf.keras.applications.MobileNetV2(
        input_shape=(IMG_SIZE, IMG_SIZE, 3), include_top=False, weights="imagenet"
    )
    base.trainable = False
    inp = tf.keras.Input((IMG_SIZE, IMG_SIZE, 3))          # raw 0-255 RGB
    x = augment(inp)                                        # active only in training
    x = tf.keras.applications.mobilenet_v2.preprocess_input(x)
    x = base(x, training=False)
    x = tf.keras.layers.GlobalAveragePooling2D()(x)
    x = tf.keras.layers.Dropout(0.3)(x)
    out = tf.keras.layers.Dense(num_classes, activation="softmax")(x)
    return tf.keras.Model(inp, out), base


def plot_curves(hist, path):
    fig, ax = plt.subplots(1, 2, figsize=(10, 4))
    ax[0].plot(hist["accuracy"], label="train"); ax[0].plot(hist["val_accuracy"], label="val")
    ax[0].set_title("Accuracy"); ax[0].set_xlabel("epoch"); ax[0].legend()
    ax[1].plot(hist["loss"], label="train"); ax[1].plot(hist["val_loss"], label="val")
    ax[1].set_title("Loss"); ax[1].set_xlabel("epoch"); ax[1].legend()
    plt.tight_layout(); plt.savefig(path, dpi=150); plt.close()


def plot_confusion(cm, names, path):
    fig, ax = plt.subplots(figsize=(6, 5))
    ax.imshow(cm, cmap="Blues")
    ax.set_xticks(range(len(names))); ax.set_yticks(range(len(names)))
    short = [n.replace("Tomato", "").strip("_") for n in names]
    ax.set_xticklabels(short, rotation=45, ha="right"); ax.set_yticklabels(short)
    for i in range(len(names)):
        for j in range(len(names)):
            ax.text(j, i, cm[i, j], ha="center", va="center",
                    color="white" if cm[i, j] > cm.max() / 2 else "black")
    ax.set_xlabel("Predicted"); ax.set_ylabel("True"); ax.set_title("Confusion matrix (test set)")
    plt.tight_layout(); plt.savefig(path, dpi=150); plt.close()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data_dir", default=None, help="PlantVillage root folder (omit with --download)")
    ap.add_argument("--download", action="store_true", help="auto-download PlantVillage from Kaggle")
    ap.add_argument("--classes", nargs="*", default=DEFAULT_CLASSES)
    ap.add_argument("--out_dir", default="outputs")
    ap.add_argument("--epochs", type=int, default=5)
    ap.add_argument("--finetune_epochs", type=int, default=3, help="0 to skip fine-tuning")
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--max_per_class", type=int, default=800)
    ap.add_argument("--seed", type=int, default=42)
    args = ap.parse_args()

    tf.keras.utils.set_random_seed(args.seed)
    out = Path(args.out_dir); out.mkdir(parents=True, exist_ok=True)

    if args.download or not args.data_dir:
        from download_dataset import get_dataset
        args.data_dir = get_dataset()
    root = locate_class_root(Path(args.data_dir))
    print("Class root:", root)
    wanted = [norm(c) for c in args.classes]
    paths, labels, names = collect(root, wanted, args.max_per_class, args.seed)

    # Stratified 70 / 15 / 15 split
    p_tr, p_tmp, y_tr, y_tmp = train_test_split(paths, labels, test_size=0.30, stratify=labels, random_state=args.seed)
    p_va, p_te, y_va, y_te = train_test_split(p_tmp, y_tmp, test_size=0.50, stratify=y_tmp, random_state=args.seed)
    print(f"Split -> train {len(p_tr)}, val {len(p_va)}, test {len(p_te)}")

    train_ds = make_ds(p_tr, y_tr, args.batch, True)
    val_ds = make_ds(p_va, y_va, args.batch, False)
    test_ds = make_ds(p_te, y_te, args.batch, False)

    model, base = build_model(len(names))
    model.compile(optimizer=tf.keras.optimizers.Adam(1e-3),
                  loss="sparse_categorical_crossentropy", metrics=["accuracy"])

    print("\n=== Phase 1: train classification head ===")
    h1 = model.fit(train_ds, validation_data=val_ds, epochs=args.epochs).history
    history = {k: list(v) for k, v in h1.items()}

    if args.finetune_epochs > 0:
        print("\n=== Phase 2: fine-tune top layers ===")
        base.trainable = True
        for layer in base.layers[:-30]:
            layer.trainable = False
        model.compile(optimizer=tf.keras.optimizers.Adam(1e-4),
                      loss="sparse_categorical_crossentropy", metrics=["accuracy"])
        h2 = model.fit(train_ds, validation_data=val_ds, epochs=args.finetune_epochs).history
        for k in history:
            history[k] += list(h2[k])

    print("\n=== Evaluation on held-out test set ===")
    probs = model.predict(test_ds)
    y_pred = probs.argmax(1)
    acc = float((y_pred == y_te).mean())
    report = classification_report(y_te, y_pred, target_names=names, digits=3)
    cm = confusion_matrix(y_te, y_pred)
    print(report); print("Test accuracy:", acc)

    model.save(out / "plant_model.keras")
    (out / "class_names.json").write_text(json.dumps(names, indent=2))
    (out / "classification_report.txt").write_text(report)
    (out / "metrics.json").write_text(json.dumps(
        {"test_accuracy": acc, "train": len(p_tr), "val": len(p_va), "test": len(p_te)}, indent=2))
    plot_curves(history, out / "training_curves.png")
    plot_confusion(cm, names, out / "confusion_matrix.png")
    print(f"\nSaved everything to {out.resolve()}")


if __name__ == "__main__":
    main()

"""
severity.py - Hybrid Grad-CAM + shadow-normalized HSV leaf disease severity estimation.

severity % = diseased pixels / leaf pixels * 100
"""
import cv2
import numpy as np

# Tunable thresholds (OpenCV HSV: H 0-179, S 0-255, V 0-255)
GREEN_LOW = np.array([38, 30, 25])
GREEN_HIGH = np.array([88, 255, 255])


def normalize_shadows(img_rgb):
    """Equalize local lighting in LAB space so shadowed green tissue stays green."""
    lab = cv2.cvtColor(img_rgb, cv2.COLOR_RGB2LAB)
    l, a, b = cv2.split(lab)
    clahe = cv2.createCLAHE(clipLimit=2.5, tileGridSize=(8, 8))
    return cv2.cvtColor(cv2.merge([clahe.apply(l), a, b]), cv2.COLOR_LAB2RGB)


def leaf_mask(img_norm, hsv):
    """Segment the primary leaf using plant hue + Excess Green (ExG), rejecting soil/hands."""
    r = img_norm[..., 0].astype(np.int16)
    g = img_norm[..., 1].astype(np.int16)
    b = img_norm[..., 2].astype(np.int16)
    exg = 2 * g - r - b

    plant_hue = (hsv[..., 0] >= 15) & (hsv[..., 0] <= 95) & (hsv[..., 1] > 25) & (hsv[..., 2] > 20)
    plant_exg = (exg > 10) & (hsv[..., 2] > 20)
    m = (plant_hue | plant_exg).astype(np.uint8) * 255

    k_close = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13))
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, k_close)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5)))

    cnts, _ = cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    out = np.zeros_like(m)
    if cnts:
        largest = max(cnts, key=cv2.contourArea)
        if cv2.contourArea(largest) > 300:
            cv2.drawContours(out, [largest], -1, 255, cv2.FILLED)
    return out


def remove_small_specks(mask, min_area=15):
    """Filter out vein noise and tiny pixel artifacts using connected-component area."""
    num_labels, labels, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=8)
    clean = np.zeros_like(mask)
    for idx in range(1, num_labels):
        if stats[idx, cv2.CC_STAT_AREA] >= min_area:
            clean[labels == idx] = 255
    return clean


def level(pct):
    if pct < 5:
        return "Healthy / Trace"
    if pct < 15:
        return "Low"
    if pct < 35:
        return "Medium"
    return "High"


def analyze(img_rgb, alpha=0.5, gradcam_7x7=None, is_healthy_pred=False):
    """
    img_rgb: uint8 RGB array.
    gradcam_7x7: optional (7, 7) normalized Grad-CAM attention heatmap from EfficientNetB0.
    is_healthy_pred: optional bool; zeroes out sub-5% lighting artifacts when predicted healthy.
    Returns (severity_pct, level, overlay_rgb, disease_mask).
    """
    img = cv2.resize(img_rgb, (256, 256))
    denoised = cv2.bilateralFilter(img, d=5, sigmaColor=35, sigmaSpace=35)
    norm_rgb = normalize_shadows(denoised)
    hsv = cv2.cvtColor(norm_rgb, cv2.COLOR_RGB2HSV)

    leaf = leaf_mask(norm_rgb, hsv)
    healthy = cv2.inRange(hsv, GREEN_LOW, GREEN_HIGH)
    glare = ((hsv[..., 1] < 20) & (hsv[..., 2] > 242)).astype(np.uint8) * 255

    hsv_candidates = cv2.bitwise_and(leaf, cv2.bitwise_not(healthy))
    hsv_candidates = cv2.bitwise_and(hsv_candidates, cv2.bitwise_not(glare))

    if gradcam_7x7 is not None:
        cam_256 = cv2.resize(gradcam_7x7, (256, 256), interpolation=cv2.INTER_CUBIC)
        cam_gate = (cam_256 >= 0.22).astype(np.uint8) * 255
        strong_lesion = (
            (((hsv[..., 0] >= 16) & (hsv[..., 0] <= 36) & (hsv[..., 1] > 45)) | (hsv[..., 2] < 65))
            & (leaf > 0)
        ).astype(np.uint8) * 255
        guided_hsv = cv2.bitwise_and(hsv_candidates, cam_gate)
        disease = cv2.bitwise_or(guided_hsv, strong_lesion)
        disease = cv2.bitwise_and(disease, cv2.bitwise_not(glare))
    else:
        disease = hsv_candidates

    disease = cv2.morphologyEx(
        disease, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    )
    disease = remove_small_specks(disease, min_area=15)

    leaf_px = max(int((leaf > 0).sum()), 1)
    pct = 100.0 * int((disease > 0).sum()) / leaf_px

    if is_healthy_pred and pct < 5.0:
        pct = 0.0
        disease[:] = 0

    overlay = img.copy()
    red = np.zeros_like(img)
    red[..., 0] = 255
    sel = disease > 0
    overlay[sel] = (alpha * red[sel] + (1 - alpha) * img[sel]).astype(np.uint8)
    cv2.drawContours(
        overlay,
        cv2.findContours(leaf, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)[0],
        -1,
        (0, 180, 255),
        1,
    )
    return round(pct, 1), level(pct), overlay, disease


if __name__ == "__main__":
    import sys
    bgr = cv2.imread(sys.argv[1])
    pct, lvl, ov, _ = analyze(cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB))
    print(f"Affected area: {pct}%  Severity: {lvl}")
    cv2.imwrite("severity_overlay.png", cv2.cvtColor(ov, cv2.COLOR_RGB2BGR))

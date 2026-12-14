#!/usr/bin/env python3
"""Cut the Forest layer pictures (assets-src/forest/<size>/<mode>-<layer>.jpg) into transparent
WebP layers for the WebGL scene (public/themes/forest/<mode>/<layer>.webp) plus a flat picture
(flat.webp) used when motion is Off. Magenta (#FF00FF) backgrounds are keyed out and de-spilled;
black backgrounds become alpha by brightness (soft layers: clouds, fog, rays).

  python3 scripts/forest-layers.py            (needs numpy, opencv-python, pillow)

The flat picture is composed with the same layer opacities as src/ui-kit/themes/scenes/forest/config.ts.
"""
import json, os, sys
import numpy as np, cv2
from PIL import Image

SRC = "assets-src/forest/phone"
OUT = "public/themes/forest"
MAGENTA = ["branch-left", "branch-right", "river", "plants-left", "plants-right"]
BLACK = ["clouds", "fog-far", "fog-near", "rays"]
# Opacity each layer is drawn with at rest (keep in sync with config.ts).
REST = {"clouds": 0.9, "fog-far": 0.75, "fog-near": 0.7, "rays": 0.45}


def load(p):
    return np.asarray(Image.open(p).convert("RGB")).astype(np.float32)


def key_magenta(rgb, keep_large=False):
    R, G, B = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    m = np.minimum(R, B) - G
    a = 1 - np.clip((m - 60) / 90.0, 0, 1)
    a = cv2.erode(a, np.ones((3, 3), np.uint8))
    if keep_large:  # drop small stray pieces that float away from the main shape
        n, lab, stats, _ = cv2.connectedComponentsWithStats((a > 0.5).astype(np.uint8), 8)
        keep = np.zeros_like(a)
        for i in range(1, n):
            if stats[i, cv2.CC_STAT_AREA] > 6000:
                keep[lab == i] = 1
        a = a * cv2.dilate(keep, np.ones((3, 3), np.uint8))
    a = cv2.GaussianBlur(a, (0, 0), 0.6)
    spill = np.maximum(0, np.minimum(R, B) - G)
    col = np.dstack([R - spill * 0.9, G, B - spill * 0.9])
    return col, a


def key_black(rgb, floor=6):
    a = np.clip((rgb.max(-1) - floor) / (255 - floor), 0, 1)
    col = np.where(a[..., None] > 0.01, np.clip(rgb / np.maximum(a[..., None], 0.04), 0, 255), 0)
    return col, a


def over(bg, c, a):
    return bg * (1 - a[..., None]) + c * a[..., None]


def save_rgba(path, c, a):
    arr = np.dstack([np.clip(c, 0, 255), np.clip(a, 0, 1) * 255]).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(path, "WEBP", quality=82, alpha_quality=92, method=5)


def main():
    report = {}
    for mode in ("light", "dark"):
        d = os.path.join(OUT, mode)
        os.makedirs(d, exist_ok=True)
        plate = load(f"{SRC}/{mode}-plate.jpg")
        Image.fromarray(plate.astype(np.uint8)).save(f"{d}/plate.webp", "WEBP", quality=84, method=5)
        flat = plate.copy()
        layers = {}
        for k in BLACK:
            p = f"{SRC}/{mode}-{k}.jpg"
            if os.path.exists(p):
                layers[k] = key_black(load(p))
        for k in MAGENTA:
            p = f"{SRC}/{mode}-{k}.jpg"
            if os.path.exists(p):
                layers[k] = key_magenta(load(p), keep_large=(k == "river"))
        for k, (c, a) in layers.items():
            save_rgba(f"{d}/{k}.webp", c, a)
        order = ["clouds", "fog-far", "rays", "river", "fog-near", "branch-left", "branch-right", "plants-left", "plants-right"]
        for k in order:
            if k in layers:
                c, a = layers[k]
                flat = over(flat, c, a * REST.get(k, 1.0))
        Image.fromarray(flat.clip(0, 255).astype(np.uint8)).save(f"{d}/flat.webp", "WEBP", quality=84, method=5)
        report[mode] = sorted(layers)
    print(json.dumps(report))


if __name__ == "__main__":
    sys.exit(main())

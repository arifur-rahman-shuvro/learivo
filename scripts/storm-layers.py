#!/usr/bin/env python3
"""Cut the Thunderstorm layer pictures (assets-src/storm/<size>/<layer>.jpg) into WebP layers for the
canvas scene (public/themes/storm/<size>/<layer>.webp) plus a flat picture (flat.webp) used while motion is Off.

  python3 scripts/storm-layers.py            (needs numpy, opencv-python, scipy, pillow)
  python3 scripts/storm-layers.py --phone    (only one size: --phone, --tablet, --wide)
  python3 scripts/storm-layers.py --extras   (debris, droplets, wet texture, and the button pictures when present)

Soft layers (clouds, fog, spray) are on black: brightness becomes transparency. Hard layers (sea, tree,
grass) are on magenta #FF00FF: the magenta is keyed out and de-spilled. The *-lit twins are the same clouds
and ground lit by lightning; the scene fades them in over the unlit ones for a flash, so they are kept as
RGBA too (clouds) or opaque (plate-lit). The flat picture uses the same rest opacities as
src/ui-kit/themes/scenes/storm/config.ts.
"""
import json, os, sys
import numpy as np, cv2
from scipy import ndimage
from PIL import Image

SIZES = ["phone", "tablet", "wide"]
SRC = "assets-src/storm"
OUT = "public/themes/storm"
MAGENTA = ["sea", "tree-left", "grass-left"]
BLACK = ["clouds-far", "clouds-far-lit", "clouds-near", "clouds-near-lit", "fog-far", "fog-near", "spray"]
# Opacity of each layer at rest (keep in sync with config.ts).
REST = {"clouds-far": 0.85, "clouds-near": 0.7, "fog-far": 0.55, "fog-near": 0.42, "spray": 0.6}


def load(p):
    return np.asarray(Image.open(p).convert("RGB")).astype(np.float32)


def key_magenta(rgb, keep_large=False):
    R, G, B = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    m = np.minimum(R, B) - G
    a = 1 - np.clip((m - 60) / 90.0, 0, 1)
    a = cv2.erode(a, np.ones((3, 3), np.uint8))
    if keep_large:
        n, lab, stats, _ = cv2.connectedComponentsWithStats((a > 0.5).astype(np.uint8), 8)
        keep = np.zeros_like(a)
        for i in range(1, n):
            if stats[i, cv2.CC_STAT_AREA] > 3000:
                keep[lab == i] = 1
        a = a * cv2.dilate(keep, np.ones((3, 3), np.uint8))
    a = cv2.GaussianBlur(a, (0, 0), 0.6)
    spill = np.maximum(0, np.minimum(R, B) - G)
    col = np.dstack([R - spill * 0.9, G, B - spill * 0.9])
    clean = (a > 0.98) & (spill < 10)
    if clean.any() and not clean.all():
        idx = ndimage.distance_transform_edt(~clean, return_distances=False, return_indices=True)
        col = col[idx[0], idx[1]]
    r, g, b = col[..., 0], col[..., 1], col[..., 2]
    cast = np.maximum(0, np.minimum(r, b) - g) * 0.7
    col = np.dstack([r - cast, g, b - cast])
    return col, a


def key_black(rgb, floor=6):
    a = np.clip((rgb.max(-1) - floor) / (255 - floor), 0, 1)
    col = np.where(a[..., None] > 0.01, np.clip(rgb / np.maximum(a[..., None], 0.04), 0, 255), 0)
    return col, a


def over(bg, c, a):
    return bg * (1 - a[..., None]) + c * a[..., None]


def rgba_image(c, a):
    return Image.fromarray(np.dstack([np.clip(c, 0, 255), np.clip(a, 0, 1) * 255]).astype(np.uint8), "RGBA")


def save_rgba(path, c, a):
    rgba_image(c, a).save(path, "WEBP", quality=82, alpha_quality=92, method=5)


def cells(path, n, cell, group=40):
    """Cut the n separate objects of a magenta sheet (left to right) into an n x 1 atlas of square cells.
    Pieces closer than `group` pixels belong together (a drop and its small bead)."""
    c, a = key_magenta(load(path))
    near = cv2.dilate((a > 0.4).astype(np.uint8), np.ones((group, group), np.uint8))
    cnt, lab, stats, _ = cv2.connectedComponentsWithStats(near, 8)
    boxes = [(stats[i, 0], stats[i, 1], stats[i, 2], stats[i, 3]) for i in range(1, cnt) if stats[i, 4] > 3000]
    boxes.sort(key=lambda b: b[0])
    out = Image.new("RGBA", (n * cell, cell), (0, 0, 0, 0))
    for i, (x, y, w, h) in enumerate(boxes[:n]):
        sub = rgba_image(c[y:y + h, x:x + w], a[y:y + h, x:x + w])
        k = (cell - 8) / max(w, h)
        sub = sub.resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
        out.paste(sub, (i * cell + (cell - sub.width) // 2, (cell - sub.height) // 2))
    return out, len(boxes)


def extras():
    os.makedirs(f"{OUT}/extras", exist_ok=True)
    deb, n1 = cells(f"{SRC}/extras/debris.jpg", 4, 160)
    deb.save(f"{OUT}/extras/debris.webp", "WEBP", quality=84, alpha_quality=92, method=5)
    dr, n2 = cells(f"{SRC}/extras/droplets.jpg", 6, 192, group=70)
    dr.save(f"{OUT}/extras/droplets.webp", "WEBP", quality=88, alpha_quality=95, method=5)
    # The wet texture: bright streaks on black become a faint cool-white overlay.
    c, a = key_black(load(f"{SRC}/extras/button-texture.jpg"), floor=14)
    im = rgba_image(c, np.clip(a * 1.5, 0, 1))
    im = im.resize((640, round(im.height * 640 / im.width)), Image.LANCZOS)
    im.save(f"{OUT}/extras/wet.webp", "WEBP", quality=80, alpha_quality=90, method=5)
    out = {"debris": n1, "droplets": n2}
    # Button pictures (all optional: made only when the source picture exists). The sources may have
    # any size; each is cropped to the part that matters, then resized.
    b = f"{SRC}/extras"
    X = f"{OUT}/extras"

    def crop_h(img, frac_top, frac_bot):
        h = img.shape[0]
        return img[int(h * frac_top):int(h * frac_bot)]

    if os.path.exists(f"{b}/button-silver-tile.jpg"):
        src = load(f"{b}/button-silver-tile.jpg")
        h = src.shape[0]
        band = src[(h - round(src.shape[1] / 4)) // 2:][: round(src.shape[1] / 4)]  # centre 4:1 band
        c, a = key_black(band, floor=10)
        half = cv2.resize(a, (512, 128), interpolation=cv2.INTER_AREA)
        # mirror the tile both ways so its edges match whatever the picture was
        top = np.hstack([half, half[:, ::-1]])
        a2 = np.vstack([top, top[::-1]])
        g = np.clip(255 - a2[..., None] * np.array([105.0, 92.0, 76.0]), 0, 255)
        Image.fromarray(g.astype(np.uint8)).save(f"{X}/tile.webp", "WEBP", quality=82, method=5)
        out["tile"] = 1
    if os.path.exists(f"{b}/button-arc.jpg"):
        src = load(f"{b}/button-arc.jpg")
        w = src.shape[1]
        c, a = key_black(src[int(src.shape[0] * 0.18):int(src.shape[0] * 0.82), : int(w * 0.54)], floor=14)
        im = rgba_image(c, np.clip(a * 1.4, 0, 1))
        im.resize((320, round(320 * im.height / im.width)), Image.LANCZOS).save(
            f"{X}/arc.webp", "WEBP", quality=86, alpha_quality=95, method=5)
        out["arc"] = 1
    if os.path.exists(f"{b}/button-sparks.jpg"):
        im, n = cells(f"{b}/button-sparks.jpg", 10, 128, group=70)
        im.resize((10 * 44, 44), Image.LANCZOS).save(
            f"{X}/sparks.webp", "WEBP", quality=88, alpha_quality=95, method=5)
        out["sparks"] = n
    if os.path.exists(f"{b}/button-crown.jpg"):
        src = load(f"{b}/button-crown.jpg")
        h, w = src.shape[:2]
        fw = w // 6
        top = (h - fw) // 2 + 20  # frames sit slightly below the middle
        band = src[top:top + fw, : fw * 6]
        c, a = key_black(band, floor=12)
        im = rgba_image(c, np.clip(a * 1.3, 0, 1))
        im.resize((6 * 168, 168), Image.LANCZOS).save(
            f"{X}/crown.webp", "WEBP", quality=86, alpha_quality=95, method=5)
        out["crown"] = 1
    if os.path.exists(f"{b}/progress-energy.jpg"):
        src = crop_h(load(f"{b}/progress-energy.jpg"), 0.25, 0.75)
        c, a = key_black(src, floor=10)
        # fade the two ends into each other so the strip repeats without a seam
        n = a.shape[1] // 8
        ramp = np.linspace(0, 1, n)[None, :]
        a[:, :n] = a[:, :n] * ramp + a[:, -n:] * (1 - ramp)
        c[:, :n] = c[:, :n] * ramp[..., None] + c[:, -n:] * (1 - ramp[..., None])
        a, c = a[:, :-n], c[:, :-n]
        im = rgba_image(c, np.clip(a * 1.3, 0, 1))
        im.resize((480, round(480 * im.height / im.width)), Image.LANCZOS).save(
            f"{X}/energy.webp", "WEBP", quality=82, alpha_quality=92, method=5)
        out["energy"] = 1
    print(json.dumps(out))


def main():
    if "--extras" in sys.argv:
        return extras()
    wanted = [k for k in SIZES if f"--{k}" in sys.argv] or SIZES
    report = {}
    for size in wanted:
        src = f"{SRC}/{size}"
        if not os.path.exists(f"{src}/plate.jpg"):
            continue
        d = f"{OUT}/{size}"
        os.makedirs(d, exist_ok=True)
        plate = load(f"{src}/plate.jpg")
        Image.fromarray(plate.astype(np.uint8)).save(f"{d}/plate.webp", "WEBP", quality=84, method=5)
        if os.path.exists(f"{src}/plate-lit.jpg"):
            Image.fromarray(load(f"{src}/plate-lit.jpg").astype(np.uint8)).save(f"{d}/plate-lit.webp", "WEBP", quality=82, method=5)
        layers = {}
        for k in BLACK:
            if os.path.exists(f"{src}/{k}.jpg"):
                layers[k] = key_black(load(f"{src}/{k}.jpg"))
        for k in MAGENTA:
            if os.path.exists(f"{src}/{k}.jpg"):
                layers[k] = key_magenta(load(f"{src}/{k}.jpg"), keep_large=(k == "sea"))
        for k, (c, a) in layers.items():
            save_rgba(f"{d}/{k}.webp", c, a)
        flat = plate.copy()
        for k in ["clouds-far", "fog-far", "sea", "spray", "clouds-near", "fog-near", "tree-left", "grass-left"]:
            if k in layers:
                c, a = layers[k]
                flat = over(flat, c, a * REST.get(k, 1.0))
        Image.fromarray(flat.clip(0, 255).astype(np.uint8)).save(f"{d}/flat.webp", "WEBP", quality=84, method=5)
        report[size] = sorted(layers)
    print(json.dumps(report))


if __name__ == "__main__":
    sys.exit(main())

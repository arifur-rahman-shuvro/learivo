#!/usr/bin/env python3
"""Cut the Forest layer pictures (assets-src/forest/<size>/<mode>-<layer>.jpg) into transparent
WebP layers for the WebGL scene (public/themes/forest/<mode>[-wide|-tablet]/<layer>.webp) plus a flat picture
(flat.webp) used when motion is Off. Magenta (#FF00FF) backgrounds are keyed out and de-spilled;
black backgrounds become alpha by brightness (soft layers: clouds, fog, rays).

  python3 scripts/forest-layers.py            (needs numpy, opencv-python, pillow)
  python3 scripts/forest-layers.py --wide     (only the landscape set; --phone, --tablet for the others)

The flat picture is composed with the same layer opacities as src/ui-kit/themes/scenes/forest/config.ts.
"""
import json, os, sys
import numpy as np, cv2
from scipy import ndimage
from PIL import Image

# Each set: (source folder, output folder suffix). Phone layers are portrait 756x1344, wide layers
# are landscape 1344x756 (laptops, tablets held sideways), tablet layers are portrait 864x1152 (3:4).
SETS = {
    "phone": ("assets-src/forest/phone", ""),
    "wide": ("assets-src/forest/wide", "-wide"),
    "tablet": ("assets-src/forest/tablet", "-tablet"),
}
OUT = "public/themes/forest"
MAGENTA = ["branch-left", "branch-right", "river", "plants-left", "plants-right"]
BLACK = ["clouds", "fog-far", "fog-near", "rays"]
# Opacity each layer is drawn with at rest (keep in sync with config.ts).
REST = {"clouds": 0.9, "fog-far": 0.75, "fog-near": 0.7, "rays": 0.45}
# The wide light mist is denser than the phone one, so it is drawn lighter to keep the trees visible.
REST_WIDE = {"light": {"fog-far": 0.55, "fog-near": 0.5}}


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
    # Edge pixels are a blend of leaf and magenta; subtracting the spill leaves a pink fringe on thin
    # leaves. Take their colour from the nearest solid, clean pixel instead.
    clean = (a > 0.98) & (spill < 10)
    if clean.any() and not clean.all():
        idx = ndimage.distance_transform_edt(~clean, return_distances=False, return_indices=True)
        col = col[idx[0], idx[1]]
    # What is left of a magenta cast (red and blue both above green) is pulled back toward green.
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


def save_rgba(path, c, a):
    arr = np.dstack([np.clip(c, 0, 255), np.clip(a, 0, 1) * 255]).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(path, "WEBP", quality=82, alpha_quality=92, method=5)


EXTRAS_SRC = "assets-src/forest/extras"
EXTRAS_OUT = "public/themes/forest/extras"


def rgba_image(c, a):
    return Image.fromarray(np.dstack([np.clip(c, 0, 255), np.clip(a, 0, 1) * 255]).astype(np.uint8), "RGBA")


def components(a, min_area=1500):
    n, lab, stats, _ = cv2.connectedComponentsWithStats((a > 0.4).astype(np.uint8), 8)
    boxes = [tuple(stats[i, :4]) + (stats[i, cv2.CC_STAT_AREA],) for i in range(1, n) if stats[i, cv2.CC_STAT_AREA] > min_area]
    return boxes


def atlas(path, cols, rows, cell, order_rows=True):
    """Cut every separate object out of a magenta sheet and centre it in a cell of an atlas."""
    c, a = key_magenta(load(path))
    boxes = components(a)
    boxes.sort(key=lambda b: (round((b[1] + b[3] / 2) / (c.shape[0] / rows) - 0.5), b[0]))
    out = Image.new("RGBA", (cols * cell, rows * cell), (0, 0, 0, 0))
    for i, (x, y, w, h, _) in enumerate(boxes[: cols * rows]):
        pad = 6
        sub = rgba_image(c[y:y + h, x:x + w], a[y:y + h, x:x + w])
        k = (cell - 2 * pad) / max(w, h)
        sub = sub.resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
        out.paste(sub, ((i % cols) * cell + (cell - sub.width) // 2, (i // cols) * cell + (cell - sub.height) // 2))
    return out, len(boxes)


def trimmed(path, height):
    c, a = key_magenta(load(path))
    ys, xs = np.where(a > 0.08)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    im = rgba_image(c[y0:y1, x0:x1], a[y0:y1, x0:x1])
    k = height / im.height
    return im.resize((max(1, round(im.width * k)), height), Image.LANCZOS)


def sheet4(path, width):
    """A strip of four poses: keyed and shrunk, each pose stays in its own quarter."""
    c, a = key_magenta(load(path))
    im = rgba_image(c, a)
    return im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)


def save_webp(im, name, q=84):
    os.makedirs(EXTRAS_OUT, exist_ok=True)
    im.save(f"{EXTRAS_OUT}/{name}.webp", "WEBP", quality=q, alpha_quality=92, method=5)


def extras():
    S = EXTRAS_SRC
    for m in ("light", "dark"):
        c, a = key_black(load(f"{S}/button-leaf-tile-{m}.webp"), floor=10)
        a = np.clip(a * 1.6, 0, 1)
        im = rgba_image(c, a)
        save_webp(im.resize((720, round(im.height * 720 / im.width)), Image.LANCZOS), f"tile-{m}")
        pf = Image.open(f"{S}/progress-fill-{m}.webp").convert("RGB")
        pf.resize((480, round(pf.height * 480 / pf.width)), Image.LANCZOS).save(f"{EXTRAS_OUT}/progress-{m}.webp", "WEBP", quality=82)
    burst, n1 = atlas(f"{S}/button-leaf-burst.webp", 5, 2, 96)
    save_webp(burst, "burst")
    leaves, n2 = atlas(f"{S}/falling-leaves-sheet.webp", 4, 2, 128)
    save_webp(leaves, "leaves")
    save_webp(trimmed(f"{S}/button-vine-left.webp", 96), "vine-left")
    save_webp(trimmed(f"{S}/button-vine-right.webp", 96), "vine-right")
    save_webp(trimmed(f"{S}/card-corner-vine.webp", 340), "corner")
    sp = trimmed(f"{S}/spinner-leaf.webp", 112)
    canvas = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    canvas.paste(sp, ((128 - sp.width) // 2, (128 - sp.height) // 2))
    save_webp(canvas, "spinner")
    save_webp(sheet4(f"{S}/birds-sheet.webp", 1024), "birds")
    save_webp(sheet4(f"{S}/butterflies-sheet.webp", 1024), "butterflies")
    print(json.dumps({"burst": n1, "leaves": n2}))


def main():
    if "--extras" in sys.argv:
        return extras()
    wanted = [k for k in SETS if f"--{k}" in sys.argv] or list(SETS)
    report = {}
    for name in wanted:
        src, suffix = SETS[name]
        for mode in ("light", "dark"):
            d = os.path.join(OUT, mode + suffix)
            os.makedirs(d, exist_ok=True)
            plate = load(f"{src}/{mode}-plate.jpg")
            Image.fromarray(plate.astype(np.uint8)).save(f"{d}/plate.webp", "WEBP", quality=84, method=5)
            flat = plate.copy()
            layers = {}
            for k in BLACK:
                p = f"{src}/{mode}-{k}.jpg"
                if os.path.exists(p):
                    layers[k] = key_black(load(p))
            for k in MAGENTA:
                p = f"{src}/{mode}-{k}.jpg"
                if os.path.exists(p):
                    layers[k] = key_magenta(load(p), keep_large=(k == "river"))
            for k, (c, a) in layers.items():
                save_rgba(f"{d}/{k}.webp", c, a)
            order = ["clouds", "fog-far", "rays", "river", "fog-near", "branch-left", "branch-right", "plants-left", "plants-right"]
            for k in order:
                if k in layers:
                    c, a = layers[k]
                    rest = {**REST, **(REST_WIDE.get(mode, {}) if name == "wide" else {})}
                    flat = over(flat, c, a * rest.get(k, 1.0))
            Image.fromarray(flat.clip(0, 255).astype(np.uint8)).save(f"{d}/flat.webp", "WEBP", quality=84, method=5)
            report[mode + suffix] = sorted(layers)
    print(json.dumps(report))


if __name__ == "__main__":
    sys.exit(main())

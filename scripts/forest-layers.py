#!/usr/bin/env python3
"""
Builds the animation layers for the Forest photo backgrounds from the six pictures in
public/themes (forest-bg-{light,dark}[-tablet|-wide].webp). Run: python3 scripts/forest-layers.py

For each picture it cuts the hanging corner branches into transparent sprites (so they can sway)
and writes a "base" picture with the branches filled back in from the surrounding sky. At rest
base + sprites look like the original. It also writes the soft textures (fog, cloud, water
shimmer, waterfall streaks) used as masks, and layers.generated.ts with the sprite positions.
Needs: pillow, numpy, opencv-python.
"""
import json, os
import cv2
import numpy as np
from PIL import Image

T = "public/themes"
OUT = f"{T}/stage"
os.makedirs(OUT, exist_ok=True)
SHAPES = {"phone": "", "tablet": "-tablet", "wide": "-wide"}
# Where each branch lives, as fractions of the picture: (x0, y0, x1, y1), and the hue band of its leaves.
BRANCHES = {
    "light": {"tl": (0.0, 0.0, 0.46, 0.40), "tr": (0.60, 0.0, 1.0, 0.42)},
    "dark": {"tl": (0.0, 0.0, 0.40, 0.37)},
}
HUE = {"light": (22, 78), "dark": (25, 80)}  # OpenCV hue 0-179: yellow-green .. green (sky is 85+)


def leaf_mask(bgr, box, mode):
    h, w = bgr.shape[:2]
    x0, y0, x1, y1 = int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)
    hh, ss, vv = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    lo, hi = HUE[mode]
    smin, vmin = (70, 25) if mode == "light" else (30, 6)
    m = ((hh >= lo) & (hh <= hi) & (ss >= smin) & (vv >= vmin)).astype(np.uint8)
    # trunks and twigs are brown / dark: hue 5-22, keep them where they touch leaves
    if mode == "light":
        brown = ((hh >= 4) & (hh < lo) & (ss >= 50) & (vv >= 20)).astype(np.uint8)
        m = np.maximum(m, brown)
    region = np.zeros_like(m)
    region[y0:y1, x0:x1] = 1
    m = m * region
    k = 13 if mode == "light" else 15
    m = cv2.morphologyEx(m, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k)))
    # fill small holes inside the branch (sunlit or shadowed leaf parts that missed the colour test)
    cnts, hier = cv2.findContours(m, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_SIMPLE)
    for c, hrow in zip(cnts, hier[0]):
        if hrow[3] != -1 and cv2.contourArea(c) < 9000:
            cv2.drawContours(m, [c], -1, 1, thickness=-1)
    n, lab, stats, _ = cv2.connectedComponentsWithStats(m, 8)
    keep = np.zeros_like(m)
    big = max([stats[i, cv2.CC_STAT_AREA] for i in range(1, n)] + [1])
    for i in range(1, n):
        if stats[i, cv2.CC_STAT_AREA] >= max(900, big * 0.06):
            keep[lab == i] = 1
    return keep


def fill_hole(bgr, hole):
    """Fill masked pixels from the surroundings with multi-scale normalised blur (smooth sky)."""
    img = bgr.astype(np.float32)
    valid = (1 - hole).astype(np.float32)
    out = img.copy()
    filled = valid > 0
    for sigma in (6, 12, 24, 48, 96, 192):
        num = cv2.GaussianBlur(img * valid[..., None], (0, 0), sigma)
        den = cv2.GaussianBlur(valid, (0, 0), sigma)
        ok = (den > 0.12) & (~filled)
        out[ok] = num[ok] / den[ok][:, None]
        filled |= ok
    return out


def save_webp(arr_or_im, path, q=78):
    im = arr_or_im if isinstance(arr_or_im, Image.Image) else Image.fromarray(arr_or_im)
    im.save(path, quality=q, method=6)
    return os.path.getsize(path) // 1024


meta = {}
for mode in ("light", "dark"):
    for shape, suf in SHAPES.items():
        name = f"forest-bg-{mode}{suf}"
        bgr = cv2.imread(f"{T}/{name}.webp")
        h, w = bgr.shape[:2]
        sprites = {}
        hole_all = np.zeros((h, w), np.uint8)
        masks = {}
        for key, box in BRANCHES[mode].items():
            m = leaf_mask(bgr, box, mode)
            masks[key] = m
            hole_all = np.maximum(hole_all, m)
        hole = cv2.dilate(hole_all, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
        base = fill_hole(bgr, hole)
        base = np.clip(base, 0, 255).astype(np.uint8)
        # soften the repaired area a little so it blends with the untouched sky
        soft = cv2.GaussianBlur(hole.astype(np.float32), (0, 0), 3)[..., None]
        base = (bgr * (1 - soft) + base * soft).astype(np.uint8)
        kb = save_webp(cv2.cvtColor(base, cv2.COLOR_BGR2RGB), f"{OUT}/{mode}-{shape}-base.webp", 76)
        info = {"w": w, "h": h, "base": f"{mode}-{shape}-base.webp", "sprites": {}}
        for key, m in masks.items():
            ys, xs = np.where(m > 0)
            if len(xs) == 0:
                continue
            pad = 6
            x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad, w)
            y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad, h)
            alpha = cv2.GaussianBlur(cv2.erode(m, np.ones((2, 2), np.uint8)).astype(np.float32), (0, 0), 1.1)
            alpha = np.clip(alpha * 1.15, 0, 1)
            rgba = np.dstack([cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB), (alpha * 255).astype(np.uint8)])
            crop = Image.fromarray(rgba[y0:y1, x0:x1], "RGBA")
            p = f"{OUT}/{mode}-{shape}-{key}.webp"
            crop.save(p, quality=80, method=6)
            info["sprites"][key] = {
                "src": f"{mode}-{shape}-{key}.webp",
                "x": round(x0 / w * 100, 2), "y": round(y0 / h * 100, 2),
                "w": round((x1 - x0) / w * 100, 2), "h": round((y1 - y0) / h * 100, 2),
            }
            print(mode, shape, key, crop.size, os.path.getsize(p) // 1024, "KB")
        print(mode, shape, "base", kb, "KB")
        meta[f"{mode}-{shape}"] = info
        # check: base + sprites should equal the original at rest
        comp = base.astype(np.float32)
        for key, m in masks.items():
            a = np.clip(cv2.GaussianBlur(cv2.erode(m, np.ones((2, 2), np.uint8)).astype(np.float32), (0, 0), 1.1) * 1.15, 0, 1)[..., None]
            comp = comp * (1 - a) + bgr.astype(np.float32) * a
        err = np.abs(comp - bgr.astype(np.float32)).mean()
        print("   mean abs error at rest:", round(float(err), 2))
        cv2.imwrite(f"/tmp/fw/check-{mode}-{shape}.jpg", np.hstack([bgr, comp.astype(np.uint8)])[:, :, :], [cv2.IMWRITE_JPEG_QUALITY, 70])


# ---- soft textures (periodic noise, so they tile and loop without a seam) ----
rng = np.random.default_rng(7)


def periodic_noise(w, h, fx, fy, seed):
    r = np.random.default_rng(seed)
    n = r.standard_normal((h, w))
    F = np.fft.fft2(n)
    kx = np.fft.fftfreq(w)[None, :]
    ky = np.fft.fftfreq(h)[:, None]
    spec = np.exp(-((kx * fx) ** 2 + (ky * fy) ** 2))
    out = np.real(np.fft.ifft2(F * spec))
    out = (out - out.min()) / (out.max() - out.min() + 1e-9)
    return out


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def tex(path, alpha, q=70):
    a = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    rgba = np.dstack([np.full_like(a, 255)] * 3 + [a])
    Image.fromarray(rgba, "RGBA").save(path, quality=q, method=6)
    print(os.path.basename(path), os.path.getsize(path) // 1024, "KB")


# fog: long soft bands, fades to nothing at the top and bottom edge
W, H = 1024, 256
n = periodic_noise(W, H, 90, 26, 1)
env = np.sin(np.linspace(0, np.pi, H))[:, None] ** 1.5
tex(f"{OUT}/fog.webp", smooth(n, 0.38, 0.8) * env * 0.9)
# clouds: puffier, still soft
n = periodic_noise(W, H, 52, 22, 2)
tex(f"{OUT}/cloud.webp", smooth(n, 0.5, 0.78) * env)
# water shimmer: thin horizontal glints
W, H = 512, 128
n = periodic_noise(W, H, 70, 3.2, 3)
tex(f"{OUT}/shimmer.webp", smooth(n, 0.64, 0.86) * np.sin(np.linspace(0, np.pi, H))[:, None] ** 0.8, 72)
# waterfall: thin vertical streaks
W, H = 128, 512
n = periodic_noise(W, H, 4.5, 80, 4)
tex(f"{OUT}/fall.webp", smooth(n, 0.5, 0.82), 72)

with open("src/ui-kit/themes/scenes/stage/layers.generated.ts", "w") if os.path.isdir("src/ui-kit/themes/scenes/stage") else open("/tmp/fw/layers.generated.ts", "w") as f:
    f.write("// Generated by scripts/forest-layers.py. Do not edit.\n")
    f.write("export interface SpriteLayer { src: string; x: number; y: number; w: number; h: number }\n")
    f.write("export interface StageLayers { w: number; h: number; base: string; sprites: Partial<Record<\"tl\" | \"tr\", SpriteLayer>> }\n")
    f.write("export const STAGE_LAYERS: Record<string, StageLayers> = " + json.dumps(meta, indent=2) + ";\n")

#!/usr/bin/env python3
"""Cut the Snow pictures into WebP layers for the canvas scene.

  python3 scripts/snow-layers.py            (needs numpy, opencv-python, scipy, pillow)
  python3 scripts/snow-layers.py --light    (only one mode: --light, --dark)
  python3 scripts/snow-layers.py --extras   (snow flakes, bursts, frost, smoke, buttons, empty-state art)

Input:  assets-src/snow/<mode>/<size>/<layer>.jpg  and  assets-src/snow/extras/<name>.jpg
Output: public/themes/snow/<mode>/<size>/<layer>.webp (+ flat.webp for motion Off) and public/themes/snow/extras/

Soft layers (clouds, mist, glows, aurora) are on black: brightness becomes transparency. Hard layers
(lake, branch, pines, bush) are on magenta #FF00FF: the magenta is keyed out and de-spilled. The flat
picture puts the layers together with the REST opacities (keep in sync with scenes/snow/config.ts).
Only the phone size exists so far; tablet and wide screens use it cropped.
"""
import importlib.util, json, os, sys
import numpy as np, cv2
from PIL import Image

spec = importlib.util.spec_from_file_location("storm_layers", os.path.join(os.path.dirname(__file__), "storm-layers.py"))
sl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sl)
load, key_magenta, key_black, rgba_image, save_rgba, cells, over = (
    sl.load, sl.key_magenta, sl.key_black, sl.rgba_image, sl.save_rgba, sl.cells, sl.over)

SRC, OUT = "assets-src/snow", "public/themes/snow"
SIZES = ["phone"]
MODES = ["light", "dark"]
MAGENTA = ["lake", "branch", "pines", "bush-front"]
BLACK = {
    "light": ["clouds-far", "clouds-near", "mist", "glow-warm", "sun-glow"],
    "dark": ["clouds-far", "clouds-near", "mist", "glow-warm", "aurora", "moon-glow"],
}
# Opacity of each layer at rest. Glows are added to the picture, not laid over it.
REST = {"clouds-far": 0.85, "clouds-near": 0.75, "mist": 0.55, "glow-warm": 0.55, "sun-glow": 0.6,
        "aurora": 0.45, "moon-glow": 0.8}
ADD = {"glow-warm", "sun-glow", "aurora", "moon-glow"}
ORDER = ["clouds-far", "clouds-near", "mist", "lake", "glow-warm", "sun-glow", "aurora", "moon-glow",
         "pines", "branch", "bush-front"]


def webp(img, path, q=82):
    img.save(path, "WEBP", quality=q, method=5)


def modes_size():
    for mode in [m for m in MODES if f"--{m}" in sys.argv] or MODES:
        for size in SIZES:
            yield mode, size


def build_set(mode, size):
    src = f"{SRC}/{mode}/{size}"
    if not os.path.exists(f"{src}/plate.jpg"):
        return None
    d = f"{OUT}/{mode}/{size}"
    os.makedirs(d, exist_ok=True)
    plate = load(f"{src}/plate.jpg")
    webp(Image.fromarray(plate.astype(np.uint8)), f"{d}/plate.webp", 84)
    layers = {}
    for k in BLACK[mode]:
        if os.path.exists(f"{src}/{k}.jpg"):
            layers[k] = key_black(load(f"{src}/{k}.jpg"))
    for k in MAGENTA:
        if os.path.exists(f"{src}/{k}.jpg"):
            layers[k] = key_magenta(load(f"{src}/{k}.jpg"), keep_large=(k == "lake"))
    for k, (c, a) in layers.items():
        save_rgba(f"{d}/{k}.webp", c, a)
    flat = plate.copy()
    for k in ORDER:
        if k not in layers:
            continue
        c, a = layers[k]
        a = a * REST.get(k, 1.0)
        flat = flat + c * a[..., None] if k in ADD else over(flat, c, a)
    webp(Image.fromarray(flat.clip(0, 255).astype(np.uint8)), f"{d}/flat.webp", 84)
    return sorted(layers)


def slices(img, n):
    w = img.shape[1] // n
    return [img[:, i * w:(i + 1) * w] for i in range(n)]


def atlas(frames, cell):
    out = Image.new("RGBA", (len(frames) * cell, cell), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        out.paste(f.resize((cell, cell), Image.LANCZOS), (i * cell, 0))
    return out


def center_square(a, cy=0.5):
    h, w = a.shape[:2]
    s = min(h, w)
    top = int(min(max(h * cy - s / 2, 0), h - s))
    left = (w - s) // 2
    return a[top:top + s, left:left + s]


def seam(c, a, frac=8):
    """Fade the two ends of a strip into each other so it repeats without a seam."""
    n = a.shape[1] // frac
    ramp = np.linspace(0, 1, n)[None, :]
    a[:, :n] = a[:, :n] * ramp + a[:, -n:] * (1 - ramp)
    c[:, :n] = c[:, :n] * ramp[..., None] + c[:, -n:] * (1 - ramp[..., None])
    return c[:, :-n], a[:, :-n]


def extras():
    X = f"{OUT}/extras"
    os.makedirs(X, exist_ok=True)
    e = lambda n: f"{SRC}/extras/{n}.jpg"
    out = {}
    q = dict(quality=86, alpha_quality=95, method=5)

    # Falling flakes: 10 sprites (round, fluffy, crystals, clusters), 64 px cells.
    im, n = cells(e("snow-flakes"), 10, 64, group=30)
    im.save(f"{X}/flakes.webp", "WEBP", **q)
    out["flakes"] = n
    # Button burst: 10 sprites (crystals, powder balls, shards), 64 px cells.
    im, n = cells(e("snow-burst"), 10, 64, group=30)
    im.save(f"{X}/burst.webp", "WEBP", **q)
    out["burst"] = n
    # Glints: 6 stages from a dot to a long star, 64 px frames.
    c, a = key_black(load(e("sparkles")), floor=8)
    fr = [rgba_image(*(lambda cc, aa: (center_square(cc), center_square(aa)))(cs, as_)) for cs, as_ in zip(slices(c, 6), slices(a, 6))]
    atlas(fr, 64).save(f"{X}/glints.webp", "WEBP", **q)
    out["glints"] = 6
    # Chimney smoke: 4 puffs, 128 px.
    c, a = key_black(load(e("smoke-puffs")), floor=6)
    fr = [rgba_image(center_square(cs), np.clip(center_square(as_) * 1.2, 0, 1)) for cs, as_ in zip(slices(c, 4), slices(a, 4))]
    atlas(fr, 128).save(f"{X}/smoke.webp", "WEBP", **q)
    out["smoke"] = 4
    # Birds (Light, Full motion): 6 frames, 96 px.
    sl6 = slices(load(e("birds")), 6)
    fr = []
    for s in sl6:
        c, a = key_magenta(center_square(s, 0.5))
        fr.append(rgba_image(c, a))
    atlas(fr, 96).save(f"{X}/birds.webp", "WEBP", **q)
    out["birds"] = 6
    # Frost ring for a button press: 6 frames, 192 px.
    c, a = key_black(load(e("frost-ring")), floor=8)
    fr = [rgba_image(center_square(cs), np.clip(center_square(as_) * 1.2, 0, 1)) for cs, as_ in zip(slices(c, 6), slices(a, 6))]
    atlas(fr, 192).save(f"{X}/ring.webp", "WEBP", **q)
    out["ring"] = 6
    # Ground drift: a band of blowing snow that repeats sideways.
    c, a = key_black(load(e("snow-drift")), floor=8)
    h = a.shape[0]
    c, a = c[int(h * 0.22):int(h * 0.78)], a[int(h * 0.22):int(h * 0.78)]
    c, a = seam(c.copy(), a.copy())
    im = rgba_image(c, np.clip(a * 1.2, 0, 1))
    im.resize((1024, round(1024 * im.height / im.width)), Image.LANCZOS).save(f"{X}/drift.webp", "WEBP", **q)
    out["drift"] = 1
    # Frost creeping in from a corner (top-left; the scene mirrors it for the others).
    c, a = key_black(load(e("frost-corner")), floor=8)
    rgba_image(c, np.clip(a * 1.3, 0, 1)).resize((512, 512), Image.LANCZOS).save(f"{X}/frost-corner.webp", "WEBP", **q)
    out["frost-corner"] = 1
    # Frosted glass texture (mid grey, soft light on cards).
    Image.open(e("frost-glass")).convert("L").resize((512, 512), Image.LANCZOS).save(f"{X}/frost.webp", "WEBP", quality=80, method=5)
    out["frost"] = 1
    # Light button tile: near white, multiplies onto the main button.
    t = Image.open(e("button-light-tile")).convert("RGB")
    t = t.resize((1024, round(1024 * t.height / t.width)), Image.LANCZOS)
    top = (t.height - 256) // 2
    webp(t.crop((0, top, 1024, top + 256)), f"{X}/tile-light.webp", 80)
    out["tile-light"] = 1
    # Dark button tile: pale frost veins on transparent.
    c, a = key_black(load(e("button-dark-tile")), floor=10)
    im = rgba_image(c, np.clip(a * 1.4, 0, 1))
    im = im.resize((1024, round(1024 * im.height / im.width)), Image.LANCZOS)
    top = (im.height - 256) // 2
    im.crop((0, top, 1024, top + 256)).save(f"{X}/tile-dark.webp", "WEBP", **q)
    out["tile-dark"] = 1
    # Progress bar ice: a cool light flowing along the fill.
    src = load(e("progress-ice"))
    rows = np.where(src.max(-1).max(1) > 40)[0]
    src = src[rows.min():rows.max() + 1]
    c, a = key_black(src, floor=10)
    c, a = seam(c.copy(), a.copy())
    im = rgba_image(c, np.clip(a * 1.3, 0, 1))
    im.resize((480, max(8, round(480 * im.height / im.width))), Image.LANCZOS).save(f"{X}/ice.webp", "WEBP", **q)
    out["ice"] = 1
    # Empty-state art: the pine and lantern, one for each mode.
    for mode in MODES:
        c, a = key_magenta(load(e(f"empty-{mode}")), keep_large=True)
        ys, xs = np.where(a > 0.3)
        box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
        im = rgba_image(c, a).crop(box)
        k = 288 / max(im.size)
        im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS).save(f"{X}/empty-{mode}.webp", "WEBP", **q)
        out[f"empty-{mode}"] = 1
    print(json.dumps(out))


def main():
    if "--extras" in sys.argv:
        return extras()
    report = {f"{m}/{s}": build_set(m, s) for m, s in modes_size()}
    print(json.dumps(report))


if __name__ == "__main__":
    sys.exit(main())

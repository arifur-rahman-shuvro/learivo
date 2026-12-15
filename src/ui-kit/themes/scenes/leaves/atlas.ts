/**
 * The owner's leaf pictures (public/themes/forest/extras/leaves.webp: 8 leaves in a 4 x 2 grid of
 * 128 px cells), cut into small canvases the falling leaves stamp each frame. In the dark scene
 * they are dimmed a little so they do not glow against the night.
 */
const CELL = 128;
const OUT = 64;
export const ATLAS_LEAVES = 8;

export function loadLeafAtlas(base: string): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = `${base}themes/forest/extras/leaves.webp`;
  });
}

export function atlasSprites(img: HTMLImageElement, mode: "light" | "dark"): HTMLCanvasElement[][] {
  const out: HTMLCanvasElement[][] = [];
  for (let k = 0; k < ATLAS_LEAVES; k++) {
    const c = document.createElement("canvas");
    c.width = c.height = OUT;
    const g = c.getContext("2d");
    if (g) {
      g.imageSmoothingQuality = "high";
      g.drawImage(img, (k % 4) * CELL, Math.floor(k / 4) * CELL, CELL, CELL, 0, 0, OUT, OUT);
      if (mode === "dark") {
        g.globalCompositeOperation = "source-atop";
        g.fillStyle = "rgba(8, 20, 14, 0.32)";
        g.fillRect(0, 0, OUT, OUT);
      }
    }
    out.push([c]);
  }
  return out;
}

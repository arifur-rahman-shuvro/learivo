/**
 * Leaf pictures, drawn once into small canvases and then stamped each frame (cheap). Three
 * species so the fall is not all one shape: a five-lobed maple, a pointed, toothed birch leaf and
 * a lobed oak leaf. Each has a midrib and side veins, light on one edge and shaded on the other.
 */
const SIZE = 80;
const C = SIZE / 2;

type Pt = [number, number];

/** Maple: five lobes (a polar curve), fine teeth along the edge, and a short stalk. */
function maple(): { outline: Pt[]; veins: [Pt, Pt][] } {
  const outline: Pt[] = [];
  for (let i = 0; i <= 180; i++) {
    const a = (i / 180) * Math.PI * 2;
    const t = a - Math.PI / 2;
    const lobe = Math.abs(Math.cos(2.5 * t)) ** 1.5;
    const teeth = 1 + 0.07 * Math.sin(a * 26);
    const r = (0.3 + 0.7 * lobe) * teeth * (C - 4);
    outline.push([C + r * Math.cos(a), C + 4 + r * Math.sin(a)]);
  }
  const veins: [Pt, Pt][] = [];
  for (let k = 0; k < 5; k++) {
    const a = -Math.PI / 2 + (k - 2) * ((Math.PI * 2) / 5);
    veins.push([
      [C, C + 4],
      [C + (C - 8) * Math.cos(a), C + 4 + (C - 8) * Math.sin(a)],
    ]);
  }
  veins.push([
    [C, C + 4],
    [C, SIZE - 2],
  ]); // stalk
  return { outline, veins };
}

/** Birch: an egg-shaped leaf with a drawn-out tip and toothed edge. */
function birch(): { outline: Pt[]; veins: [Pt, Pt][] } {
  const outline: Pt[] = [];
  const half = (sign: number) => {
    for (let i = 0; i <= 60; i++) {
      const u = i / 60;
      const w = 0.46 * Math.sin(Math.PI * u ** 0.75) * (1 + 0.05 * Math.sin(u * 60));
      outline.push([C + sign * w * (SIZE - 8) * 0.62, SIZE - 8 - u * (SIZE - 14)]);
    }
  };
  half(-1);
  outline.reverse();
  const left = outline.splice(0);
  half(1);
  const right = outline.splice(0);
  const all = [...left.reverse(), ...right];
  const veins: [Pt, Pt][] = [
    [
      [C, SIZE - 6],
      [C, 6],
    ],
  ];
  for (let k = 1; k < 6; k++) {
    const y = SIZE - 6 - k * 11;
    veins.push(
      [
        [C, y + 5],
        [C - 15 + k * 1.4, y - 7],
      ],
      [
        [C, y + 5],
        [C + 15 - k * 1.4, y - 7],
      ],
    );
  }
  return { outline: all, veins };
}

/** Oak: a long leaf with rounded lobes on both sides. */
function oak(): { outline: Pt[]; veins: [Pt, Pt][] } {
  const side = (sign: number): Pt[] => {
    const pts: Pt[] = [];
    for (let i = 0; i <= 70; i++) {
      const u = i / 70;
      const lobes = 1 + 0.42 * Math.sin(u * Math.PI * 7 + 0.6);
      const w = 0.4 * Math.sin(Math.PI * u ** 0.85) * lobes;
      pts.push([C + sign * w * SIZE * 0.78, SIZE - 6 - u * (SIZE - 12)]);
    }
    return pts;
  };
  const outline = [...side(-1), ...side(1).reverse()];
  const veins: [Pt, Pt][] = [
    [
      [C, SIZE - 4],
      [C, 6],
    ],
  ];
  for (let k = 1; k < 7; k++) {
    const y = SIZE - 6 - k * 9.5;
    veins.push(
      [
        [C, y + 4],
        [C - 16, y - 6],
      ],
      [
        [C, y + 4],
        [C + 16, y - 6],
      ],
    );
  }
  return { outline, veins };
}

const SHAPES = [maple, birch, oak];
export const LEAF_KINDS = SHAPES.length;

/** Autumn colours for light and dark scenes: ambers, oranges, rust and a few still-green leaves. */
export const LEAF_COLORS = {
  light: ["#C9822B", "#D9701F", "#B8501F", "#8FA23B", "#E0A93A"],
  dark: ["#D49A3A", "#E07B2C", "#B95A2B", "#8EB04B", "#E6B04A"],
} as const;

function shade(hex: string, amount: number): string {
  const n = parseInt(hex.slice(1), 16);
  const f = (v: number) =>
    Math.max(0, Math.min(255, Math.round(v + amount * (amount < 0 ? v : 255 - v))));
  const r = f((n >> 16) & 255);
  const g = f((n >> 8) & 255);
  const b = f(n & 255);
  return `rgb(${r} ${g} ${b})`;
}

/** One sprite for each species and colour, on its own small canvas. */
export function buildSprites(mode: "light" | "dark"): HTMLCanvasElement[][] {
  return SHAPES.map((make) => {
    const { outline, veins } = make();
    return LEAF_COLORS[mode].map((color) => {
      const cv = document.createElement("canvas");
      cv.width = cv.height = SIZE;
      const g = cv.getContext("2d");
      if (!g) return cv;
      const fill = g.createLinearGradient(0, 0, SIZE, SIZE);
      fill.addColorStop(0, shade(color, 0.22));
      fill.addColorStop(0.55, color);
      fill.addColorStop(1, shade(color, -0.3));
      g.beginPath();
      outline.forEach(([x, y], i) => (i ? g.lineTo(x, y) : g.moveTo(x, y)));
      g.closePath();
      g.fillStyle = fill;
      g.fill();
      g.lineWidth = 1;
      g.strokeStyle = shade(color, -0.4);
      g.globalAlpha = 0.45;
      g.stroke();
      g.globalAlpha = 0.55;
      g.lineCap = "round";
      for (const [[x1, y1], [x2, y2]] of veins) {
        g.beginPath();
        g.moveTo(x1, y1);
        g.lineTo(x2, y2);
        g.stroke();
      }
      return cv;
    });
  });
}

export const SPRITE_SIZE = SIZE;

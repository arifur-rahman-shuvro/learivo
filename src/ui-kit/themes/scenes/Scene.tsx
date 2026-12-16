import { useMemo } from "react";
import { fractalRidge, forest, ridge, rng, stars } from "./geometry.ts";
import type { LandscapeSpec, SceneSpec } from "./specs.ts";

const VIEW = "0 0 400 800";

function Sky({ id, stops }: { id: string; stops: [number, string][] }) {
  return (
    <>
      <defs>
        <linearGradient id={id} x1="0" y1="0" x2="0" y2="1">
          {stops.map(([o, c]) => (
            <stop key={o} offset={o} stopColor={c} />
          ))}
        </linearGradient>
      </defs>
      <rect width="400" height="800" fill={`url(#${id})`} />
    </>
  );
}

function Starfield({ color, count, maxY = 800 }: { color: string; count: number; maxY?: number }) {
  const layers = useMemo(
    () => [
      { s: stars(5, Math.round(count * 0.6), [0.4, 0.7], maxY), twinkle: false },
      { s: stars(6, Math.round(count * 0.3), [0.7, 1.0], maxY), twinkle: false },
      { s: stars(7, Math.max(3, Math.round(count * 0.1)), [1.0, 1.5], maxY), twinkle: true },
    ],
    [count, maxY],
  );
  return (
    <g fill={color}>
      {layers.map((l, i) => (
        <g key={i} className={l.twinkle ? "lv-sc-twinkle" : undefined}>
          {l.s.map((p, j) => (
            <circle key={j} cx={p.x} cy={p.y} r={p.r} opacity={p.o} />
          ))}
        </g>
      ))}
    </g>
  );
}

/** A bank of mist. Its pattern repeats every 400 units, so the slow drift never shows a seam. */
function Mist({
  id,
  y,
  color,
  opacity,
  seconds,
}: {
  id: string;
  y: number;
  color: string;
  opacity: number;
  seconds: number;
}) {
  const blobs = [
    { x: 70, dy: 0, rx: 190, ry: 26 },
    { x: 290, dy: 14, rx: 150, ry: 20 },
  ];
  return (
    <g style={{ ["--d" as string]: `${seconds}s` }} className="lv-sc-fog">
      <defs>
        <radialGradient id={id}>
          <stop offset="0" stopColor={color} stopOpacity={opacity} />
          <stop offset="1" stopColor={color} stopOpacity="0" />
        </radialGradient>
      </defs>
      {[-400, 0, 400, 800].flatMap((shift) =>
        blobs.map((b, i) => (
          <ellipse
            key={`${shift}-${i}`}
            cx={b.x + shift}
            cy={y + b.dy}
            rx={b.rx}
            ry={b.ry}
            fill={`url(#${id})`}
          />
        )),
      )}
    </g>
  );
}

function Landscape({ spec, uid }: { spec: LandscapeSpec; uid: string }) {
  const built = useMemo(
    () =>
      spec.layers.map((l) => {
        const r = ridge(fractalRidge(l.seed, 7, l.rough), l.baseY, l.amp);
        const trees = l.trees ? forest(l.seed * 7, r.at, l.trees.count, l.trees.size) : "";
        return { l, r, trees };
      }),
    [spec],
  );
  const rand = useMemo(() => rng(99), []);
  const flies = useMemo(
    () =>
      Array.from({ length: spec.fireflies?.count ?? 0 }, () => ({
        x: 20 + rand() * 360,
        y: 560 + rand() * 170,
        d: 6 + rand() * 8,
        w: rand() * 6,
      })),
    [spec.fireflies?.count, rand],
  );
  const light = spec.light;
  return (
    <>
      <Sky id={`${uid}-sky`} stops={spec.sky} />
      {spec.stars && <Starfield color={spec.stars.color} count={spec.stars.count} maxY={420} />}
      {light && (
        <>
          <defs>
            <radialGradient id={`${uid}-glow`}>
              <stop offset="0" stopColor={light.glow} stopOpacity={light.glowOpacity} />
              <stop offset="1" stopColor={light.glow} stopOpacity="0" />
            </radialGradient>
          </defs>
          <circle cx={light.cx} cy={light.cy} r={light.r * 9} fill={`url(#${uid}-glow)`} />
          <circle cx={light.cx} cy={light.cy} r={light.r} fill={light.color} opacity="0.95" />
        </>
      )}
      {light && spec.rays && (
        <g className="lv-sc-breathe">
          <defs>
            <linearGradient
              id={`${uid}-ray`}
              gradientUnits="userSpaceOnUse"
              x1="0"
              y1={light.cy}
              x2="0"
              y2={light.cy + 340}
            >
              <stop offset="0" stopColor={spec.rays.color} stopOpacity={spec.rays.opacity} />
              <stop offset="1" stopColor={spec.rays.color} stopOpacity="0" />
            </linearGradient>
          </defs>
          {[-1, 0, 1].map((k) => (
            <polygon
              key={k}
              fill={`url(#${uid}-ray)`}
              points={`${light.cx - 4},${light.cy} ${light.cx + 4},${light.cy} ${light.cx + k * 150 + 70},${light.cy + 340} ${light.cx + k * 150 - 110},${light.cy + 340}`}
            />
          ))}
        </g>
      )}
      {built.map(({ l, r, trees }, i) => (
        <g key={l.seed}>
          {spec.fog
            .filter((f) => f.before === i)
            .map((f, j) => (
              <Mist
                key={j}
                id={`${uid}-fog-${i}-${j}`}
                y={f.y}
                color={f.color}
                opacity={f.opacity}
                seconds={f.seconds}
              />
            ))}
          <path d={r.fill} fill={l.color} />
          {l.rim && (
            <path
              d={r.edge}
              fill="none"
              stroke={l.rim.color}
              strokeOpacity={l.rim.opacity}
              strokeWidth="0.9"
            />
          )}
          {l.trees && trees && <path d={trees} fill={l.trees.color} />}
        </g>
      ))}
      {spec.fireflies && (
        <g fill={spec.fireflies.color}>
          {flies.map((f, i) => (
            <circle
              key={i}
              className="lv-sc-fly"
              cx={f.x}
              cy={f.y}
              r="1.3"
              style={{ ["--d" as string]: `${f.d}s`, animationDelay: `-${f.w}s` }}
            />
          ))}
        </g>
      )}
    </>
  );
}

/** A full-screen scene behind the app. Pure SVG, no pictures, no filters. */
export function Scene({ spec, uid }: { spec: SceneSpec; uid: string }) {
  return (
    <svg
      className="lv-bg-art lv-scene"
      viewBox={VIEW}
      preserveAspectRatio="xMidYMax slice"
      aria-hidden="true"
    >
      <Landscape spec={spec} uid={uid} />
    </svg>
  );
}

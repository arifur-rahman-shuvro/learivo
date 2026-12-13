import { useEffect, useMemo, useState } from "react";
import { leafPath, spray } from "./foliage.ts";
import type { FoliageSpec } from "./specs.ts";

/** Pages that are mostly reading, tables and questions get a quieter background. */
const QUIET = ["#/questions", "#/practice", "#/pdf", "#/study"];

export function useQuiet(): boolean {
  const read = () => QUIET.some((r) => window.location.hash.startsWith(r));
  const [quiet, setQuiet] = useState(read);
  useEffect(() => {
    const on = () => setQuiet(read());
    window.addEventListener("hashchange", on);
    return () => window.removeEventListener("hashchange", on);
  }, []);
  return quiet;
}

function Spray({ seed, spec, className }: { seed: number; spec: FoliageSpec; className: string }) {
  const s = useMemo(() => spray(seed), [seed]);
  return (
    <svg className={`lv-foliage ${className}`} viewBox="0 0 200 260" aria-hidden="true">
      <path d={s.branch} fill="none" stroke={spec.branch} strokeWidth="2.4" strokeLinecap="round" />
      {s.leaves.map((l, i) => (
        <g key={i} transform={`translate(${l.x} ${l.y}) rotate(${l.angle})`}>
          <path d={leafPath(l.size)} fill={spec.tones[l.tone]} />
          <path
            d={`M0 0L${l.size * 0.92} 0`}
            stroke={spec.vein}
            strokeWidth="0.8"
            strokeOpacity="0.55"
          />
        </g>
      ))}
    </svg>
  );
}

/** Soft foliage in the top corners and a little at the side, plus a warm or cool light patch. */
export function Foliage({ spec }: { spec: FoliageSpec }) {
  const quiet = useQuiet();
  return (
    <div
      className="lv-bg-art lv-foliage-wrap"
      data-quiet={quiet ? "true" : "false"}
      style={{ ["--lv-foliage-light" as string]: spec.light }}
      aria-hidden="true"
    >
      <Spray seed={31} spec={spec} className="lv-foliage-tl" />
      <Spray seed={47} spec={spec} className="lv-foliage-tr" />
      <Spray seed={63} spec={spec} className="lv-foliage-side" />
      <Spray seed={79} spec={spec} className="lv-foliage-bl" />
      <Spray seed={97} spec={spec} className="lv-foliage-br" />
    </div>
  );
}

/**
 * An optional real photograph of the forest (public/themes/forest-bg-light.webp and
 * forest-bg-dark.webp). It is shown only once the file has loaded, so without the files the drawn
 * scene stays as it is. A veil keeps text readable; reading pages get a stronger one.
 */
export function ForestPhoto({ mode }: { mode: "light" | "dark" }) {
  const quiet = useQuiet();
  const url = `${import.meta.env.BASE_URL}themes/forest-bg-${mode}.webp`;
  const [ready, setReady] = useState(false);
  useEffect(() => {
    setReady(false);
    const img = new Image();
    img.onload = () => setReady(true);
    img.src = url;
    return () => {
      img.onload = null;
    };
  }, [url]);
  if (!ready) return null;
  return (
    <div
      className="lv-bg-art lv-forest-photo"
      data-mode={mode}
      data-quiet={quiet ? "true" : "false"}
      style={{ ["--lv-photo" as string]: `url("${url}")` }}
      aria-hidden="true"
    />
  );
}

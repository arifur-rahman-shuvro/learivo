import type { StyleTokens, ThemeDefinition } from "../types.ts";

/**
 * Glass: frosted panels floating over a softly lit, deep scene. The colours here are the opaque
 * "effective" colours of the panels, which is what the contrast tests check. `src/styles/glass.css`
 * makes the panels translucent and blurred on top of them, and falls back to exactly these opaque
 * colours when the browser has no backdrop blur, on Low effects, or with reduced transparency.
 */

// Fine film grain, generated in code (no image file), so the lit scene does not band.
const grain =
  "url(\"data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='180' height='180'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.85' numOctaves='2' stitchTiles='stitch'/><feColorMatrix values='0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  0 0 0 0.06 0'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>\")";

const base = {
  fontHeading: '"Inter Variable", system-ui, sans-serif',
  fontBody: '"Inter Variable", system-ui, sans-serif',
  fontMono: '"JetBrains Mono Variable", ui-monospace, monospace',
  radiusControl: "12px",
  radiusCard: "20px",
  radiusPill: "999px",
  borderWidth: "1px",
  ringCap: "round",
  ringGlow: "none",
  motionFast: "140ms",
  motionBase: "260ms",
  ease: "cubic-bezier(0.2, 0.8, 0.2, 1)",
} as const;

const dark: StyleTokens = {
  ...base,
  // A bright upper edge and a faint rim catch the light; the soft deep shadow lifts the panel.
  shadowCard:
    "inset 0 1px 0 rgb(255 255 255 / 0.22), inset 0 0 0 1px rgb(255 255 255 / 0.05), 0 14px 38px rgb(0 6 14 / 0.45)",
  shadowRaised:
    "inset 0 1px 0 rgb(255 255 255 / 0.30), inset 0 0 0 1px rgb(255 255 255 / 0.08), 0 22px 54px rgb(0 6 14 / 0.55)",
  buttonShadow: "inset 0 1px 0 rgb(255 255 255 / 0.45), 0 6px 18px rgb(94 234 212 / 0.28)",
  buttonShadowHover: "inset 0 1px 0 rgb(255 255 255 / 0.55), 0 10px 26px rgb(94 234 212 / 0.42)",
  // Specular sheen from the top left, then the grain.
  surfaceTexture: `linear-gradient(135deg, rgb(255 255 255 / 0.13), rgb(255 255 255 / 0) 42%), ${grain}`,
  pageBackground: [
    "radial-gradient(900px 620px at 88% -8%, rgb(94 234 212 / 0.20), transparent 62%)",
    "radial-gradient(760px 560px at -6% 22%, rgb(99 102 241 / 0.24), transparent 64%)",
    "radial-gradient(900px 640px at 70% 112%, rgb(244 114 182 / 0.14), transparent 62%)",
    "linear-gradient(180deg, #0D1B29 0%, #08111B 100%)",
  ].join(", "),
};

const light: StyleTokens = {
  ...base,
  shadowCard:
    "inset 0 1px 0 rgb(255 255 255 / 0.9), inset 0 0 0 1px rgb(255 255 255 / 0.35), 0 12px 32px rgb(40 70 110 / 0.16)",
  shadowRaised:
    "inset 0 1px 0 rgb(255 255 255 / 1), inset 0 0 0 1px rgb(255 255 255 / 0.5), 0 20px 48px rgb(40 70 110 / 0.24)",
  buttonShadow: "inset 0 1px 0 rgb(255 255 255 / 0.35), 0 6px 16px rgb(15 118 110 / 0.30)",
  buttonShadowHover: "inset 0 1px 0 rgb(255 255 255 / 0.45), 0 10px 24px rgb(15 118 110 / 0.42)",
  surfaceTexture: `linear-gradient(135deg, rgb(255 255 255 / 0.55), rgb(255 255 255 / 0) 46%), ${grain}`,
  pageBackground: [
    "radial-gradient(900px 620px at 90% -10%, rgb(253 224 171 / 0.75), transparent 62%)",
    "radial-gradient(760px 560px at -8% 18%, rgb(165 180 252 / 0.55), transparent 64%)",
    "radial-gradient(900px 640px at 70% 114%, rgb(153 246 228 / 0.50), transparent 62%)",
    "linear-gradient(180deg, #EAF1F8 0%, #DCE8F3 100%)",
  ].join(", "),
};

export const glassTheme: ThemeDefinition = {
  id: "glass",
  name: "Glass",
  description: "Frosted glass panels over a softly lit scene. Calm and modern.",
  defaultMode: "dark",
  modes: {
    dark: {
      style: dark,
      colors: {
        bg: "#0B1620",
        surface1: "#14202D",
        surface2: "#1B2B3B",
        surface3: "#243749",
        text: "#F2F7FB",
        textMuted: "#A9BACB",
        accent: "#5EEAD4",
        accentContrast: "#04201C",
        border: "#2B3E52",
        borderStrong: "#7C93AB",
        focus: "#FDE68A",
        success: "#4ADE80",
        warning: "#FBBF24",
        danger: "#FB7185",
        chart1: "#5EEAD4",
        chart2: "#93C5FD",
        chart3: "#FCD34D",
        chart4: "#F9A8D4",
      },
    },
    light: {
      style: light,
      colors: {
        bg: "#E7EEF5",
        surface1: "#F7FAFD",
        surface2: "#EAF1F8",
        surface3: "#DCE7F1",
        text: "#0F1B2A",
        textMuted: "#475A70",
        accent: "#0F766E",
        accentContrast: "#FFFFFF",
        border: "#C5D3E0",
        borderStrong: "#607890",
        focus: "#9A3412",
        success: "#166534",
        warning: "#8A5A00",
        danger: "#BE123C",
        chart1: "#0F766E",
        chart2: "#1D4ED8",
        chart3: "#B45309",
        chart4: "#BE185D",
      },
    },
  },
};

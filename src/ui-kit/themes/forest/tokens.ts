import type { StyleTokens, ThemeDefinition } from "../types.ts";

// Subtle paper grain, generated in code (no image file).
const grain =
  "url(\"data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160'><filter id='n'><feTurbulence type='fractalNoise' baseFrequency='0.9' numOctaves='2' stitchTiles='stitch'/><feColorMatrix values='0 0 0 0 0.12  0 0 0 0 0.3  0 0 0 0 0.18  0 0 0 0.06 0'/></filter><rect width='100%' height='100%' filter='url(%23n)'/></svg>\")";

const style: StyleTokens = {
  fontHeading: '"Fraunces Variable", Georgia, serif',
  fontBody: '"Nunito Sans Variable", system-ui, sans-serif',
  fontMono: '"JetBrains Mono Variable", ui-monospace, monospace',
  radiusControl: "16px",
  radiusCard: "22px",
  radiusPill: "999px",
  borderWidth: "1px",
  shadowCard: "0 1px 2px rgb(27 67 50 / 0.06), 0 8px 24px rgb(27 67 50 / 0.09)",
  shadowRaised: "0 2px 4px rgb(27 67 50 / 0.08), 0 16px 36px rgb(27 67 50 / 0.15)",
  buttonShadow: "0 2px 0 rgb(14 52 36 / 0.45), 0 6px 14px rgb(27 67 50 / 0.18)",
  buttonShadowHover: "0 3px 0 rgb(14 52 36 / 0.45), 0 10px 20px rgb(27 67 50 / 0.24)",
  surfaceTexture: grain,
  pageBackground:
    "radial-gradient(900px 480px at 8% -10%, rgb(255 244 190 / 0.55), transparent 62%), linear-gradient(180deg, rgb(46 125 91 / 0.07), transparent 45%)",
  ringCap: "round",
  ringGlow: "none",
  motionFast: "160ms",
  motionBase: "320ms",
  ease: "cubic-bezier(0.3, 0.8, 0.3, 1)",
};

export const forestTheme: ThemeDefinition = {
  id: "forest",
  name: "Forest",
  description: "Warm, grounded and restorative.",
  defaultMode: "light",
  modes: {
    light: {
      style,
      colors: {
        bg: "#F1F5EC",
        surface1: "#FFFFFF",
        surface2: "#E4EDDF",
        surface3: "#D5E3CE",
        text: "#14281D",
        textMuted: "#46584B",
        accent: "#27704F",
        accentContrast: "#FFFFFF",
        border: "#CBDBC4",
        borderStrong: "#58795F",
        focus: "#8B6F47",
        success: "#27704F",
        warning: "#8A5A00",
        danger: "#B3261E",
        chart1: "#27704F",
        chart2: "#8B6F47",
        chart3: "#2E6F8E",
        chart4: "#8E3B6B",
      },
    },
    dark: {
      style: {
        ...style,
        shadowCard: "0 1px 0 rgb(128 184 138 / 0.08) inset, 0 8px 24px rgb(0 0 0 / 0.38)",
        shadowRaised: "0 1px 0 rgb(128 184 138 / 0.1) inset, 0 16px 40px rgb(0 0 0 / 0.5)",
        buttonShadow: "0 2px 0 rgb(0 0 0 / 0.5)",
        buttonShadowHover: "0 4px 0 rgb(0 0 0 / 0.5)",
        pageBackground:
          "radial-gradient(900px 480px at 90% -10%, rgb(128 184 138 / 0.16), transparent 62%), linear-gradient(180deg, rgb(128 184 138 / 0.06), transparent 45%)",
      },
      colors: {
        bg: "#101F17",
        surface1: "#203B2B",
        surface2: "#1A3325",
        surface3: "#2A4A38",
        text: "#E8F5E9",
        textMuted: "#A9C4AE",
        accent: "#80B88A",
        accentContrast: "#0F2417",
        border: "#35553F",
        borderStrong: "#6F9C7B",
        focus: "#E0B872",
        success: "#80B88A",
        warning: "#F2B84B",
        danger: "#F28B82",
        chart1: "#80B88A",
        chart2: "#E0B872",
        chart3: "#6CB8D6",
        chart4: "#D98BB8",
      },
    },
  },
};

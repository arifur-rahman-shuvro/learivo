import type { StyleTokens, ThemeDefinition } from "../types.ts";

/**
 * Midnight: pure black, for OLED screens (a black pixel is off, so it also saves battery). Depth comes
 * from hairline borders and small steps of grey, not shadows, which do not show on black. One accent,
 * a cool mint like the edge of an aurora. Dark only.
 */
const style: StyleTokens = {
  fontHeading: '"Inter Variable", system-ui, sans-serif',
  fontBody: '"Inter Variable", system-ui, sans-serif',
  fontMono: '"JetBrains Mono Variable", ui-monospace, monospace',
  radiusControl: "10px",
  radiusCard: "16px",
  radiusPill: "999px",
  borderWidth: "1px",
  shadowCard: "none",
  shadowRaised: "0 0 0 1px rgb(255 255 255 / 0.07)",
  buttonShadow: "0 0 0 1px rgb(94 234 212 / 0.3)",
  buttonShadowHover: "0 0 20px rgb(94 234 212 / 0.3)",
  surfaceTexture: "none",
  pageBackground: "#000000",
  ringCap: "round",
  ringGlow: "drop-shadow(0 0 4px rgb(94 234 212 / 0.5))",
  motionFast: "140ms",
  motionBase: "240ms",
  ease: "cubic-bezier(0.2, 0.7, 0.2, 1)",
};

export const midnightTheme: ThemeDefinition = {
  id: "midnight",
  name: "Midnight",
  description: "Pure black with quiet stars and a slow aurora.",
  defaultMode: "dark",
  modes: {
    dark: {
      style,
      colors: {
        bg: "#000000",
        surface1: "#0A0B0D",
        surface2: "#111317",
        surface3: "#191C21",
        text: "#F4F5F7",
        textMuted: "#A0A5AE",
        accent: "#5EEAD4",
        accentContrast: "#021412",
        border: "#20242A",
        borderStrong: "#6B7280",
        focus: "#99F6E4",
        success: "#4ADE80",
        warning: "#FBBF24",
        danger: "#F87171",
        chart1: "#5EEAD4",
        chart2: "#A78BFA",
        chart3: "#FBBF24",
        chart4: "#F472B6",
      },
    },
  },
};

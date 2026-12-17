import type { StyleTokens, ThemeDefinition } from "../types.ts";

/**
 * Thunderstorm: a night storm over a dark coast. Obsidian and storm navy surfaces, cloud-charcoal
 * borders and one cold lightning-silver accent. Cards are slightly see-through (storm.css) so the
 * sky shows at the edges. Dark only.
 */
const style: StyleTokens = {
  fontHeading: '"Inter Variable", system-ui, sans-serif',
  fontBody: '"Inter Variable", system-ui, sans-serif',
  fontMono: '"JetBrains Mono Variable", ui-monospace, monospace',
  radiusControl: "10px",
  radiusCard: "16px",
  radiusPill: "999px",
  borderWidth: "1px",
  shadowCard: "0 1px 0 rgb(170 184 202 / 0.05) inset, 0 8px 24px rgb(0 0 0 / 0.35)",
  shadowRaised: "0 0 0 1px rgb(170 184 202 / 0.08), 0 12px 32px rgb(0 0 0 / 0.45)",
  buttonShadow: "0 0 0 1px rgb(170 184 202 / 0.28), 0 0 14px rgb(98 127 159 / 0.25)",
  buttonShadowHover: "0 0 0 1px rgb(170 184 202 / 0.5), 0 0 26px rgb(98 127 159 / 0.45)",
  surfaceTexture: "none",
  pageBackground: "#080B10",
  ringCap: "round",
  ringGlow: "drop-shadow(0 0 5px rgb(157 184 218 / 0.55))",
  motionFast: "140ms",
  motionBase: "260ms",
  ease: "cubic-bezier(0.2, 0.7, 0.2, 1)",
};

export const stormTheme: ThemeDefinition = {
  id: "storm",
  name: "Thunderstorm",
  description: "A dark night storm: heavy clouds, rain, distant lightning and a rough sea.",
  defaultMode: "dark",
  modes: {
    dark: {
      style,
      colors: {
        bg: "#080B10",
        surface1: "#0E141C",
        surface2: "#131C28",
        surface3: "#1B2634",
        text: "#E6ECF4",
        textMuted: "#9FB0C4",
        accent: "#9DB8DA",
        accentContrast: "#06090D",
        border: "#252E3A",
        borderStrong: "#627F9F",
        focus: "#C6D6EA",
        success: "#5FD39A",
        warning: "#E8B44C",
        danger: "#F07178",
        chart1: "#9DB8DA",
        chart2: "#8A7CE0",
        chart3: "#E8B44C",
        chart4: "#E27AA8",
      },
    },
  },
};

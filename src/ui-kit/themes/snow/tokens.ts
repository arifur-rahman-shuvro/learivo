import type { StyleTokens, ThemeDefinition } from "../types.ts";

/**
 * Snow: a quiet alpine lake under falling snow, in two moods. Light is a pearl and periwinkle
 * morning with a pink sunrise; Dark is a midnight navy night with a crescent moon, a dim aurora
 * and one warm cabin window. Cards are slightly see-through (snow.css) so the scene shows at the edges.
 */
const shared = {
  fontHeading: '"Inter Variable", system-ui, sans-serif',
  fontBody: '"Inter Variable", system-ui, sans-serif',
  fontMono: '"JetBrains Mono Variable", ui-monospace, monospace',
  radiusControl: "12px",
  radiusCard: "18px",
  radiusPill: "999px",
  borderWidth: "1px",
  surfaceTexture: "none",
  ringCap: "round" as const,
  motionFast: "140ms",
  motionBase: "260ms",
  ease: "cubic-bezier(0.2, 0.7, 0.2, 1)",
};

const lightStyle: StyleTokens = {
  ...shared,
  shadowCard: "0 1px 0 rgb(255 255 255 / 0.8) inset, 0 8px 24px rgb(56 82 140 / 0.14)",
  shadowRaised: "0 0 0 1px rgb(63 98 200 / 0.1), 0 12px 32px rgb(56 82 140 / 0.2)",
  buttonShadow: "0 0 0 1px rgb(63 98 200 / 0.4), 0 2px 12px rgb(63 98 200 / 0.28)",
  buttonShadowHover: "0 0 0 1px rgb(63 98 200 / 0.6), 0 4px 22px rgb(63 98 200 / 0.42)",
  pageBackground: "#EAF0FB",
  ringGlow: "drop-shadow(0 0 4px rgb(63 98 200 / 0.35))",
};

const darkStyle: StyleTokens = {
  ...shared,
  shadowCard: "0 1px 0 rgb(159 195 242 / 0.06) inset, 0 8px 24px rgb(0 0 0 / 0.4)",
  shadowRaised: "0 0 0 1px rgb(159 195 242 / 0.1), 0 12px 32px rgb(0 0 0 / 0.5)",
  buttonShadow: "0 0 0 1px rgb(159 195 242 / 0.3), 0 0 14px rgb(120 160 220 / 0.25)",
  buttonShadowHover: "0 0 0 1px rgb(159 195 242 / 0.55), 0 0 26px rgb(120 160 220 / 0.45)",
  pageBackground: "#060B18",
  ringGlow: "drop-shadow(0 0 5px rgb(159 195 242 / 0.55))",
};

export const snowTheme: ThemeDefinition = {
  id: "snow",
  name: "Snow",
  description:
    "A quiet alpine lake in falling snow: a pink sunrise by day, a moonlit aurora by night.",
  defaultMode: "light",
  modes: {
    light: {
      style: lightStyle,
      colors: {
        bg: "#EAF0FB",
        surface1: "#F7F9FF",
        surface2: "#EEF2FC",
        surface3: "#E2E9F7",
        text: "#1B2540",
        textMuted: "#56627F",
        accent: "#3F62C8",
        accentContrast: "#FFFFFF",
        border: "#CBD6EC",
        borderStrong: "#6E83B8",
        focus: "#3F5BC0",
        success: "#146142",
        warning: "#7E4F08",
        danger: "#A62B3E",
        chart1: "#3F62C8",
        chart2: "#7448B8",
        chart3: "#8F5B0A",
        chart4: "#B8337A",
      },
    },
    dark: {
      style: darkStyle,
      colors: {
        bg: "#060B18",
        surface1: "#0B1224",
        surface2: "#101A30",
        surface3: "#17233F",
        text: "#E8EEFB",
        textMuted: "#9DAAC8",
        accent: "#9FC3F2",
        accentContrast: "#061020",
        border: "#22304F",
        borderStrong: "#5C78AD",
        focus: "#CFE2FF",
        success: "#62D6A6",
        warning: "#E8B44C",
        danger: "#F2858F",
        chart1: "#9FC3F2",
        chart2: "#B7A6F0",
        chart3: "#E8B44C",
        chart4: "#E58BB5",
      },
    },
  },
};

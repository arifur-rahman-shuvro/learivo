/**
 * Where things are in each Forest picture, as percentages of that picture (so they stay in the
 * right place however the picture is scaled to fit the screen). Measured by eye from the six
 * pictures: re-measure if a picture is replaced.
 */
export interface Box {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface Regions {
  /** Still water the glints slide across. */
  river: Box;
  /** Where the sky gets drifting clouds (light picture only). */
  clouds?: Box;
  /** Waterfall streaks (dark picture only). */
  fall?: Box;
  /** Warm reflections on the water under the sunset (dark picture only). */
  reflection?: Box;
  /** Centre of the sun, for its slow glow. */
  sun: { x: number; y: number };
  /** Horizontal bands of mist. */
  fog: [Box, Box];
}

const fogLight: [Box, Box] = [
  { x: 0, y: 50, w: 100, h: 22 },
  { x: 0, y: 66, w: 100, h: 22 },
];
const fogDark: [Box, Box] = [
  { x: 0, y: 50, w: 100, h: 20 },
  { x: 0, y: 66, w: 100, h: 20 },
];

export const REGIONS: Record<string, Regions> = {
  "light-phone": {
    river: { x: 22, y: 90, w: 56, h: 7 },
    clouds: { x: 0, y: 8, w: 100, h: 28 },
    sun: { x: 22, y: 10 },
    fog: fogLight,
  },
  "light-tablet": {
    river: { x: 26, y: 89, w: 54, h: 8 },
    clouds: { x: 0, y: 5, w: 100, h: 30 },
    sun: { x: 12, y: 9 },
    fog: fogLight,
  },
  "light-wide": {
    river: { x: 20, y: 90.5, w: 62, h: 7.5 },
    clouds: { x: 0, y: 3, w: 100, h: 34 },
    sun: { x: 15, y: 8 },
    fog: fogLight,
  },
  "dark-phone": {
    river: { x: 36, y: 89, w: 62, h: 9 },
    fall: { x: 64, y: 84.5, w: 23, h: 6.2 },
    reflection: { x: 52, y: 90, w: 30, h: 7 },
    sun: { x: 30, y: 46 },
    fog: fogDark,
  },
  "dark-tablet": {
    river: { x: 38, y: 89.5, w: 58, h: 9 },
    fall: { x: 66, y: 86, w: 19, h: 5.5 },
    reflection: { x: 56, y: 91, w: 26, h: 6.5 },
    sun: { x: 34, y: 47 },
    fog: fogDark,
  },
  "dark-wide": {
    river: { x: 50, y: 90.5, w: 50, h: 8.5 },
    fall: { x: 71, y: 82.5, w: 13.5, h: 8.5 },
    reflection: { x: 62, y: 92, w: 28, h: 6.5 },
    sun: { x: 33, y: 51 },
    fog: fogDark,
  },
};

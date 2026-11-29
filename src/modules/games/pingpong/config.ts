/*
 * Mini ping pong: every number that tunes the feel lives here (no other file has a magic number).
 *
 * The table is seen from above, in metres, with the official singles proportions: x runs across the
 * 1.525 m width, y runs along the 2.74 m length, z is the height above the table top. Player 0 stands
 * at the bottom (large y), player 1 at the top (y near 0), the net is at y = 1.37. The ball is simulated
 * in 3D (x, y, z) and drawn on the table plane with a shadow, so bounce, net clearance and serves behave
 * like the real sport. Nothing here touches the screen, so all of it can be unit tested.
 */
export type Player = 0 | 1;
export type Rnd = () => number;
export type Mode = "ai" | "local" | "practice";
export type Level = "easy" | "normal" | "hard" | "expert";
export type PracticeSpeed = "slow" | "normal" | "fast";

/** Standard singles table (ITTF), in metres. */
export const TABLE = {
  w: 1.525,
  l: 2.74,
  /** The net crosses the middle of the length. */
  netY: 1.37,
  netH: 0.1525,
  /** The net posts stand this far outside the table's sides; a ball passing outside misses the net. */
  postOut: 0.1525,
} as const;

/** The ball is 40 mm across; the drawing makes it larger so it can be seen (BALL_VISUAL). */
export const BALL_R = 0.02;
export const BALL_VISUAL = 2.3;

export const PADDLE = {
  halfW: 0.14,
  /** The paddle stands just beyond the table's end line. */
  inset: 0.14,
  /** Highest point above the table top the paddle can reach, and the lowest. */
  reachUp: 0.55,
  reachDown: -0.1,
  /** Fastest a paddle can travel sideways (finger or computer), metres per second. */
  maxSpeed: 4.5,
  /** How quickly the paddle follows the finger (per second); higher is snappier. */
  follow: 22,
  /** The bat also moves along the table: back for the backswing, forward for the stroke (metres from the end line). */
  backReach: 0.18,
  /** Up to just short of the net: the bat can go anywhere on its own half. */
  forwardReach: 1.33,
  /** Fastest forward or backward stroke, metres per second. */
  maxSpeedD: 6.5,
  /** How quickly the bat follows the finger along the table (per second); a stroke needs to be snappy. */
  followD: 22,
} as const;
export const PADDLE_Y: Record<Player, number> = {
  0: TABLE.l + PADDLE.inset,
  1: -PADDLE.inset,
};

export const PHYSICS = {
  /** Fixed simulation step; the screen frame rate never changes the physics. */
  step: 1 / 120,
  /** Most steps run for one frame (a slow phone catches up, a hidden tab does not). */
  maxSteps: 12,
  /**
   * Real gravity is 9.81, but real table tennis is far too quick to follow on a phone. Time here runs
   * about twice as slow as the real sport, so gravity is a quarter of 9.81 and speeds are half; the arcs
   * have the real shape.
   */
  gravity: 2.45,
  /** Air drag: the share of speed lost per second. */
  drag: 0.05,
  /** Vertical energy kept on a table bounce. */
  restitution: 0.88,
  /** Horizontal speed lost on a table bounce. */
  bounceFriction: 0.07,
  /** Magnus effect: sideways and up/down acceleration from spin, per m/s of ball speed. */
  sideCurve: 0.55,
  topDip: 0.4,
  maxSideAccel: 1.6,
  maxTopAccel: 1.4,
  /** Spin fades by this share per second, and is mostly lost on a table bounce. */
  spinDecay: 0.15,
  bounceSpinKeep: 0.6,
  /** Topspin speeds the ball up off the table (and backspin slows it) by this much at full spin. */
  bounceTopKick: 0.55,
  /** Sidespin kicks the ball sideways off the table by this many m/s at full spin. */
  bounceSideKick: 1.5,
  /** A ball that skims the top of the net by less than this just clips the cord and carries on. */
  cordBand: 0.022,
  /** The ball is lost when it falls this far below the table top. */
  floor: -0.8,
  /** The ball never takes longer than this to settle (seconds) or the point is decided. */
  maxFlight: 6,
} as const;

/** Shots. Power runs from 0 (a soft push) to 1 (an all-out smash). */
export const SHOT = {
  /** Speed along the table (m/s) at power 0 and at power 1. */
  speedMin: 2.0,
  speedMax: 5.2,
  /** How far past the net the ball lands (m) at power 0 and 1: a full-power smash lands past the end line. */
  depthMin: 0.28,
  depthMax: 1.43,
  /** Power starts here, then adds the incoming ball's speed and the paddle's own speed. */
  base: 0.22,
  fromBall: 0.35,
  /** Pace from the stroke: the forward swing counts most, the sideways sweep a little. */
  fromSwing: 0.5,
  fromSweep: 0.2,
  /** Rally length adds a little power (up to rallyCap), so long rallies speed up. */
  rallyGain: 0.012,
  rallyCap: 0.4,
  /** Ball speeds (m/s) that count as the slowest and fastest incoming ball. */
  ballSlow: 2.0,
  ballFast: 5.2,
  /** When a shot cannot be kept on the table the player eases off by these shares; a shot above noEase power never does. */
  easeSteps: [0.9, 0.8, 0.7, 0.6, 0.5],
  noEase: 0.9,
  /** Where on the paddle the ball lands sets the angle: share of the half table width at the paddle's edge. */
  angleFromOffset: 0.62,
  angleFromSpeed: 0.22,
  /** The ball never aims closer than this to a side line (m). */
  sideMargin: 0.07,
  /**
   * Spin from the stroke, like a real bat: a fast forward swing brushes the ball up and over (topspin);
   * a slow or backward-moving bat slides under it (backspin, a push or chop). The pivot is the swing
   * speed (0 to 1) that gives no spin at all.
   */
  topPivot: 0.35,
  topGain: 1.8,
  /** A ball hit this high (m above the table) is struck flat and fast (a smash): less spin. */
  flatHeight: 0.22,
  flatSpin: 0.6,
  /** Sidespin from sweeping the bat sideways, and from catching the ball off-centre in a swing. */
  sweepSpin: 1.1,
  edgeSpin: 0.3,
  /** Serve spin from the toss-strike stroke. */
  serveTop: 1.0,
  serveTopMax: 0.7,
  /** A hit this close to the paddle middle (share of half width) is a perfect hit; this much power is a smash. */
  perfectZone: 0.25,
  smashPower: 0.82,
  /** Share of a sideways landing error the planner corrects (the rest is the curve of the spin). */
  curveFix: 0.6,
  /** The ball should clear the net by at least this much (m) for a shot to count as clearing it. */
  netMargin: 0.035,
  /** Candidate launch heights tried by the planner (m/s). */
  vzMin: -0.5,
  vzMax: 3.2,
  /** The planner tries launch speeds in coarse steps, then in fine steps around the best one. */
  vzCoarse: 0.12,
  vzFine: 0.01,
} as const;

/** The assisted quick serve: the server taps, the game tosses the ball, lets it fall and strikes it. */
export const SERVE = {
  tossZ: 0.18,
  /** At least 16 cm above the start (the real rule); the toss rises this high. */
  tossRise: 0.3,
  strikeZ: 0.26,
  speed: 2.3,
  /** First bounce on the server's half and second bounce on the receiver's half, as depths (m). */
  firstDepth: 0.55,
  secondDepth: 0.7,
  /** Serve aim across the table from where the paddle stands and how it moves. */
  crossFromPaddle: 0.6,
  crossFromSpeed: 0.12,
} as const;

/** How the match moves between points. Times in seconds. */
export const FLOW = {
  countdown: 3,
  countdownStep: 0.8,
  /** A computer server waits this long before tossing. */
  serveDelay: 0.9,
  pointHold: 1.25,
  letHold: 0.9,
  setHold: 1.9,
  restart: 0.35,
  /** The first moments after Resume are slow to give the fingers time to find the paddles. */
  grace: 0.9,
  /** Pops up at these rally lengths. */
  milestones: [5, 10, 20, 30],
} as const;

export const PRACTICE: Record<PracticeSpeed, number> = { slow: 0.78, normal: 1, fast: 1.25 };

export interface AiCfg {
  label: string;
  blurb: string;
  /** The AI starts moving this long after the opponent hits (seconds). */
  reaction: number;
  /** How fast its paddle can move (m/s). */
  speed: number;
  /** Size of the random aiming error, in metres. */
  error: number;
  /** Chance per incoming ball that it misjudges badly. */
  mistake: number;
  /** 0 to 1: how much it tries to hit the ball away from the human. */
  placement: number;
  /** Extra power it puts into its shots (0 to 0.5), and how much that power wobbles. */
  drive: number;
  wobble: number;
  /** How often it pushes a low ball with a slow stroke (backspin) instead of driving it (0 to 1). */
  push: number;
}

export const LEVELS: Record<Level, AiCfg> = {
  easy: {
    label: "Easy",
    blurb: "Slow to react, often misses",
    reaction: 0.3,
    speed: 1.5,
    error: 0.1,
    mistake: 0.2,
    placement: 0,
    drive: 0,
    wobble: 0.1,
    push: 0.1,
  },
  normal: {
    label: "Normal",
    blurb: "A fair rally partner",
    reaction: 0.2,
    speed: 2.2,
    error: 0.055,
    mistake: 0.09,
    placement: 0.35,
    drive: 0.04,
    wobble: 0.1,
    push: 0.2,
  },
  hard: {
    label: "Hard",
    blurb: "Quick and aims away from you",
    reaction: 0.13,
    speed: 2.8,
    error: 0.035,
    mistake: 0.05,
    placement: 0.75,
    drive: 0.07,
    wobble: 0.08,
    push: 0.3,
  },
  expert: {
    label: "Expert",
    blurb: "Rarely misses, plays the angles",
    reaction: 0.08,
    speed: 3.2,
    error: 0.018,
    mistake: 0.02,
    placement: 1,
    drive: 0.1,
    wobble: 0.06,
    push: 0.3,
  },
};
/** The practice ball machine: always gets the ball back, gently, to somewhere near the middle. */
export const MACHINE: AiCfg = {
  label: "Ball machine",
  blurb: "Returns every ball, gently",
  reaction: 0,
  speed: 4,
  error: 0.02,
  mistake: 0,
  placement: 0,
  drive: -0.12,
  wobble: 0.05,
  push: 0,
};
export const LEVEL_ORDER: readonly Level[] = ["easy", "normal", "hard", "expert"];

export interface Rules {
  /** Points to win a set: 5, 7, 11 or 21. */
  target: 5 | 7 | 11 | 21;
  winBy: number;
  /** Sets in the match: 1, 3 or 5 (best of). */
  bestOf: 1 | 3 | 5;
}
export const DEFAULT_RULES: Rules = { target: 11, winBy: 2, bestOf: 3 };
export const TARGETS: readonly Rules["target"][] = [5, 7, 11, 21];
export const BEST_OF: readonly Rules["bestOf"][] = [1, 3, 5];

export interface Theme {
  label: string;
  bg: string;
  table: string;
  tableAlt: string;
  line: string;
  ball: string;
  p0: string;
  p1: string;
}
export const THEMES: Record<string, Theme> = {
  midnight: {
    label: "Midnight",
    bg: "#0d1426",
    table: "#1b3a8a",
    tableAlt: "#1f43a0",
    line: "#ffffff",
    ball: "#ffd23f",
    p0: "#ff6b6b",
    p1: "#2ec4b6",
  },
  forest: {
    label: "Forest",
    bg: "#0c1a14",
    table: "#1f6b46",
    tableAlt: "#247a50",
    line: "#f4f1e6",
    ball: "#ffffff",
    p0: "#ff9f1c",
    p1: "#a78bfa",
  },
  sunset: {
    label: "Sunset",
    bg: "#24121f",
    table: "#9a3b5b",
    tableAlt: "#ab4467",
    line: "#fff4e6",
    ball: "#fff07a",
    p0: "#4cc9f0",
    p1: "#b8f27a",
  },
};
export const THEME_ORDER = ["midnight", "forest", "sunset"] as const;
export type ThemeId = (typeof THEME_ORDER)[number];

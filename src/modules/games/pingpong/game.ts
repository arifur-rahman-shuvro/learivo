import { AiPlayer } from "./ai.ts";
import {
  FLOW,
  LEVELS,
  MACHINE,
  PADDLE,
  PADDLE_Y,
  PHYSICS as P,
  PRACTICE,
  SERVE,
  SHOT,
  TABLE,
  type Level,
  type Mode,
  type Player,
  type PracticeSpeed,
  type Rnd,
  type Rules,
} from "./config.ts";
import {
  clamp,
  clampX,
  movePaddle,
  newWorld,
  nextBounce,
  other,
  reachedPaddle,
  sideOfBat,
  returnShot,
  serveShot,
  speedOf,
  stepBall,
  toss,
  type BallEvent,
  type Hit,
  type World,
} from "./physics.ts";
import { RallyRules, type Reason, type Verdict } from "./rules.ts";
import { awardPoint, isDeuce, matchPointFor, newScore, serverFor, type Score } from "./scoring.ts";

/*
 * The match: a state machine that owns the clock and the dice and knows nothing about the screen. The
 * physics (physics.ts) reports what happens to the ball, the rules (rules.ts) decide what it means, and
 * this decides what happens next. Time goes in through `advance(seconds)` and the physics runs in fixed
 * steps, so the same inputs always give the same game. A renderer asks `view()` what to draw.
 *
 *   idle -> countdown -> serve -> toss -> rally -> point -> (serve | setComplete -> countdown | matchComplete)
 *   a let: rally -> let -> serve;   any playing phase <-> paused;   any phase -> restarting -> countdown
 */
export type Phase =
  | "idle"
  | "countdown"
  | "serve"
  | "toss"
  | "rally"
  | "point"
  | "let"
  | "paused"
  | "setComplete"
  | "matchComplete"
  | "restarting";

export type GameEvent =
  | { type: "tick"; n: number }
  | { type: "toss"; server: Player }
  | { type: "hit"; hit: Hit; rally: number; combo: number }
  | { type: "bounce"; side: Player; speed: number }
  | { type: "net"; kind: "cord" | "block" }
  | { type: "milestone"; rally: number }
  | { type: "point"; winner: Player | null; rally: number; reason: Reason }
  | { type: "let" }
  | { type: "setEnd"; winner: Player }
  | { type: "matchEnd"; winner: Player }
  | { type: "matchPoint"; player: Player }
  | { type: "pause" }
  | { type: "resume" };

export interface PlayerStats {
  points: number;
  hits: number;
  perfect: number;
  smashes: number;
  maxCombo: number;
  maxSpeed: number;
}
export interface Stats {
  players: [PlayerStats, PlayerStats];
  longestRally: number;
  rallies: number;
  lets: number;
  /** Seconds of play (the clock does not run while paused). */
  seconds: number;
}
const blank = (): PlayerStats => ({
  points: 0,
  hits: 0,
  perfect: 0,
  smashes: 0,
  maxCombo: 0,
  maxSpeed: 0,
});

export interface GameOptions {
  mode: Mode;
  rules: Rules;
  /** The computer's level (mode "ai"). */
  level?: Level;
  practiceSpeed?: PracticeSpeed;
  /** Computer players for each side; only for tests that play two computers against each other. */
  bots?: [Level | null, Level | null];
  rnd?: Rnd;
  onEvent?: (e: GameEvent) => void;
}

export interface Effect {
  kind: "hit" | "bounce" | "net";
  x: number;
  y: number;
  z: number;
  age: number;
  player: Player | null;
  perfect: boolean;
  smash: boolean;
  /** The spin the shot was given (-1 to 1): top is topspin when positive; side is to the right when positive. */
  top: number;
  side: number;
}

export interface BatView {
  x: number;
  /** Along the table from the end line toward the net (m). */
  d: number;
  /** Forward speed (m/s) and sideways speed (m/s). */
  vd: number;
  vx: number;
  /** +1 shows the red rubber, -1 the black, and 0 is the bat turning edge-on. */
  flip: number;
  /** Recent positions of a fast-moving bat, oldest first, with their age in seconds. */
  swoosh: { x: number; d: number; age: number }[];
}

export interface View {
  phase: Phase;
  ball: {
    x: number;
    y: number;
    z: number;
    vx: number;
    vy: number;
    vz: number;
    top: number;
    side: number;
    visible: boolean;
  };
  paddles: [number, number];
  bats: [BatView, BatView];
  score: Score;
  server: Player;
  /** A person serving has to tap: who that is, while the game waits for them. */
  serveWait: Player | null;
  /** 3, 2, 1 while counting down, otherwise 0. */
  count: number;
  trail: { x: number; y: number; z: number }[];
  rally: number;
  /** 0 to 1, the ball's speed against the fastest it can go. */
  speed: number;
  effects: Effect[];
  /** Who won the last point (null in practice, or when none was played). */
  pointWinner: Player | null;
  /** Why the last point ended, and whether it was a let. */
  reason: Reason | null;
  matchPoint: Player | null;
  deuce: boolean;
  winner: Player | null;
  /** Seconds in the current phase. */
  phaseTime: number;
  mode: Mode;
  /** Training: where the ball will bounce next (practice only). */
  marker: { x: number; y: number } | null;
}

const TRAIL = 14;

export class Game {
  readonly mode: Mode;
  readonly rules: Rules;
  phase: Phase = "idle";
  world: World = newWorld();
  readonly judge = new RallyRules();
  score: Score = newScore(0);
  stats: Stats = this.freshStats();
  winner: Player | null = null;
  rally = 0;
  version = 0;

  private readonly rnd: Rnd;
  private readonly onEvent?: (e: GameEvent) => void;
  private readonly bots: [AiPlayer | null, AiPlayer | null];
  private readonly speedScale: number;
  private clock = 0;
  private acc = 0;
  private phaseT = 0;
  private lastTick = 0;
  private pausedFrom: Phase = "idle";
  private grace = 0;
  private hitId = 0;
  private hitAt = 0;
  private pointWinner: Player | null = null;
  private reason: Reason | null = null;
  private pending: { setWon: Player | null; matchWon: Player | null } = {
    setWon: null,
    matchWon: null,
  };
  private combo: [number, number] = [0, 0];
  /** Which rubber faces the ball: +1 the red forehand side, -1 the black backhand side, per player. */
  private face: [number, number] = [1, 1];
  /** The bat's face as drawn: it turns through 0 when the player changes sides. */
  private flip: [number, number] = [1, 1];
  /** Where each bat has just been, while it moves fast: drawn as the swoosh of the swing. */
  private swoosh: [{ x: number; d: number; at: number }[], { x: number; d: number; at: number }[]] =
    [[], []];
  /** A computer player's stroke shows as a short swing; seconds left. */
  private bump: [number, number] = [0, 0];
  private trail: { x: number; y: number; z: number }[] = [];
  private effects: {
    kind: Effect["kind"];
    x: number;
    y: number;
    z: number;
    at: number;
    hit?: Hit;
    spin?: { top: number; side: number };
  }[] = [];
  private marker: { x: number; y: number } | null = null;
  private stepCount = 0;
  private ev: BallEvent[] = [];

  constructor(o: GameOptions) {
    this.mode = o.mode;
    this.rules = o.rules;
    this.rnd = o.rnd ?? Math.random;
    this.onEvent = o.onEvent;
    const lv: [Level | null, Level | null] = o.bots ?? [
      null,
      o.mode === "ai" ? (o.level ?? "normal") : null,
    ];
    this.bots = [
      lv[0] ? new AiPlayer(LEVELS[lv[0]], 0, this.rnd) : null,
      lv[1] ? new AiPlayer(LEVELS[lv[1]], 1, this.rnd) : null,
    ];
    // Practice: the ball machine stands where the opponent would.
    if (o.mode === "practice") this.bots[1] = new AiPlayer(MACHINE, 1, this.rnd);
    this.speedScale = o.mode === "practice" ? PRACTICE[o.practiceSpeed ?? "normal"] : 1;
    this.applyBotSpeeds();
  }

  private freshStats(): Stats {
    return { players: [blank(), blank()], longestRally: 0, rallies: 0, lets: 0, seconds: 0 };
  }
  private applyBotSpeeds() {
    for (const p of [0, 1] as const) {
      this.world.paddles[p].maxSpeed = this.bots[p]?.speed ?? PADDLE.maxSpeed;
    }
  }
  private emit(e: GameEvent) {
    this.onEvent?.(e);
  }
  private go(phase: Phase) {
    this.phase = phase;
    this.phaseT = 0;
    this.version++;
  }

  /** From the menu into the first countdown. */
  start() {
    if (this.phase !== "idle") return;
    this.beginCountdown();
  }

  private beginCountdown() {
    this.lastTick = 0;
    this.go("countdown");
    this.emit({ type: "tick", n: FLOW.countdown });
    this.lastTick = FLOW.countdown;
    this.restBall(serverFor(this.score, this.rules));
  }

  /** A fresh match with the same settings. The old one fades out for a moment. */
  restart() {
    if (this.phase === "restarting") return;
    this.go("restarting");
  }
  private reset() {
    this.world = newWorld();
    this.applyBotSpeeds();
    this.score = newScore(0);
    this.stats = this.freshStats();
    this.winner = null;
    this.rally = 0;
    this.combo = [0, 0];
    this.face = [1, 1];
    this.flip = [1, 1];
    this.bump = [0, 0];
    this.swoosh = [[], []];
    this.trail = [];
    this.effects = [];
    this.marker = null;
    this.pointWinner = null;
    this.reason = null;
    this.pending = { setWon: null, matchWon: null };
    this.hitId = 0;
    for (const b of this.bots) b?.reset();
    this.clock = 0;
    this.acc = 0;
  }

  pause() {
    if (this.phase === "paused" || this.phase === "idle" || this.phase === "restarting") return;
    if (this.phase === "matchComplete") return;
    this.pausedFrom = this.phase;
    this.go("paused");
    this.emit({ type: "pause" });
  }
  resume() {
    if (this.phase !== "paused") return;
    const back = this.pausedFrom;
    this.go(back);
    // A moment to get the fingers back on the screen before the ball moves again.
    if (back === "rally" || back === "toss") this.grace = FLOW.grace;
    this.emit({ type: "resume" });
  }

  /** Where the finger or the keyboard wants this player's paddle. Ignored for computer players. */
  setTarget(p: Player, x: number) {
    if (this.bots[p]) return;
    this.world.paddles[p].target = clampX(x);
  }
  /** Where along the table the player wants the bat (m from the end line, toward the net). */
  setDepth(p: Player, d: number) {
    if (this.bots[p]) return;
    this.world.paddles[p].targetD = clamp(d, -PADDLE.backReach, PADDLE.forwardReach);
  }
  nudgeDepth(p: Player, dd: number) {
    this.setDepth(p, this.world.paddles[p].targetD + dd);
  }
  /** Nudges the target by `dx` (keyboard play). */
  nudge(p: Player, dx: number) {
    this.setTarget(p, this.world.paddles[p].target + dx);
  }

  /** A person asks to serve: only the server, only while the game waits for the serve. */
  serve(p: Player): boolean {
    if (this.phase !== "serve" || this.judge.server !== p || this.bots[p]) return false;
    this.startToss();
    return true;
  }

  /** Moves the match on by `dt` seconds. Safe to call with any dt; large gaps are cut short. */
  advance(dt: number) {
    if (!(dt > 0)) return; // zero, negative or not a number
    if (this.phase === "idle" || this.phase === "paused" || this.phase === "matchComplete") {
      if (this.phase === "matchComplete") this.phaseT += Math.min(dt, 0.1);
      return;
    }
    this.acc += Math.min(Math.max(dt, 0), P.step * P.maxSteps);
    while (this.acc >= P.step) {
      this.acc -= P.step;
      this.tick(P.step);
      if ((this.phase as Phase) === "paused" || (this.phase as Phase) === "matchComplete") break;
    }
  }

  private botTargets() {
    const playing = this.phase === "rally";
    for (const p of [0, 1] as const) {
      const bot = this.bots[p];
      if (!bot) continue;
      const o = other(p);
      this.world.paddles[p].target = bot.update(this.world, {
        t: this.clock,
        incoming: playing && this.judge.hitter === o,
        hitAt: this.hitAt,
        bounced: this.judge.bounced,
        opponentX: this.world.paddles[o].x,
        ballId: this.hitId,
      });
    }
  }

  /** Turns each bat's face toward the ball it is about to hit, and winds down the computer's swing. */
  private bats(dt: number) {
    const b = this.world.ball;
    for (const p of [0, 1] as const) {
      const paddle = this.world.paddles[p];
      if (this.phase === "rally" && this.judge.hitter === other(p)) {
        const off = b.x - paddle.x;
        if (Math.abs(off) > 0.02) this.face[p] = off > 0 ? 1 : -1;
      }
      const to = this.face[p];
      const step = dt / 0.14;
      this.flip[p] = clamp(this.flip[p] + Math.sign(to - this.flip[p]) * step * 2, -1, 1);
      if (Math.abs(this.flip[p] - to) < step * 2) this.flip[p] = to;
      this.bump[p] = Math.max(0, this.bump[p] - dt);
      const trail = this.swoosh[p];
      const bat = this.batView(p);
      if (this.stepCount % 2 === 0 && (Math.abs(bat.vd) > 0.8 || Math.abs(bat.vx) > 1.1)) {
        trail.push({ x: bat.x, d: bat.d, at: this.clock });
      }
      while (trail.length > 0 && this.clock - trail[0]!.at > 0.2) trail.shift();
    }
  }

  private tick(dt: number) {
    this.bats(dt);
    this.clock += dt;
    this.phaseT += dt;
    this.stepCount++;
    if (this.phase === "rally" || this.phase === "toss") this.stats.seconds += dt;
    this.botTargets();

    switch (this.phase) {
      case "restarting":
        this.moveOnly(dt);
        if (this.phaseT >= FLOW.restart) {
          this.reset();
          this.beginCountdown();
        }
        break;
      case "countdown": {
        this.moveOnly(dt);
        this.restBall(serverFor(this.score, this.rules));
        const n = FLOW.countdown - Math.floor(this.phaseT / FLOW.countdownStep);
        if (n < this.lastTick && n > 0) {
          this.lastTick = n;
          this.emit({ type: "tick", n });
        }
        if (this.phaseT >= FLOW.countdown * FLOW.countdownStep) this.beginServe();
        break;
      }
      case "serve":
        this.moveOnly(dt);
        this.restBall(this.judge.server);
        if (this.bots[this.judge.server] && this.phaseT >= FLOW.serveDelay) this.startToss();
        break;
      case "toss":
        if (this.grace > 0) {
          this.grace -= dt;
          this.moveOnly(dt);
          break;
        }
        this.moveOnly(dt);
        this.tossStep(dt);
        break;
      case "rally":
        if (this.grace > 0) {
          this.grace -= dt;
          this.moveOnly(dt);
          break;
        }
        this.rallyStep(dt);
        break;
      case "point":
        this.moveOnly(dt);
        if (this.phaseT >= FLOW.pointHold) {
          if (this.pending.matchWon !== null) {
            this.winner = this.pending.matchWon;
            this.go("matchComplete");
            this.emit({ type: "matchEnd", winner: this.winner });
          } else if (this.pending.setWon !== null) {
            this.go("setComplete");
            this.emit({ type: "setEnd", winner: this.pending.setWon });
          } else this.beginServe();
        }
        break;
      case "let":
        this.moveOnly(dt);
        if (this.phaseT >= FLOW.letHold) this.beginServe();
        break;
      case "setComplete":
        this.moveOnly(dt);
        if (this.phaseT >= FLOW.setHold) this.beginCountdown();
        break;
      default:
        break;
    }
  }

  private moveOnly(dt: number) {
    // Paddles still follow fingers between points; the ball does not move.
    for (const p of this.world.paddles) movePaddle(p, dt);
  }

  /** The ball waits on the server's paddle. */
  private restBall(server: Player) {
    const b = this.world.ball;
    b.x = this.world.paddles[server].x;
    b.y = PADDLE_Y[server];
    b.z = SERVE.tossZ;
    b.vx = b.vy = b.vz = 0;
    b.top = b.side = 0;
  }

  private beginServe() {
    const s = serverFor(this.score, this.rules);
    this.judge.begin(s);
    this.restBall(s);
    this.trail = [];
    this.marker = null;
    this.go("serve");
    const mp = this.mode === "practice" ? null : matchPointFor(this.score, this.rules);
    if (mp !== null) this.emit({ type: "matchPoint", player: mp });
  }

  private startToss() {
    const s = this.judge.server;
    toss(this.world.ball, s, this.world.paddles[s].x);
    this.rally = 0;
    this.combo = [0, 0];
    this.reason = null;
    this.pointWinner = null;
    this.go("toss");
    this.emit({ type: "toss", server: s });
  }

  /** The ball rises and falls; at the right height on the way down the server strikes it. */
  private tossStep(dt: number) {
    const b = this.world.ball;
    this.ev.length = 0;
    stepBall(b, dt, this.ev);
    if (b.vz < 0 && b.z <= SERVE.strikeZ) {
      const s = this.judge.server;
      const paddle = this.world.paddles[s];
      const plan = serveShot(b, s, paddle, this.speedScale);
      this.judge.hit(s);
      this.hitId++;
      this.hitAt = this.clock;
      const hit: Hit = {
        player: s,
        u: 0,
        power: 0,
        perfect: false,
        smash: false,
        speed: Math.hypot(plan.vx, plan.vy),
        top: 0,
        side: b.side,
        legal: plan.legal,
      };
      this.afterHit(hit, true);
      this.go("rally");
    }
  }

  private rallyStep(dt: number) {
    const b = this.world.ball;
    const prevRel: [number, number] = [
      sideOfBat(0, b.y, this.world.paddles[0]),
      sideOfBat(1, b.y, this.world.paddles[1]),
    ];
    this.ev.length = 0;
    movePaddle(this.world.paddles[0], dt);
    movePaddle(this.world.paddles[1], dt);
    stepBall(b, dt, this.ev);
    if (this.stepCount % 2 === 0) {
      this.trail.push({ x: b.x, y: b.y, z: b.z });
      if (this.trail.length > TRAIL) this.trail.shift();
    }
    for (const e of this.ev) {
      let v: Verdict = null;
      if (e.type === "bounce") {
        this.effects.push({
          kind: "bounce",
          x: e.x,
          y: e.y,
          z: 0,
          at: this.clock,
          spin: { top: b.top, side: b.side },
        });
        this.marker = null;
        this.emit({ type: "bounce", side: e.side, speed: e.speed });
        v = this.judge.bounce(e.side);
      } else if (e.type === "net") {
        this.effects.push({ kind: "net", x: e.x, y: TABLE.netY, z: e.z, at: this.clock });
        this.emit({ type: "net", kind: e.kind });
        v = this.judge.net(e.kind);
      } else if (e.type === "floor") {
        v = this.judge.floor();
      }
      if (v) {
        this.resolve(v);
        return;
      }
    }
    for (const p of [0, 1] as const) {
      if (!this.judge.canHit(p)) continue;
      const r = reachedPaddle(prevRel[p], b, p, this.world.paddles[p]);
      if (!r) continue;
      b.x = r.x;
      b.z = r.z;
      const bot = this.bots[p];
      if (bot) {
        // A computer player has no finger: its stroke is chosen, and shown as a short swing.
        this.world.paddles[p].vd = bot.stroke(b.z);
        this.bump[p] = 0.22;
      }
      const opts = { rally: this.rally, scale: this.speedScale, bonus: bot?.bonus() };
      const before = { ...b };
      let hit = returnShot(b, p, this.world.paddles[p], opts);
      if (bot && !hit.legal) {
        // The computer sees that stroke would miss the table and plays a safer, plain one instead.
        Object.assign(b, before);
        this.world.paddles[p].vd = 0.4 * PADDLE.maxSpeedD;
        hit = returnShot(b, p, this.world.paddles[p], { ...opts, bonus: 0 });
      }
      this.judge.hit(p);
      this.hitId++;
      this.hitAt = this.clock;
      this.afterHit(hit, false);
      if (this.mode === "practice" && p === 1) {
        const nb = nextBounce(b);
        this.marker = nb ? { x: nb.x, y: nb.y } : null;
      }
      break;
    }
  }

  private afterHit(h: Hit, isServe: boolean) {
    this.rally++;
    const ps = this.stats.players[h.player];
    ps.hits++;
    if (!isServe && h.perfect) {
      ps.perfect++;
      this.combo[h.player]++;
      ps.maxCombo = Math.max(ps.maxCombo, this.combo[h.player]);
    } else if (!isServe) this.combo[h.player] = 0;
    if (h.smash) ps.smashes++;
    ps.maxSpeed = Math.max(ps.maxSpeed, h.speed);
    this.stats.longestRally = Math.max(this.stats.longestRally, this.rally);
    const b = this.world.ball;
    this.effects.push({ kind: "hit", x: b.x, y: b.y, z: b.z, at: this.clock, hit: h });
    this.emit({ type: "hit", hit: h, rally: this.rally, combo: this.combo[h.player] });
    if ((FLOW.milestones as readonly number[]).includes(this.rally)) {
      this.emit({ type: "milestone", rally: this.rally });
    }
  }

  /** The rules have decided. Exactly one verdict is acted on per rally (the judge goes quiet after it). */
  private resolve(v: Exclude<Verdict, null>) {
    if (v.kind === "let") {
      this.stats.lets++;
      this.reason = null;
      this.go("let");
      this.emit({ type: "let" });
      return;
    }
    this.stats.rallies++;
    const rally = this.rally;
    this.reason = v.reason;
    if (this.mode === "practice") {
      // No score: the rally just ends and a new ball is served.
      this.pointWinner = null;
      this.pending = { setWon: null, matchWon: null };
      this.go("point");
      this.emit({ type: "point", winner: null, rally, reason: v.reason });
      return;
    }
    const r = awardPoint(this.score, this.rules, v.winner);
    this.stats.players[v.winner].points++;
    this.score = r.score;
    this.pointWinner = v.winner;
    this.pending = { setWon: r.setWon, matchWon: r.matchWon };
    this.go("point");
    this.emit({ type: "point", winner: v.winner, rally, reason: v.reason });
  }

  private batView(p: Player): BatView {
    const paddle = this.world.paddles[p];
    // A computer player's swing: a quick push forward and back over the stroke.
    const swing = this.bump[p] > 0 ? Math.sin((1 - this.bump[p] / 0.22) * Math.PI) * 0.3 : 0;
    return {
      x: paddle.x,
      d: paddle.d + swing,
      vd: this.bots[p] ? (this.bump[p] > 0 ? 3 : 0) : paddle.vd,
      vx: paddle.vx,
      flip: this.flip[p],
      swoosh: this.swoosh[p].map((s) => ({ x: s.x, d: s.d, age: this.clock - s.at })),
    };
  }

  /** Where everything is right now, for the renderer. */
  view(): View {
    const b = this.world.ball;
    const phase = this.phase === "paused" ? this.pausedFrom : this.phase;
    const count =
      phase === "countdown"
        ? Math.max(1, FLOW.countdown - Math.floor(this.phaseT / FLOW.countdownStep))
        : 0;
    const mp = this.mode === "practice" ? null : matchPointFor(this.score, this.rules);
    const server = serverFor(this.score, this.rules);
    return {
      phase: this.phase,
      ball: {
        x: b.x,
        y: b.y,
        z: b.z,
        vx: b.vx,
        vy: b.vy,
        vz: b.vz,
        top: b.top,
        side: b.side,
        visible: phase !== "idle" && phase !== "restarting",
      },
      paddles: [this.world.paddles[0].x, this.world.paddles[1].x],
      bats: [this.batView(0), this.batView(1)],
      score: this.score,
      server,
      serveWait: phase === "serve" && !this.bots[server] ? server : null,
      count,
      trail: this.trail,
      rally: this.rally,
      speed: clamp(speedOf(b) / SHOT.speedMax, 0, 1),
      effects: this.effects
        .filter((f) => this.clock - f.at < 0.55)
        .map((f) => ({
          kind: f.kind,
          x: f.x,
          y: f.y,
          z: f.z,
          age: this.clock - f.at,
          player: f.hit?.player ?? null,
          perfect: f.hit?.perfect ?? false,
          smash: f.hit?.smash ?? false,
          top: f.hit?.top ?? f.spin?.top ?? 0,
          side: f.hit?.side ?? f.spin?.side ?? 0,
        })),
      pointWinner: this.pointWinner,
      reason: this.reason,
      matchPoint: mp,
      deuce: this.mode !== "practice" && isDeuce(this.score, this.rules),
      winner: this.winner,
      phaseTime: this.phaseT,
      mode: this.mode,
      marker: this.mode === "practice" ? this.marker : null,
    };
  }
}

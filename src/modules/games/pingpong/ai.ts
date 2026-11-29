import { PADDLE, TABLE, type AiCfg, type Player, type Rnd } from "./config.ts";
import { arrival, clamp, type World } from "./physics.ts";

/** Box-Muller: a normally distributed number from two dice. */
function gauss(rnd: Rnd) {
  return Math.sqrt(-2 * Math.log(rnd() + 1e-9)) * Math.cos(2 * Math.PI * rnd());
}

export interface AiContext {
  /** The match clock in seconds. */
  t: number;
  /** When the opponent last hit the ball, and whether that ball is now coming to this player. */
  incoming: boolean;
  hitAt: number;
  /** The coming ball has already bounced on this player's half. */
  bounced: boolean;
  /** Where the opponent's paddle is. */
  opponentX: number;
  /** An id that changes with every hit, so a new ball is noticed. */
  ballId: number;
}

/**
 * A computer player that plays like a person: it only reacts a moment after the opponent hits, then reads
 * where the ball will arrive (the same physics the game uses, so it allows for bounce and spin), aims a
 * little off by a random amount, sometimes misjudges a ball badly, and tries to place its return away
 * from its opponent. Levels differ in all of these, not in ball speed.
 */
export class AiPlayer {
  private err = 0;
  private seenBall = -1;
  private read: number | null = null;
  private readAt = -1;

  constructor(
    readonly cfg: AiCfg,
    readonly player: Player,
    private readonly rnd: Rnd,
  ) {}

  /** The paddle's top speed for this player. */
  get speed() {
    return this.cfg.speed;
  }

  reset() {
    this.err = 0;
    this.seenBall = -1;
    this.read = null;
    this.readAt = -1;
  }

  /** Extra power this player puts into the next shot. */
  bonus(): number {
    return clamp(this.cfg.drive + gauss(this.rnd) * this.cfg.wobble, -0.4, 0.5);
  }

  /**
   * How the bat moves through this ball (forward speed, m/s): a low ball is sometimes pushed with a slow
   * stroke (backspin), otherwise driven with a forward swing. Better levels drive harder.
   */
  stroke(z: number): number {
    const push = z < 0.09 && this.rnd() < this.cfg.push;
    const swing = push ? 0.06 : 0.42 + this.cfg.drive * 2 + gauss(this.rnd) * this.cfg.wobble;
    return clamp(swing, -0.2, 1) * PADDLE.maxSpeedD;
  }

  /** Returns the x the paddle should head for. */
  update(w: World, c: AiContext): number {
    const mid = TABLE.w / 2;
    if (!c.incoming) {
      this.read = null;
      return mid;
    }
    if (c.ballId !== this.seenBall) {
      // A new ball is coming: decide how well this one will be read.
      this.seenBall = c.ballId;
      this.read = null;
      this.err = gauss(this.rnd) * this.cfg.error;
      if (this.rnd() < this.cfg.mistake) {
        this.err += (this.rnd() < 0.5 ? -1 : 1) * (0.22 + this.rnd() * 0.2);
      }
    }
    if (c.t - c.hitAt < this.cfg.reaction) return w.paddles[this.player].target;
    // Re-read the ball now and then: after a bounce it is more certain than before.
    const key = c.bounced ? 1 : 0;
    if (this.read === null || this.readAt !== key) {
      const a = arrival(w.ball, this.player, c.bounced);
      this.readAt = key;
      this.read = a ? a.x : null;
    }
    if (this.read === null) return mid;
    // Meet the ball off-centre on the paddle so it goes away from the opponent.
    const away = c.opponentX < mid ? 1 : -1;
    const u = this.cfg.placement * 0.7 * away;
    return clamp(this.read - u * PADDLE.halfW + this.err, 0, TABLE.w);
  }
}

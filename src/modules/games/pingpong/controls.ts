import { PADDLE, TABLE, type Player } from "./config.ts";
import { clamp, clampX } from "./physics.ts";

export type Layout = "single" | "split";

/**
 * Keeps track of which finger drives which paddle. In "split" (two players) the lower half of the
 * screen belongs to player 0 and the upper half to player 1; a finger keeps its paddle until it lifts,
 * so a finger that wanders across the middle never takes the other paddle, and two fingers on the same
 * half never fight over one paddle. In "single" every finger drives player 0.
 * Positions are 0 to 1 across and down the table picture. No DOM in here, so it is easy to test.
 */
export class Touches {
  private owner = new Map<number, Player>();
  private held: [number | null, number | null] = [null, null];
  /** 1 is a finger exactly as wide as the table; larger lets a short drag cover the whole table. */
  sensitivity = 1.15;

  constructor(readonly layout: Layout) {}

  /** The paddle x a finger at `nx` asks for. */
  aim(nx: number): number {
    return clampX(TABLE.w / 2 + (nx - 0.5) * TABLE.w * this.sensitivity);
  }

  /** Whose half a point at `ny` (0 top to 1 bottom) is. */
  playerAt(ny: number): Player {
    return this.layout === "single" || ny >= 0.5 ? 0 : 1;
  }

  /** Whether a finger is down on this player's paddle right now. */
  holding(p: Player): boolean {
    return this.held[p] !== null;
  }

  /**
   * How far along the table the bat goes for a finger at `ny` (0 top to 1 bottom of the picture): at the
   * net side of the player's half the bat is fully forward, at the far edge it is drawn all the way
   * back. Sliding the finger toward the net is the forward stroke, so a quick slide is a hard shot.
   */
  depth(player: Player, ny: number): number {
    const t = clamp(player === 0 ? (ny - 0.5) / 0.5 : (0.5 - ny) / 0.5, 0, 1);
    return PADDLE.forwardReach - t * (PADDLE.forwardReach + PADDLE.backReach);
  }

  /** A finger lands. Returns the player it drives, the x to aim for and the bat depth, or null if it was ignored. */
  down(id: number, nx: number, ny: number): { player: Player; x: number; d: number } | null {
    if (this.owner.has(id)) return null;
    const player = this.playerAt(ny);
    if (this.held[player] !== null) return null;
    this.owner.set(id, player);
    this.held[player] = id;
    return { player, x: this.aim(nx), d: this.depth(player, ny) };
  }

  move(id: number, nx: number, ny?: number): { player: Player; x: number; d?: number } | null {
    const player = this.owner.get(id);
    if (player === undefined) return null;
    return ny === undefined
      ? { player, x: this.aim(nx) }
      : { player, x: this.aim(nx), d: this.depth(player, ny) };
  }

  /** The finger lifted or the touch was cancelled. Returns the player it was driving. */
  up(id: number): Player | null {
    const player = this.owner.get(id);
    if (player === undefined) return null;
    this.owner.delete(id);
    this.held[player] = null;
    return player;
  }

  /** Forgets every finger (for pause, losing focus, resize). */
  clear() {
    this.owner.clear();
    this.held = [null, null];
  }

  get active(): number {
    return this.owner.size;
  }
}

export const KEY_SPEED = PADDLE.maxSpeed * 0.7;

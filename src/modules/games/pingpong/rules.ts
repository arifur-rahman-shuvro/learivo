import type { Player } from "./config.ts";
import { other } from "./physics.ts";

/*
 * The rules of a singles rally in one place. Physics only reports what happened (a bounce on a half, a
 * net touch, the ball lost, a paddle hit); this decides what it means: a legal serve (own half first,
 * then the receiver's), a let, a return after exactly one bounce, a fault, and who gets the point. It
 * answers once per rally: after a verdict nothing else counts until the next serve begins.
 */
export type Reason =
  | "serve" // a serve that was not legal
  | "out" // a shot that missed the table
  | "net" // a shot that did not get over the net
  | "ownHalf" // a shot that bounced on the hitter's own half
  | "doubleBounce" // the receiver let it bounce twice
  | "missed"; // the receiver did not return it

export type Verdict = null | { kind: "point"; winner: Player; reason: Reason } | { kind: "let" };

type Stage = "idle" | "toss" | "serve" | "rally" | "done";

export class RallyRules {
  stage: Stage = "idle";
  server: Player = 0;
  /** Who made the last hit. */
  hitter: Player | null = null;
  /** The ball has bounced on the receiving half since the last hit. */
  bounced = false;
  /** Bounces on the table since the serve was struck. */
  private serveBounces = 0;
  private netTouched = false;

  /** A new point: the server is about to toss. */
  begin(server: Player) {
    this.server = server;
    this.stage = "toss";
    this.hitter = null;
    this.bounced = false;
    this.serveBounces = 0;
    this.netTouched = false;
  }

  /** `p` strikes the ball. The serve starts the flight; a return starts a new one. */
  hit(p: Player) {
    if (this.stage === "toss" && p === this.server) {
      this.stage = "serve";
    } else if (this.stage === "rally") {
      this.stage = "rally";
    } else return;
    this.hitter = p;
    this.bounced = false;
    this.netTouched = false;
  }

  /** May `p` hit the ball now? Only the receiver, and only after the ball has bounced on their half. */
  canHit(p: Player): boolean {
    return this.stage === "rally" && this.hitter !== null && p !== this.hitter && this.bounced;
  }

  private point(winner: Player, reason: Reason): Verdict {
    this.stage = "done";
    return { kind: "point", winner, reason };
  }

  /** The ball bounced on the table, on player `side`'s half. */
  bounce(side: Player): Verdict {
    const h = this.hitter;
    if (h === null) return null;
    if (this.stage === "serve") {
      const receiver = other(this.server);
      if (this.serveBounces === 0) {
        if (side !== this.server) return this.point(receiver, "serve");
        this.serveBounces = 1;
        return null;
      }
      if (side !== receiver) return this.point(receiver, "serve");
      if (this.netTouched) {
        this.stage = "done";
        return { kind: "let" };
      }
      this.stage = "rally";
      this.bounced = true;
      return null;
    }
    if (this.stage !== "rally") return null;
    if (!this.bounced) {
      if (side === other(h)) {
        this.bounced = true;
        return null;
      }
      return this.point(other(h), "ownHalf");
    }
    // Already bounced once on the receiving half and nobody hit it: the receiver is too late.
    return this.point(h, side === other(h) ? "doubleBounce" : "missed");
  }

  /** The ball touched the net: a cord just flags it (a let if it was a serve that is otherwise good); a block is a fault. */
  net(kind: "cord" | "block"): Verdict {
    if (kind === "cord") {
      this.netTouched = true;
      return null;
    }
    const h = this.hitter;
    if (h === null || (this.stage !== "serve" && this.stage !== "rally")) return null;
    return this.point(other(this.stage === "serve" ? this.server : h), "net");
  }

  /** The ball fell away from the table. */
  floor(): Verdict {
    const h = this.hitter;
    if (h === null) return null;
    if (this.stage === "serve") return this.point(other(this.server), "serve");
    if (this.stage !== "rally") return null;
    return this.bounced ? this.point(h, "missed") : this.point(other(h), "out");
  }
}

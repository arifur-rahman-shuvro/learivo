import { describe, expect, it } from "vitest";
import { RallyRules } from "./rules.ts";

/** Starts a point with player 0 serving and the serve struck. */
function served(server: 0 | 1 = 0) {
  const r = new RallyRules();
  r.begin(server);
  r.hit(server);
  return r;
}

describe("serve", () => {
  it("is good when it bounces on the server's side and then the receiver's", () => {
    const r = served();
    expect(r.bounce(0)).toBeNull();
    expect(r.bounce(1)).toBeNull();
    expect(r.canHit(1)).toBe(true);
    expect(r.canHit(0)).toBe(false);
  });
  it("is a fault when it skips the server's side", () => {
    expect(served().bounce(1)).toEqual({ kind: "point", winner: 1, reason: "serve" });
  });
  it("is a fault when it bounces twice on the server's side", () => {
    const r = served();
    r.bounce(0);
    expect(r.bounce(0)).toEqual({ kind: "point", winner: 1, reason: "serve" });
  });
  it("a serve lost off the table is a fault, and there is no let", () => {
    expect(served().floor()).toEqual({ kind: "point", winner: 1, reason: "serve" });
    const r = served();
    r.bounce(0);
    expect(r.bounce(1)).toBeNull();
    expect(r.stage).toBe("rally");
  });
  it("the receiver cannot hit before the ball has bounced on their side", () => {
    const r = served();
    r.bounce(0);
    expect(r.canHit(1)).toBe(false);
  });
});

describe("rally", () => {
  function rally() {
    const r = served();
    r.bounce(0);
    r.bounce(1);
    r.hit(1); // the return
    return r;
  }
  it("a return must bounce on the opponent's side", () => {
    const r = rally();
    expect(r.bounce(0)).toBeNull();
    expect(r.canHit(0)).toBe(true);
  });
  it("the ball cannot be hit back before it has bounced on the receiver's side", () => {
    const r = rally();
    expect(r.canHit(0)).toBe(false);
    expect(r.canHit(1)).toBe(false);
  });
  it("a return that bounces on the hitter's own side loses the point", () => {
    expect(rally().bounce(1)).toEqual({ kind: "point", winner: 0, reason: "ownHalf" });
  });
  it("a second bounce on the receiver's side loses the point for the receiver", () => {
    const r = rally();
    r.bounce(0);
    expect(r.bounce(0)).toEqual({ kind: "point", winner: 1, reason: "doubleBounce" });
  });
  it("a ball that bounces then leaves the table unreturned is the hitter's point", () => {
    const r = rally();
    r.bounce(0);
    expect(r.floor()).toEqual({ kind: "point", winner: 1, reason: "missed" });
  });
  it("a ball that never touches the table is out and the hitter loses", () => {
    expect(rally().floor()).toEqual({ kind: "point", winner: 0, reason: "out" });
  });
  it("the point is decided exactly once", () => {
    const r = rally();
    expect(r.floor()).not.toBeNull();
    expect(r.floor()).toBeNull();
    expect(r.bounce(0)).toBeNull();
    expect(r.canHit(0)).toBe(false);
  });
});

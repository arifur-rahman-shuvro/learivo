import { describe, expect, it } from "vitest";
import { DEFAULT_RULES, LEVELS, LEVEL_ORDER } from "./config.ts";
import { Game } from "./game.ts";

function seeded(seed: number) {
  let s = seed;
  return () => {
    s = (s * 1664525 + 1013904223) % 4294967296;
    return s / 4294967296;
  };
}
/** Points won by the stronger of two levels across several seeded games of 11. */
function share(strong: "easy" | "normal" | "hard" | "expert", weak: typeof strong) {
  let won = 0;
  let all = 0;
  for (let seed = 1; seed <= 5; seed++) {
    const g = new Game({
      mode: "local",
      rules: { ...DEFAULT_RULES, bestOf: 1, target: 11 },
      bots: [strong, weak],
      rnd: seeded(seed),
    });
    g.start();
    for (let i = 0; i < 120 * 1500 && g.phase !== "matchComplete"; i++) g.advance(1 / 120);
    won += g.stats.players[0].points;
    all += g.stats.players[0].points + g.stats.players[1].points;
  }
  return won / all;
}

describe("computer levels", () => {
  it("get faster and more accurate as the level goes up", () => {
    for (let i = 1; i < LEVEL_ORDER.length; i++) {
      const lo = LEVELS[LEVEL_ORDER[i - 1]!]!;
      const hi = LEVELS[LEVEL_ORDER[i]!]!;
      expect(hi.reaction).toBeLessThan(lo.reaction);
      expect(hi.speed).toBeGreaterThan(lo.speed);
      expect(hi.error).toBeLessThan(lo.error);
      expect(hi.mistake).toBeLessThan(lo.mistake);
    }
  });
  it("a harder level beats an easier one over many points", () => {
    expect(share("hard", "easy")).toBeGreaterThan(0.65);
    expect(share("hard", "normal")).toBeGreaterThan(0.55);
    expect(share("expert", "normal")).toBeGreaterThan(0.6);
  }, 120_000);
});

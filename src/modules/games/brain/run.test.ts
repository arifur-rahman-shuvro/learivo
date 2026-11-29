import { describe, expect, it } from "vitest";
import type { Item } from "./items.ts";
import {
  BOSS,
  advance,
  bossItems,
  current,
  pick,
  score,
  start,
  total,
  type Rules,
  type RunState,
} from "./run.ts";

const item = (k: string, correct = 0): Item => ({
  key: k,
  prompt: k,
  options: ["a", "b", "c"],
  correct,
  explanation: "",
  area: "A",
});
const many = (n: number) => Array.from({ length: n }, (_, i) => item(`i${i}`));
const right = (s: RunState, r: Rules) => advance(pick(s, current(s)!.correct, r));
const wrong = (s: RunState, r: Rules) => advance(pick(s, (current(s)!.correct + 1) % 3, r));

describe("streak", () => {
  const rules: Rules = { kind: "streak" };
  it("counts right answers in a row and ends on the first wrong one", () => {
    let s = start(many(10), rules);
    s = right(s, rules);
    s = right(s, rules);
    s = right(s, rules);
    expect(s.streak).toBe(3);
    const w = pick(s, 1, rules);
    expect(w.over).toBe(true);
    expect(w.streak).toBe(0);
    expect(w.best).toBe(3);
    expect(score(w, rules)).toBe(3);
  });
  it("is won when every item is answered right", () => {
    let s = start(many(3), rules);
    s = right(s, rules);
    s = right(s, rules);
    const last = pick(s, 0, rules);
    expect(last.over).toBe(true);
    expect(last.won).toBe(true);
    expect(score(last, rules)).toBe(3);
  });
  it("a wrong first answer scores nothing and is not a win", () => {
    const s = pick(start(many(3), rules), 2, rules);
    expect(s.over).toBe(true);
    expect(s.won).toBe(false);
    expect(score(s, rules)).toBe(0);
  });
});

describe("answering", () => {
  const rules: Rules = { kind: "count", limit: 5 };
  it("takes one answer per item and ignores a second tap", () => {
    const s = pick(start(many(5), rules), 1, rules);
    expect(pick(s, 0, rules)).toBe(s);
    expect(s.wrong).toBe(1);
  });
  it("ignores an option that does not exist", () => {
    const s = start(many(5), rules);
    expect(pick(s, 7, rules)).toBe(s);
    expect(pick(s, -1, rules)).toBe(s);
  });
  it("Next does nothing until the item is answered", () => {
    const s = start(many(5), rules);
    expect(advance(s)).toBe(s);
  });
  it("stops after the limit even when there are more items", () => {
    let s = start(many(20), rules);
    expect(total(s, rules)).toBe(5);
    for (let i = 0; i < 4; i++) s = right(s, rules);
    const last = pick(s, 0, rules);
    expect(last.over).toBe(true);
    expect(last.right).toBe(5);
  });
  it("uses fewer items when there are fewer than the limit", () => {
    const s = start(many(2), rules);
    expect(total(s, rules)).toBe(2);
    expect(pick(right(s, rules), 0, rules).over).toBe(true);
  });
  it("wrong answers do not end a counted round early", () => {
    let s = start(many(5), rules);
    s = wrong(s, rules);
    s = wrong(s, rules);
    expect(s.over).toBe(false);
  });
  it("an empty round is over at once", () => {
    expect(start([], rules).over).toBe(true);
  });
});

describe("boss", () => {
  const rules: Rules = { kind: "boss", hp: BOSS.hp, hearts: BOSS.hearts };
  const pool = () => bossItems(many(30));
  it("a right answer takes one health and a wrong answer takes one heart", () => {
    let s = start(pool(), rules);
    s = right(s, rules);
    expect(s.hp).toBe(9);
    s = wrong(s, rules);
    expect(s.hearts).toBe(2);
    expect(s.hp).toBe(9);
    expect(s.streak).toBe(0);
  });
  it("after three right in a row every hit does double", () => {
    let s = start(pool(), rules);
    for (let i = 0; i < 3; i++) s = right(s, rules);
    expect(s.hp).toBe(7);
    s = right(s, rules); // fourth in a row
    expect(s.hp).toBe(5);
    s = wrong(s, rules);
    s = right(s, rules);
    expect(s.hp).toBe(4);
  });
  it("is beaten at zero health and never goes below it", () => {
    let s = start(pool(), rules);
    for (let i = 0; i < 20 && !s.over; i++)
      s = pick(s, current(s)!.correct, rules).over
        ? pick(s, current(s)!.correct, rules)
        : right(s, rules);
    expect(s.over).toBe(true);
    expect(s.won).toBe(true);
    expect(s.hp).toBe(0);
    expect(s.hearts).toBe(BOSS.hearts);
  });
  it("is lost when the last heart goes", () => {
    let s = start(pool(), rules);
    s = wrong(s, rules);
    s = wrong(s, rules);
    const last = pick(s, 1, rules);
    expect(last.over).toBe(true);
    expect(last.won).toBe(false);
    expect(last.hearts).toBe(0);
  });
  it("a small pool repeats so the fight can always be finished", () => {
    const items = bossItems(many(3));
    expect(items.length).toBe(BOSS.hp + BOSS.hearts - 1);
    expect(new Set(items.map((i) => i.key)).size).toBe(items.length);
    let s = start(items, rules);
    while (!s.over)
      s = pick(s, current(s)!.correct, rules).over
        ? pick(s, current(s)!.correct, rules)
        : right(s, rules);
    expect(s.won).toBe(true);
  });
  it("an empty pool gives no fight", () => {
    expect(bossItems([])).toEqual([]);
  });
});

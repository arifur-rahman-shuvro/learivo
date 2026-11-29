import { describe, expect, it } from "vitest";
import type { QuestionRecord } from "../../question-bank/data/repo.ts";
import {
  blankQuestion,
  type AnswerSpec,
  type QuestionType,
} from "../../question-bank/domain/model.ts";
import {
  BLANK,
  areaOf,
  bossChoices,
  choiceItems,
  gapItems,
  shuffle,
  statementItems,
} from "./items.ts";

let n = 0;
function q(
  qtype: QuestionType,
  stem: string,
  answer: AnswerSpec,
  path: string[] = ["Anatomy", "Thorax"],
  explanation = "",
): QuestionRecord {
  n++;
  return {
    ...blankQuestion(qtype),
    qtype,
    stem,
    answer,
    path,
    explanation,
    id: `q${n}`,
    status: "active",
    version: 1,
    createdAt: "",
    updatedAt: "",
    nodeId: null,
    tagIds: [],
    collectionIds: [],
  };
}
const sba = (stem: string, right: string, wrong: string[], path?: string[], why = "") =>
  q(
    "sba",
    stem,
    {
      options: [{ text: right, correct: true }, ...wrong.map((text) => ({ text, correct: false }))],
    },
    path,
    why,
  );
const seq = (...v: number[]) => {
  let i = 0;
  return () => v[i++ % v.length]!;
};

describe("shuffle", () => {
  it("keeps every item and does not change the original", () => {
    const a = [1, 2, 3, 4, 5];
    const b = shuffle(a, seq(0.1, 0.9, 0.5, 0.3));
    expect([...b].sort()).toEqual(a);
    expect(a).toEqual([1, 2, 3, 4, 5]);
  });
});

describe("choiceItems", () => {
  it("points `correct` at the right option however the options are shuffled", () => {
    const qs = [sba("Pump?", "Heart", ["Liver", "Kidney", "Lung"])];
    for (let i = 0; i < 20; i++) {
      const [it] = choiceItems(qs, Math.random);
      expect(it!.options[it!.correct]).toBe("Heart");
      expect([...it!.options].sort()).toEqual(["Heart", "Kidney", "Liver", "Lung"]);
    }
  });
  it("skips other types, questions with two right options and repeated options", () => {
    const twoRight = q("sba", "x", {
      options: [
        { text: "a", correct: true },
        { text: "b", correct: true },
      ],
    });
    const same = sba("s", "Heart", ["heart.", "Lung"]);
    const tf = q("true_false", "t", {
      options: [
        { text: "a", correct: true },
        { text: "b", correct: false },
      ],
    });
    expect(choiceItems([twoRight, same, tf])).toEqual([]);
  });
  it("names the area from subject and chapter", () => {
    expect(areaOf(["A", "B", "C"])).toBe("A › B");
    expect(areaOf([])).toBe("Unclassified");
  });
});

describe("statementItems", () => {
  it("gives each statement of a true or false question, with its truth", () => {
    const t = q("true_false", "About the heart", {
      options: [
        { text: "It has four chambers", correct: true },
        { text: "It has two chambers", correct: false },
      ],
    });
    const items = statementItems([t]);
    expect(items.map((i) => [i.prompt, i.options[i.correct]])).toEqual([
      ["It has four chambers", "True"],
      ["It has two chambers", "False"],
    ]);
    expect(items.every((i) => i.note === "About the heart" && i.noteAbove)).toBe(true);
  });
  it("turns a choice question into one true and one false claim", () => {
    const items = statementItems([sba("Pump?", "Heart", ["Liver", "Lung"])], seq(0));
    expect(items).toHaveLength(2);
    const t = items.find((i) => i.options[i.correct] === "True")!;
    const f = items.find((i) => i.options[i.correct] === "False")!;
    expect(t.note).toBe("Answer: Heart");
    expect(f.note).toBe("Answer: Liver");
  });
});

describe("gapItems", () => {
  const fills = [
    q("fill_blank", "The {{1}} pumps blood.", { blanks: [{ accepted: ["heart"] }] }),
    q("fill_blank", "The {{1}} filters blood.", { blanks: [{ accepted: ["kidney"] }] }),
    q("fill_blank", "The {{1}} stores bile.", { blanks: [{ accepted: ["gallbladder"] }] }),
  ];
  it("hides the blank and offers the right word among the student's other answers", () => {
    const items = gapItems(fills, []);
    expect(items).toHaveLength(3);
    for (const it of items) {
      expect(it.prompt).toContain(BLANK);
      expect(it.options).toHaveLength(3);
    }
    const h = items.find((i) => i.prompt.startsWith("The _____ pumps"))!;
    expect(h.options[h.correct]).toBe("heart");
  });
  it("fills other blanks of the same question with their answers", () => {
    const two = q("fill_blank", "The {{1}} sends blood to the {{2}}.", {
      blanks: [{ accepted: ["heart"] }, { accepted: ["lungs"] }],
    });
    const items = gapItems([two, ...fills], []);
    const first = items.find((i) => i.key.endsWith(":b0") && i.key.startsWith(two.id))!;
    expect(first.prompt).toBe("The _____ sends blood to the lungs.");
  });
  it("needs distractors: a lone fill in the blank question makes no gap", () => {
    expect(gapItems([fills[0]!], [])).toEqual([]);
  });
  it("hides a glossary term in an explanation sentence", () => {
    const terms = ["aorta", "ventricle", "atrium", "septum"].map((t, i) => ({
      id: `g${i}`,
      term: t,
      definition: "d",
    }));
    const why = sba(
      "Which vessel?",
      "Aorta",
      ["Vein", "Nerve"],
      undefined,
      "The aorta carries blood from the heart to the body. It is the largest artery.",
    );
    const items = gapItems([why], terms);
    const g = items.find((i) => i.key.includes(":g"))!;
    expect(g.prompt).toBe("The _____ carries blood from the heart to the body.");
    expect(g.options[g.correct]).toBe("aorta");
    expect(g.options).not.toContain("aorta ");
    expect(g.options.filter((o) => o === "aorta")).toHaveLength(1);
  });
  it("keeps the capital the sentence used", () => {
    const terms = ["aorta", "ventricle", "atrium"].map((t, i) => ({
      id: `g${i}`,
      term: t,
      definition: "d",
    }));
    const why = sba(
      "s",
      "a",
      ["b", "c"],
      undefined,
      "Aorta is the largest artery in the whole human body.",
    );
    const g = gapItems([why], terms)[0]!;
    expect(g.options[g.correct]).toBe("Aorta");
  });
});

describe("bossChoices", () => {
  const many = (path: string[], k: number) =>
    Array.from({ length: k }, (_, i) => sba(`${path.join("/")} ${i}`, "r", ["w1", "w2"], path));
  const qs = [
    ...many(["Anatomy", "Thorax"], 5),
    ...many(["Anatomy", "Head"], 5),
    ...many(["Physio", "Renal"], 4),
    ...many(["Tiny", "One"], 2),
  ];
  it("puts the weakest answered area first, then areas with no results, and skips areas with few questions", () => {
    const stats = [
      { name: "Anatomy › Thorax", correct: 9, total: 10 },
      { name: "Anatomy › Head", correct: 3, total: 10 },
    ];
    const c = bossChoices(qs, stats);
    expect(c.map((x) => x.area)).toEqual(["Anatomy › Head", "Anatomy › Thorax", "Physio › Renal"]);
    expect(c[0]!.accuracy).toBeCloseTo(0.3);
    expect(c[2]!.accuracy).toBeNull();
  });
  it("uses the whole bank as the boss when no topic has enough questions", () => {
    const small = [...many(["A", "x"], 2), ...many(["B", "y"], 2), ...many(["C", "z"], 1)];
    expect(bossChoices(small, []).map((x) => x.area)).toEqual(["All your questions"]);
    expect(bossChoices(small.slice(0, 3), [])).toEqual([]);
    expect(bossChoices(qs, []).some((x) => x.area === "All your questions")).toBe(false);
  });
  it("ignores an area answered fewer than the minimum times", () => {
    const c = bossChoices(qs, [{ name: "Anatomy › Head", correct: 0, total: 2 }]);
    expect(c.find((x) => x.area === "Anatomy › Head")!.accuracy).toBeNull();
  });
});

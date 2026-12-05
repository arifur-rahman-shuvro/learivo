// Writes shared test fixtures for the Android app from the web app's own domain code.
// Run: node --experimental-strip-types scripts/android-fixtures.mjs
// The Dart tests in mobile/test read these files, so Web and Android must agree.
import { mkdirSync, writeFileSync } from "node:fs";
import {
  grade,
  tally,
  marksFor,
  formatMarks,
  percentOfTotal,
  normalizeAnswer,
} from "../src/modules/practice/domain/grading.ts";
import { streak } from "../src/modules/workspace/domain/insights.ts";
import { threeWay } from "../src/platform/offline/merge.ts";
import { validateQuestion } from "../src/modules/question-bank/domain/model.ts";
import {
  newCard,
  review,
  preview,
  intervalDays,
  retrievability,
  describeInterval,
  isDue,
} from "../src/modules/workspace/domain/scheduler.ts";

const out = "mobile/test/fixtures";
mkdirSync(out, { recursive: true });
const write = (name, data) => writeFileSync(`${out}/${name}`, JSON.stringify(data, null, 2) + "\n");

// ---- grading ----
const opts = (...flags) => ({
  options: flags.map((c, i) => ({ text: `Option ${i + 1}`, correct: c })),
});
const gradeInputs = [
  ["single_choice", opts(false, true, false, false), { choices: [1] }],
  ["single_choice", opts(false, true, false, false), { choices: [0] }],
  ["single_choice", opts(false, true, false, false), { choices: [0, 1] }],
  ["single_choice", opts(false, true, false, false), { choices: [] }],
  ["sba", opts(true, false, false, false, false), { choices: [0] }],
  ["multi_select", opts(true, true, false, false), { choices: [0, 1] }],
  ["multi_select", opts(true, true, false, false), { choices: [0] }],
  ["multi_select", opts(true, true, false, false), { choices: [0, 2] }],
  ["multi_select", opts(true, true, false, false), { choices: [2, 3] }],
  ["multi_select", opts(true, true, false, false), { choices: [0, 1, 2, 3] }],
  ["multi_select", opts(true, true, false, false), { choices: [1, 1, 0] }],
  ["true_false", opts(true, false, true, false, true), { marks: [true, false, true, false, true] }],
  ["true_false", opts(true, false, true, false, true), { marks: [true, false, null, null, null] }],
  [
    "true_false",
    opts(true, false, true, false, true),
    { marks: [false, true, false, true, false] },
  ],
  ["true_false", opts(true, false, true, false, true), { marks: [true, true, null, null, null] }],
  ["true_false", opts(true, false, true, false, true), { marks: [null, null, null, null, null] }],
  ["fill_blank", { blanks: [{ accepted: ["aorta", "the aorta"] }] }, { blanks: ["Aorta. "] }],
  ["fill_blank", { blanks: [{ accepted: ["aorta"] }] }, { blanks: ["  THE   aorta"] }],
  ["fill_blank", { blanks: [{ accepted: ["a"] }, { accepted: ["b"] }] }, { blanks: ["a", "b"] }],
  ["fill_blank", { blanks: [{ accepted: ["a"] }, { accepted: ["b"] }] }, { blanks: ["a", "x"] }],
  ["fill_blank", { blanks: [{ accepted: ["a"] }, { accepted: ["b"] }] }, { blanks: ["a", ""] }],
  ["single_choice", opts(true, false), null],
];
const gradeCases = gradeInputs.map(([qtype, answer, response]) => ({
  qtype,
  answer,
  response,
  expected: grade(qtype, answer, response),
}));

const tallyInputs = [
  { marksCorrect: 1, marksWrong: 0, cases: [0, 1, 3, 21] },
  { marksCorrect: 1, marksWrong: 0.25, cases: [0, 1, 3, 21] },
  { marksCorrect: 4, marksWrong: 1, cases: [5, 6, 7, 8, 9] },
  { marksCorrect: 1, marksWrong: 1, cases: [1, 2, 8, 8, 8] },
];
const tallyCases = tallyInputs.map(({ marksCorrect, marksWrong, cases }) => {
  const outcomes = cases.map((i) => gradeCases[i].expected);
  return {
    outcomes,
    marksCorrect,
    marksWrong,
    expected: tally(outcomes, marksCorrect, marksWrong),
    marksEach: outcomes.map((o) => marksFor(o, marksCorrect, marksWrong)),
  };
});

write("grading.json", {
  grade: gradeCases,
  tally: tallyCases,
  normalize: ["Aorta. ", "  THE   aorta!?", "", "x;:"].map((s) => ({
    input: s,
    expected: normalizeAnswer(s),
  })),
  formatMarks: [13.3333, 13.25, 15, -0, 0.005, 2.675, null].map((n) => ({
    input: n,
    expected: formatMarks(n),
  })),
  percentOfTotal: [
    [12, 20, 1],
    [0, 20, 1],
    [25, 10, 4],
    [null, 5, 1],
    [5, 0, 1],
    [30, 10, 2],
  ].map(([score, count, each]) => ({
    score,
    count,
    marksEach: each,
    expected: percentOfTotal(score, count, each),
  })),
});

// ---- scheduler (FSRS-4.5) ----
const T0 = new Date("2026-01-01T08:00:00.000Z");
const addDays = (d, n) => new Date(d.getTime() + n * 86_400_000);
const sequences = [
  {
    name: "all good",
    steps: [
      [0, 3],
      [3, 3],
      [8, 3],
      [20, 3],
    ],
  },
  {
    name: "lapse then recover",
    steps: [
      [0, 3],
      [4, 1],
      [0.01, 3],
      [1, 3],
    ],
  },
  {
    name: "hard then easy",
    steps: [
      [0, 2],
      [1, 4],
      [10, 4],
    ],
  },
  {
    name: "early review",
    steps: [
      [0, 3],
      [0.5, 3],
      [0.5, 3],
    ],
  },
  {
    name: "first rating again",
    steps: [
      [0, 1],
      [0.01, 3],
    ],
  },
];
const seqCases = sequences.map(({ name, steps }) => {
  let card = newCard(T0);
  let now = T0;
  const stepsOut = [];
  for (const [gapDays, rating] of steps) {
    now = addDays(now, gapDays);
    const before = card;
    const prev = preview(before, now);
    card = review(before, rating, now);
    stepsOut.push({ now: now.toISOString(), rating, preview: prev, card, due: isDue(card, now) });
  }
  return { name, start: newCard(T0), steps: stepsOut };
});
write("scheduler.json", {
  sequences: seqCases,
  intervalDays: [0.01, 0.5, 1, 5, 30.5, 400, 1e6].map((s) => ({
    stability: s,
    expected: intervalDays(s),
  })),
  retrievability: [
    [0, 1],
    [1, 1],
    [5, 10],
    [30, 10],
    [100, 3],
  ].map(([days, s]) => ({ days, stability: s, expected: retrievability(days, s) })),
  describeInterval: [{ minutes: 10 }, { days: 1 }, { days: 5 }, { days: 45 }, { days: 400 }].map(
    (i) => ({ input: i, expected: describeInterval(i) }),
  ),
});

// ---- question validation ----
const q = (over) => ({
  qtype: "single_choice",
  stem: "What is the aorta?",
  explanation: "",
  difficulty: 3,
  source: "",
  answer: opts(true, false),
  ...over,
});
const validationInputs = [
  q({}),
  q({ stem: "   " }),
  q({ stem: "x".repeat(10001) }),
  q({ qtype: "bogus" }),
  q({ difficulty: 6 }),
  q({ difficulty: null }),
  q({ explanation: "x".repeat(10001) }),
  q({ source: "s".repeat(201) }),
  q({
    stem: "  Padded stem  ",
    answer: {
      options: [
        { text: " A ", correct: true },
        { text: "B", correct: false },
      ],
    },
  }),
  q({ answer: opts(true) }),
  q({ answer: opts(true, false, false, false, false, false) }),
  q({
    answer: {
      options: [
        { text: "", correct: true },
        { text: "B", correct: false },
      ],
    },
  }),
  q({ answer: opts(false, false) }),
  q({ answer: opts(true, true) }),
  q({ qtype: "sba", answer: opts(true, false, false) }),
  q({ qtype: "sba", answer: opts(true, true, false) }),
  q({ qtype: "multi_select", answer: opts(true, true, false) }),
  q({ qtype: "multi_select", answer: opts(false, false, false) }),
  q({ qtype: "true_false", answer: opts(true, false, true) }),
  q({ qtype: "true_false", answer: opts(false, false) }),
  q({
    qtype: "true_false",
    answer: {
      options: [
        { text: "ok", correct: true },
        { text: " ", correct: false },
      ],
    },
  }),
  q({
    qtype: "fill_blank",
    stem: "The {{1}} is large",
    answer: { blanks: [{ accepted: ["heart"] }] },
  }),
  q({
    qtype: "fill_blank",
    stem: "The {{1}} and {{2}}",
    answer: { blanks: [{ accepted: ["a"] }] },
  }),
  q({ qtype: "fill_blank", stem: "No marker here", answer: { blanks: [{ accepted: ["a"] }] } }),
  q({ qtype: "fill_blank", stem: "The {{1}}", answer: { blanks: [{ accepted: [] }] } }),
  q({ qtype: "fill_blank", stem: "The {{1}}", answer: { blanks: [{ accepted: [" "] }] } }),
  q({ qtype: "fill_blank", stem: "The {{1}}", answer: { blanks: [] } }),
  q({
    qtype: "fill_blank",
    stem: "The {{1}}",
    answer: { blanks: [{ accepted: [" heart ", "Heart"] }] },
  }),
];
write(
  "validation.json",
  validationInputs.map((input) => {
    const r = validateQuestion(input);
    return r.ok
      ? {
          input,
          ok: true,
          stem: r.value.stem,
          explanation: r.value.explanation,
          difficulty: r.value.difficulty,
          source: r.value.source,
          answer: r.value.answer,
        }
      : { input, ok: false, issues: r.issues };
  }),
);

// ---- three-way merge of an offline edit ----
const mk = (over = {}) => ({
  qtype: "single_choice",
  stem: "Stem",
  explanation: "Because",
  answer: opts(true, false),
  difficulty: 3,
  source: "",
  institution: "",
  examName: "",
  examYear: null,
  path: [],
  tags: [],
  ...over,
});
const mergeInputs = [
  [mk(), mk({ stem: "Mine" }), mk()],
  [mk(), mk(), mk({ stem: "Theirs" })],
  [mk(), mk({ stem: "Mine" }), mk({ stem: "Theirs" })],
  [mk(), mk({ stem: "Same" }), mk({ stem: "Same" })],
  [mk(), mk({ difficulty: 5 }), mk({ explanation: "Changed elsewhere" })],
  [null, mk({ stem: "Mine" }), mk({ stem: "Theirs" })],
  [null, mk(), mk()],
  [mk(), mk({ answer: opts(false, true) }), mk({ answer: opts(true, true) })],
  [
    mk(),
    mk({ stem: "M", explanation: "M", difficulty: 1 }),
    mk({ stem: "T", explanation: "T", difficulty: 2 }),
  ],
  [mk(), mk({ source: "Mine" }), mk({ stem: "Theirs", source: "Theirs" })],
  [mk(), mk({ difficulty: null }), mk({ difficulty: 4 })],
  [mk(), mk({ qtype: "multi_select" }), mk({ explanation: "x" })],
];
write(
  "merge.json",
  mergeInputs.map(([base, mine, theirs]) => ({
    base,
    mine,
    theirs,
    ...threeWay(base, mine, theirs),
  })),
);

// ---- streak (days in a row with at least one answer) ----
const streakCases = [
  [[], "2026-12-05"],
  [["2026-12-05"], "2026-12-05"],
  [["2026-12-04"], "2026-12-05"],
  [["2026-12-03"], "2026-12-05"],
  [["2026-12-05", "2026-12-04", "2026-12-03"], "2026-12-05"],
  [["2026-12-04", "2026-12-03", "2026-12-02"], "2026-12-05"],
  [["2026-12-05", "2026-12-03", "2026-12-02"], "2026-12-05"],
  [["2026-12-31", "2026-12-30"], "2026-12-31"],
  [["2026-12-31", "2027-01-01", "2027-01-02"], "2027-01-02"],
  [["2028-02-28", "2028-02-29", "2028-03-01"], "2028-03-01"],
];
write(
  "streak.json",
  streakCases.map(([days, today]) => {
    const [y, m, d] = today.split("-").map(Number);
    return { days, today, expected: streak(new Set(days), new Date(y, m - 1, d, 12)) };
  }),
);

console.log("fixtures written to", out);

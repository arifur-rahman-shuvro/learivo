// Writes shared test fixtures for the Android app from the web app's own domain code.
// Run: node --experimental-transform-types scripts/android-fixtures.mjs
// The Dart tests in mobile/test read these files, so Web and Android must agree.
import { existsSync, mkdirSync, writeFileSync } from "node:fs";
import {
  grade,
  tally,
  marksFor,
  formatMarks,
  percentOfTotal,
  normalizeAnswer,
} from "../src/modules/practice/domain/grading.ts";
import {
  streak,
  byArea,
  weakAreas,
  accuracyByDay,
  answeredOn,
  activeDaySet,
  examHistory,
  studyTimeByDay,
  overall,
  byReason,
  activityByDay,
  bestAndWorst,
  dueForecast,
  speedByArea,
  byConfidence,
} from "../src/modules/workspace/domain/insights.ts";
import { readiness } from "../src/modules/workspace/domain/readiness.ts";
import {
  cleanFlashcard,
  cleanTerm,
  sortTerms,
  searchTerms,
  splitByTerms,
} from "../src/modules/workspace/domain/cards.ts";
import { achievements, longestStreak } from "../src/modules/workspace/domain/achievements.ts";
import {
  cleanExamTarget,
  daysUntil,
  studyPlan,
  paceFor,
  liveSubjects,
} from "../src/modules/workspace/domain/examTarget.ts";
import * as E from "../src/modules/focus/domain/engine.ts";
import { tighten } from "../src/modules/pdf/ui/marks.ts";
import { paperHtml } from "../src/modules/question-bank/domain/paper.ts";
import { askAi, PROVIDERS, AiError } from "../src/modules/ai/providers.ts";
import { generateMany, parsePlan, planBatches } from "../src/modules/ai/generate.ts";
import {
  buildPrompt,
  buildPlanPrompt,
  buildFixPrompt,
  DEFAULT_SPEC,
} from "../src/modules/question-bank/domain/promptBuilder.ts";
import {
  checkRules,
  mulberry32,
  shuffled,
  applyFilter,
  focusedDraw,
  composeSmart,
  composeSmartFocused,
} from "../src/modules/practice/domain/session.ts";
import { weekPlan } from "../src/modules/workspace/domain/weekPlan.ts";
import { threeWay } from "../src/platform/offline/merge.ts";
import { validateQuestion } from "../src/modules/question-bank/domain/model.ts";
import { contentHash, md5 } from "../src/modules/question-bank/domain/hash.ts";
import {
  compare as compareSimilar,
  toComparable,
  findSimilarPairs,
} from "../src/modules/question-bank/domain/similarity.ts";
import {
  ZONES as PEN_ZONES,
  resolveKick,
  botDive,
  botShot,
  matchState,
} from "../src/modules/games/penalty/rules.ts";
import {
  bestMoves,
  winnerOf,
  turnOf,
  botMove,
  isFull,
  place,
} from "../src/modules/games/tictactoe/rules.ts";
import {
  choiceItems,
  statementItems,
  gapItems,
  bossChoices,
} from "../src/modules/games/brain/items.ts";
import {
  start as runStart,
  pick as runPick,
  advance as runAdvance,
  score as runScore,
  total as runTotal,
  bossItems,
} from "../src/modules/games/brain/run.ts";
import { Race, laneX as raceLaneX } from "../src/modules/games/racing/engine.ts";
import { Game as PPGame } from "../src/modules/games/pingpong/game.ts";
import {
  returnShot as ppReturn,
  serveShot as ppServe,
  toss as ppToss,
  arrival as ppArrival,
  newBall as ppBall,
  newPaddle as ppPaddle,
} from "../src/modules/games/pingpong/physics.ts";
import { RallyRules as PPRules } from "../src/modules/games/pingpong/rules.ts";
import {
  newScore as ppNewScore,
  awardPoint as ppAward,
  serverFor as ppServerFor,
  matchPointFor as ppMatchPoint,
  isDeuce as ppDeuce,
} from "../src/modules/games/pingpong/scoring.ts";
import { newDelivery as crNewDelivery } from "../src/modules/games/cricket/timing.ts";
import { makeShot as crMakeShot } from "../src/modules/games/cricket/shot.ts";
import { resolveShot as crResolve } from "../src/modules/games/cricket/fielding.ts";
import { CricketEngine } from "../src/modules/games/cricket/engine.ts";
import { simplify as inkSimplify, strokesNear as inkNear } from "../src/modules/pdf/domain/ink.ts";
import {
  findDuplicates,
  pairToGroup,
  pairKey,
} from "../src/modules/question-bank/domain/duplicates.ts";
import {
  analyzeImport,
  exportJson,
  exportCsv,
} from "../src/modules/question-bank/domain/importExport.ts";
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

// ---- hashes, import and export ----
const hashStrings = [
  "",
  "a",
  "abc",
  "message digest",
  "What is the aorta?",
  "x".repeat(55),
  "x".repeat(56),
  "x".repeat(64),
  "x".repeat(1000),
  "হৃৎপিণ্ডের ভাল্ভ কয়টি?",
  "Cafe\u0301 ✓ 😀",
];
write("hash.json", {
  md5: hashStrings.map((input) => ({ input, expected: md5(input) })),
  content: [
    ["  What   is the\tAORTA? ", "sba"],
    ["What is the aorta?", "sba"],
    ["What is the aorta?", "single_choice"],
    ["হৃৎপিণ্ড", "fill_blank"],
  ].map(([stem, qtype]) => ({ stem, qtype, expected: contentHash(stem, qtype) })),
});

const goodRec = {
  type: "single_choice",
  stem: "Which vessel leaves the heart?",
  explanation: "The aorta.",
  options: ["Aorta", "Vena cava", "Pulmonary vein"],
  correct: 1,
  difficulty: 2,
  subject: "Anatomy",
  chapter: "Thorax",
  tags: "high yield;cardio",
  source: "Notes",
};
const fillRec = {
  type: "fill_blank",
  stem: "The {{1}} pumps blood",
  blanks: [["heart", "cardiac muscle"]],
};
const importCases = [
  { format: "json", content: JSON.stringify([goodRec, fillRec]) },
  { format: "json", content: JSON.stringify({ questions: [goodRec] }) },
  { format: "json", content: JSON.stringify(goodRec) },
  { format: "json", content: "```json\n" + JSON.stringify([goodRec]) + "\n```" },
  { format: "json", content: "Here you go:\n" + JSON.stringify([goodRec]) + "\nHope it helps." },
  { format: "json", content: '[{"stem": }' },
  { format: "json", content: "" },
  { format: "json", content: "[]" },
  { format: "json", content: "42" },
  { format: "json", content: JSON.stringify([{ ...goodRec, type: "essay" }]) },
  {
    format: "json",
    content: JSON.stringify([
      { ...goodRec, type: "True or False", options: ["x", "y"], correct: "1;2" },
    ]),
  },
  { format: "json", content: JSON.stringify([{ ...goodRec, difficulty: "hard", examYear: 1800 }]) },
  { format: "json", content: JSON.stringify([{ ...goodRec, difficulty: 9 }]) },
  { format: "json", content: JSON.stringify([{ ...goodRec, chapter: "", topic: "Heart" }]) },
  {
    format: "json",
    content: JSON.stringify([
      { ...goodRec, institution: "i".repeat(201), examName: "Final", examYear: 2024 },
    ]),
  },
  {
    format: "json",
    content: JSON.stringify([{ ...goodRec, tags: Array.from({ length: 31 }, (_, i) => "t" + i) }]),
  },
  { format: "json", content: JSON.stringify([{ ...goodRec, tags: ["t".repeat(41)] }]) },
  { format: "json", content: JSON.stringify([{ ...goodRec, correct: 5 }]) },
  {
    format: "json",
    content: JSON.stringify([
      { ...goodRec, options: [{ text: "A", correct: true }, { text: "B" }], correct: undefined },
    ]),
  },
  { format: "json", content: JSON.stringify([{ ...fillRec, stem: "No marker" }]) },
  {
    format: "json",
    content: JSON.stringify([
      { type: "fill_blank", stem: "The {{1}} and {{2}}", answer: "heart|cardiac;lung" },
    ]),
  },
  { format: "json", content: JSON.stringify([goodRec, goodRec, "not an object", {}]) },
  {
    format: "json",
    content: JSON.stringify([{ ...goodRec, stem: "  which VESSEL leaves the heart?  " }]),
    existing: [{ stem: "Which vessel leaves the heart?", qtype: "single_choice" }],
  },
  {
    format: "csv",
    content:
      "type,stem,explanation,option1,option2,option3,correct,difficulty,subject,tags\r\n" +
      'single_choice,"Which, exactly?",Because,A,B,C,2,3,Anatomy,x;y\r\n' +
      "\r\n" +
      'true_false,"Line one\nline two",,"Yes","No",,1,,,\r\n',
  },
  {
    format: "csv",
    content: "\ufefftype,stem,option1,option2,correct\nsba,'=Not a formula,A,B,1\n",
  },
  { format: "csv", content: "Type,Question,Option 1\nsba,Q?,A\n" },
  { format: "csv", content: "type,stem\n" },
  {
    format: "csv",
    content: "type,stem,option1,option2,correct,exam_year\nsba,Q?,A,B,1,20x4\nsba,Q2?,A,B,1,2024\n",
  },
  { format: "csv", content: 'type,stem,answer\nfill_blank,"The ""{{1}}"" is big","heart|Heart"\n' },
  { format: "csv", content: 'type,stem,option_1,option_2,correct\nsba,Q?,A,B,"1"\n' },
];
const norm = (r) =>
  r.ok
    ? {
        ok: true,
        total: r.total,
        notice: r.notice ?? null,
        rows: r.rows.map((x) => ({ row: x.row, input: x.input, duplicate: x.duplicate })),
        errors: r.errors.map((e) => ({ row: e.row, field: e.field, message: e.message })),
      }
    : { ok: false, message: r.message.replace(/ \(line \d+, column \d+\)/, "") };
write(
  "import.json",
  importCases.map((c) => {
    const hashes = new Set((c.existing ?? []).map((e) => contentHash(e.stem, e.qtype)));
    return { ...c, expected: norm(analyzeImport(c.content, c.format, hashes)) };
  }),
);

// Near-copy detection: pairs compared by the web code, and an import checked against a bank.
{
  const sc = (stem, options = [], qtype = "single_choice") => ({ id: "x", stem, qtype, options });
  const heart = ["Aorta", "Vena cava", "Pulmonary vein", "Coronary sinus"];
  const pairs = [
    [sc("Which vessel leaves the heart?", heart), sc("Which vessel leaves the heart?", heart)],
    [sc("1. Which vessel leaves the heart?", heart), sc("which vessel leaves the heart", heart)],
    [sc("Q2) Which vessel leaves the heart?", heart), sc("Which vessel leaves the heart!", heart)],
    [
      sc("Which vessel carries blood away from the heart to the body?", heart),
      sc("Which vessel carries blood away from the heart to the whole body?", heart),
    ],
    [
      sc("Which artery is NOT a branch of the aortic arch?", heart),
      sc("Which artery is a branch of the aortic arch?", heart),
    ],
    [
      sc("The normal adult heart rate is 72 beats per minute", heart),
      sc("The normal adult heart rate is 82 beats per minute", heart),
    ],
    [
      sc("Which vessel leaves the heart?", heart),
      sc("Which vessel leaves the heart?", heart, "multi_select"),
    ],
    [
      sc("Café sérum électrolyte balance is maintained by the kidney", heart),
      sc("Cafe serum electrolyte balance is maintained by the kidney", heart),
    ],
    [
      sc("What is the capital of France?", ["Paris", "Rome", "Madrid"]),
      sc("Name the capital city of France", ["Paris", "Rome", "Madrid"]),
    ],
    [
      sc("Hormone secreted by the pancreas that lowers blood sugar", [
        "Insulin",
        "Glucagon",
        "Cortisol",
        "Thyroxine",
      ]),
      sc("Which pancreatic hormone lowers blood glucose level", [
        "Insulin",
        "Glucagon",
        "Cortisol",
        "Thyroxine",
      ]),
    ],
    [
      sc("Which is the largest organ?", ["Skin", "Liver"]),
      sc("Which is the largest gland?", ["Skin", "Liver"]),
    ],
    [sc("The ___ pumps blood", [], "fill_blank"), sc("The ___ pumps blood.", [], "fill_blank")],
    [sc("হৃদপিণ্ড থেকে রক্ত বের করে কোন ধমনী?", heart), sc("হৃদপিণ্ড থেকে রক্ত বের করে কোন ধমনী", heart)],
    [sc("কোনটি ভুল?", ["ক", "খ"]), sc("কোনটি সঠিক?", ["ক", "খ"])],
    [sc("Short stem", []), sc("Short stem here", [])],
  ];
  const scoreOf = (m) =>
    m
      ? {
          kind: m.kind,
          score: Math.round(m.score * 1e6) / 1e6,
          optionScore: m.optionScore === null ? null : Math.round(m.optionScore * 1e6) / 1e6,
          why: m.why,
        }
      : null;
  const bank = [
    {
      id: "b1",
      stem: "Which vessel leaves the heart?",
      qtype: "single_choice",
      answer: { options: heart.map((t, i) => ({ text: t, correct: i === 0 })) },
    },
    {
      id: "b2",
      stem: "Name the hormone that lowers blood sugar after meals",
      qtype: "single_choice",
      answer: {
        options: [
          { text: "Insulin", correct: true },
          { text: "Glucagon", correct: false },
        ],
      },
    },
  ].map(toComparable);
  const importFile = JSON.stringify([
    { type: "single_choice", stem: "Which vessel leaves the heart!", options: heart, correct: 1 },
    { type: "single_choice", stem: "Which vessel leaves the heart??", options: heart, correct: 1 },
    {
      type: "single_choice",
      stem: "Which vessel carries blood back to the heart from the body?",
      options: ["Vena cava", "Aorta"],
      correct: 1,
    },
    {
      type: "single_choice",
      stem: "Name the hormone that lowers blood sugar after a meal",
      options: ["Insulin", "Glucagon"],
      correct: 1,
    },
  ]);
  const report = analyzeImport(importFile, "json", new Set(), bank);
  write("similarity.json", {
    pairs: pairs.map(([a, b]) => ({ a, b, expected: scoreOf(compareSimilar(a, b)) })),
    bank,
    importFile,
    importExpected: report.ok
      ? report.rows.map((r) => ({ row: r.row, duplicate: r.duplicate, similar: r.similar }))
      : null,
  });
}

// Duplicate finder: exact groups (oldest stays, tags and collections move) and similar pairs.
{
  const opts = ["Aorta", "Vena cava", "Pulmonary vein", "Coronary sinus"];
  const q = (id, stem, createdAt, tagIds = [], collectionIds = [], qtype = "single_choice") => ({
    id,
    stem,
    qtype,
    createdAt,
    tagIds,
    collectionIds,
    answer: { options: opts.map((t) => ({ text: t, correct: false })) },
  });
  const items = [
    q("a", "Which vessel leaves the heart?", "2026-01-03T10:00:00.000Z", ["t1"], ["c1"]),
    q("b", "which vessel leaves the heart?  ", "2026-01-01T10:00:00.000Z", ["t2"], []),
    q("c", "Which vessel leaves the heart?", "2026-01-02T10:00:00.000Z", ["t1", "t3"], ["c2"]),
    q(
      "d",
      "Which vessel carries blood away from the heart to the body?",
      "2026-02-01T10:00:00.000Z",
    ),
    q(
      "e",
      "Which vessel carries blood away from the heart to the whole body?",
      "2026-02-02T10:00:00.000Z",
    ),
    q("f", "Which artery is NOT a branch of the aortic arch?", "2026-03-01T10:00:00.000Z"),
    q("g", "Which artery is a branch of the aortic arch?", "2026-03-02T10:00:00.000Z"),
    q("h", "Q3) Name the largest organ of the human body", "2026-04-01T10:00:00.000Z"),
    q("i", "Name the largest organ of the human body!", "2026-04-01T10:00:00.000Z"),
    q("j", "An unrelated question about the femur", "2026-05-01T10:00:00.000Z"),
  ];
  const groupOut = (g) => ({
    keep: g.keep.id,
    extras: g.extras.map((e) => e.id),
    moveTags: g.moveTags,
    moveCollections: g.moveCollections,
  });
  const pairs = findSimilarPairs(items.map(toComparable));
  write("duplicates.json", {
    items: items.map((i) => ({
      id: i.id,
      stem: i.stem,
      qtype: i.qtype,
      createdAt: i.createdAt,
      tagIds: i.tagIds,
      collectionIds: i.collectionIds,
      options: opts,
    })),
    groups: findDuplicates(items).map(groupOut),
    pairs: pairs.map((p) => ({ a: p.a.id, b: p.b.id, kind: p.match.kind, why: p.match.why })),
    pairToGroup: groupOut(pairToGroup(items[0], items[2])),
    pairKeys: [pairKey("x", "y"), pairKey("y", "x")],
  });
}

// Tic-tac-toe: every 5th reachable position with the web rules' answers.
{
  const enc = (b) => b.map((c) => c ?? "-").join("");
  const seen = new Map();
  const walk = (b) => {
    const k = enc(b);
    if (seen.has(k)) return;
    seen.set(k, b);
    if (winnerOf(b) || isFull(b)) return;
    const t = turnOf(b);
    for (let i = 0; i < 9; i++) if (b[i] === null) walk(place(b, i, t));
  };
  walk(Array(9).fill(null));
  const keys = [...seen.keys()].sort();
  const boards = keys
    .filter((_, i) => i % 5 === 0)
    .map((k) => {
      const b = seen.get(k);
      const over = !!winnerOf(b) || isFull(b);
      const w = winnerOf(b);
      const t = turnOf(b);
      const rnd0 = () => 0;
      return {
        board: k,
        winner: w ? w.mark : null,
        line: w ? [...w.line] : null,
        full: isFull(b),
        turn: t,
        best: over ? null : bestMoves(b, t),
        medium: over ? null : botMove(b, t, "medium", rnd0),
        easy: over ? null : botMove(b, t, "easy", rnd0),
        hard: over ? null : botMove(b, t, "hard", rnd0),
      };
    });
  write("tictactoe.json", { total: seen.size, boards });
}

// Brain Gym: items built from questions with a seeded random, and run-engine scripts.
{
  // Same generator in the Dart test: x = (x * 1664525 + 1013904223) mod 2^32, value = x / 2^32.
  const seeded = (seed) => {
    let x = seed >>> 0;
    return () => {
      x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
      return x / 4294967296;
    };
  };
  const opt = (t, c = false) => ({ text: t, correct: c });
  const q = (id, qtype, stem, options, path = ["Anatomy", "Thorax"], explanation = "") => ({
    id,
    qtype,
    stem,
    explanation,
    path,
    answer: { options },
  });
  const questions = [
    q(
      "q1",
      "single_choice",
      "Which vessel leaves the heart?",
      [opt("Aorta", true), opt("Vena cava"), opt("Femoral vein")],
      ["Anatomy", "Thorax"],
      "The aorta carries blood out.",
    ),
    q(
      "q2",
      "sba",
      "Which chamber receives blood from the lungs?",
      [
        opt("Left atrium", true),
        opt("Right atrium"),
        opt("Left ventricle"),
        opt("Right ventricle"),
      ],
      ["Anatomy", "Thorax", "Heart"],
    ),
    q(
      "q3",
      "true_false",
      "About the heart",
      [opt("It has four chambers", true), opt("It has six valves")],
      ["Anatomy"],
    ),
    q("q4", "single_choice", "Duplicate options", [opt("Same", true), opt(" same.")]),
    q("q5", "multi_select", "Pick all", [opt("A", true), opt("B", true), opt("C")]),
    q("q6", "single_choice", "Two correct marked", [opt("A", true), opt("B", true)]),
    q("q7", "single_choice", "Which bone is longest?", [opt("Femur", true), opt("Tibia")], []),
    q("q8", "single_choice", "Only one option", [opt("A", true)]),
    {
      id: "q9",
      qtype: "fill_blank",
      stem: "The {{1}} pumps blood",
      explanation: "",
      path: ["Anatomy"],
      answer: { blanks: [{ accepted: ["heart"] }] },
    },
  ];
  const slim = (it) => ({
    key: it.key,
    prompt: it.prompt,
    note: it.note ?? null,
    noteAbove: it.noteAbove ?? false,
    options: it.options,
    correct: it.correct,
    explanation: it.explanation,
    area: it.area,
  });
  const scripts = [];
  const mk = (n, c) =>
    Array.from({ length: n }, (_, i) => ({
      key: `i${i}`,
      prompt: `P${i}`,
      options: ["a", "b", "c"],
      correct: c ?? i % 3,
      explanation: "",
      area: "A",
    }));
  const run = (name, rules, items, steps) => {
    let st = runStart(items, rules);
    const trace = [];
    for (const step of steps) {
      st = step === "next" ? runAdvance(st) : runPick(st, step, rules);
      trace.push({
        step,
        index: st.index,
        right: st.right,
        wrong: st.wrong,
        streak: st.streak,
        best: st.best,
        hp: st.hp,
        hearts: st.hearts,
        picked: st.picked,
        over: st.over,
        won: st.won,
      });
    }
    scripts.push({
      name,
      rules,
      items: items.map(slim),
      steps,
      trace,
      score: runScore(st, rules),
      total: runTotal(st, rules),
    });
  };
  const it = mk(6);
  run("streak ends on first wrong", { kind: "streak" }, it, [
    0,
    "next",
    1,
    "next",
    2,
    "next",
    0,
    "next",
    9,
    -1,
    1,
  ]);
  run("streak won", { kind: "streak" }, mk(3), [0, "next", 1, "next", 2]);
  run("streak first wrong", { kind: "streak" }, mk(3), [2]);
  run("count limit", { kind: "count", limit: 3 }, mk(6), [0, "next", 2, "next", 2, "next", 0]);
  run("boss combo", { kind: "boss", hp: 10, hearts: 3 }, mk(12, 0), [
    0,
    "next",
    0,
    "next",
    0,
    "next",
    0,
    "next",
    0,
    "next",
    0,
    "next",
    0,
    "next",
  ]);
  run("boss hearts out", { kind: "boss", hp: 10, hearts: 3 }, mk(12, 0), [
    1,
    "next",
    1,
    "next",
    1,
    "next",
    1,
  ]);
  run("empty", { kind: "streak" }, [], [0]);
  const boss = bossItems(mk(3), 10, 3)
    .map(slim)
    .map((x) => x.key);
  write("brain.json", {
    questions,
    choice: choiceItems(questions, seeded(7)).map(slim),
    statements: statementItems(questions, seeded(11)).map(slim),
    scripts,
    bossKeys: boss,
  });
}

// Brain Gym part two: fill the gap items and the weak spot boss choices.
{
  const seeded = (seed) => {
    let x = seed >>> 0;
    return () => {
      x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
      return x / 4294967296;
    };
  };
  const opt = (t, c = false) => ({ text: t, correct: c });
  const choice = (id, area, i) => ({
    id,
    qtype: "single_choice",
    stem: `Question ${id}?`,
    explanation: "",
    path: area,
    answer: { options: [opt(`R${i}`, true), opt(`W${i}`)] },
  });
  const blank = (id, stem, accepted, explanation = "", path = ["Anatomy"]) => ({
    id,
    qtype: "fill_blank",
    stem,
    explanation,
    path,
    answer: { blanks: accepted.map((a) => ({ accepted: a })) },
  });
  const questions = [
    blank("b1", "The {{1}} pumps blood around the {{2}}.", [["heart", "Heart"], ["body"]]),
    blank("b2", "Insulin is made in the {{1}}.", [["pancreas"]]),
    blank("b3", "The {{1}} filters blood.", [["kidney"]]),
    blank("b4", "Oxygen binds to {{1}} in red cells.", [["haemoglobin"]]),
    {
      ...choice("c1", ["Anatomy"], 1),
      explanation:
        "The aorta is the largest artery. It leaves the left ventricle. Blood then reaches the body.",
    },
    { ...choice("c2", ["Anatomy"], 2), explanation: "Short." },
    {
      ...choice("c3", ["Anatomy"], 3),
      explanation: "The Femur is the longest bone in the body and the strongest as well.",
    },
  ];
  const glossary = [
    { term: "aorta" },
    { term: "femur" },
    { term: "ventricle" },
    { term: "ab" },
    { term: " Aorta " },
  ];
  const gapSeed = gapItems(questions, glossary, seeded(5));
  const slim = (it) => ({
    key: it.key,
    prompt: it.prompt,
    options: it.options,
    correct: it.correct,
    explanation: it.explanation,
    area: it.area,
  });
  // Boss choices: 4 areas with different sizes, past results for some of them.
  const bank = [];
  const add = (area, n) => {
    for (let i = 0; i < n; i++) bank.push(choice(`${area.join("-")}-${i}`, area, i));
  };
  add(["Anatomy", "Thorax"], 6);
  add(["Anatomy", "Abdomen"], 5);
  add(["Physiology", "Renal"], 4);
  add(["Physiology", "Cardiac"], 4);
  add(["Biochemistry", "Enzymes"], 3);
  add([], 4);
  const stats = [
    { name: "Anatomy › Thorax", correct: 8, total: 10 },
    { name: "Anatomy › Abdomen", correct: 2, total: 6 },
    { name: "Physiology › Renal", correct: 1, total: 2 },
    { name: "Physiology › Cardiac", correct: 3, total: 6 },
  ];
  const small = bank.filter((q) => q.path[0] === "Biochemistry" || q.path.length === 0).slice(0, 5);
  write("brain_gap.json", {
    questions,
    glossary,
    gap: gapSeed.map(slim),
    bank,
    stats,
    boss: bossChoices(bank, stats),
    bossMax1: bossChoices(bank, stats, 3, 4, 1),
    smallBank: small,
    bossSmall: bossChoices(small, []),
  });
}

// Penalty shootout: kick outcomes for many dice values, the bot, and scripted matches.
{
  const seeded = (seed) => {
    let x = seed >>> 0;
    return () => {
      x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
      return x / 4294967296;
    };
  };
  const dice = [0, 0.03, 0.05, 0.1, 0.16, 0.2, 0.36, 0.5, 0.7, 0.96];
  const kicks = [];
  for (let a = 0; a < 6; a++)
    for (let p = 1; p <= 3; p++)
      for (let d = 0; d < 6; d++)
        for (const r1 of dice)
          for (const r2 of [0, 0.05, 0.12, 0.3, 0.5, 0.65, 0.9]) {
            const seq = [r1, r2];
            let i = 0;
            kicks.push(
              `${a},${p},${d},${r1},${r2},${resolveKick(PEN_ZONES[a], p, PEN_ZONES[d], () => seq[i++ % 2])}`,
            );
          }
  const rnd = seeded(3);
  const bots = [];
  for (let i = 0; i < 60; i++) {
    const r = seeded(100 + i);
    const dive = botDive(r);
    const shot = botShot(r);
    bots.push({
      seed: 100 + i,
      dive: PEN_ZONES.findIndex((z) => z.col === dive.col && z.row === dive.row),
      aim: PEN_ZONES.findIndex((z) => z.col === shot.aim.col && z.row === shot.aim.row),
      power: shot.power,
    });
  }
  // Scripted matches: kicks alternate you, bot; outcomes come from a seeded generator.
  const matches = [];
  for (let m = 0; m < 300; m++) {
    const r = seeded(1000 + m);
    const bias = (m % 5) / 4; // from all goals to mostly misses
    const list = [];
    const states = [];
    for (let k = 0; k < 24; k++) {
      const shooter = list.length % 2 === 0 ? "you" : "bot";
      const outcome = r() < 0.2 + 0.6 * (1 - bias) ? "goal" : r() < 0.5 ? "saved" : "miss";
      list.push({ shooter, aim: PEN_ZONES[0], power: 2, dive: PEN_ZONES[0], outcome });
      const st = matchState(list);
      states.push(
        `${st.you},${st.bot},${st.youTaken},${st.botTaken},${st.next},${st.over},${st.winner},${st.suddenDeath}`,
      );
      if (st.over) break;
    }
    matches.push({ outcomes: list.map((k) => k.outcome[0]).join(""), states });
  }
  void rnd;
  write("penalty.json", { kicks, bots, matches });
}

const exportInputs = [
  {
    qtype: "single_choice",
    stem: "Which vessel leaves the heart?",
    explanation: "The aorta.",
    answer: {
      options: [
        { text: "Aorta", correct: true },
        { text: "Vena cava", correct: false },
        { text: " leading space", correct: false },
      ],
    },
    difficulty: 2,
    source: "Notes",
    institution: "",
    examName: "Final",
    examYear: 2024,
    path: ["Anatomy", "Thorax"],
    tags: ["high yield", "cardio"],
  },
  {
    qtype: "fill_blank",
    stem: 'The {{1}} "pumps", doesn\'t it?\nYes',
    explanation: "",
    answer: { blanks: [{ accepted: ["heart", "cardiac muscle"] }] },
    difficulty: null,
    source: "=SUM(A1)",
    institution: "+Uni",
    examName: "",
    examYear: null,
    path: [],
    tags: [],
  },
  {
    qtype: "true_false",
    stem: "হৃৎপিণ্ডের চারটি প্রকোষ্ঠ আছে",
    explanation: "-dash start",
    answer: {
      options: [
        { text: "ঠিক", correct: true },
        { text: "ভুল", correct: false },
      ],
    },
    difficulty: 5,
    source: "@home",
    institution: "",
    examName: "",
    examYear: null,
    path: ["অ্যানাটমি"],
    tags: ["x"],
  },
];
write("export.json", {
  questions: exportInputs,
  json: exportJson(exportInputs),
  csv: exportCsv(exportInputs),
  emptyCsv: exportCsv([]),
});

// ---- insights and readiness ----
// Times have no zone on purpose: both sides read them as the machine's local time.
let seed = 12345;
const rnd = () => {
  seed = (seed * 1103515245 + 12345) % 2147483648;
  return seed / 2147483648;
};
const areas = [
  ["Anatomy", "Thorax"],
  ["Anatomy", "Abdomen"],
  ["Physiology"],
  ["Pathology", "Cardio"],
  [],
];
const pad = (n) => String(n).padStart(2, "0");
const insightFacts = [];
for (let i = 0; i < 90; i++) {
  const daysAgo = Math.floor(rnd() * 34);
  const d = new Date(2026, 11, 5 - daysAgo, 8 + Math.floor(rnd() * 12), 15);
  const path = areas[Math.floor(rnd() * areas.length)];
  const correct = rnd() < 0.62;
  insightFacts.push({
    at: `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:15:00`,
    path,
    correct,
    reason:
      !correct && rnd() < 0.6
        ? ["careless", "not_known", "mixed_up", "guessed"][Math.floor(rnd() * 4)]
        : null,
    confidence: rnd() < 0.7 ? ["sure", "unsure", "guess"][Math.floor(rnd() * 3)] : null,
    seconds: rnd() < 0.8 ? 10 + Math.floor(rnd() * 90) : 0,
  });
}
const insightSessions = [
  {
    kind: "practice",
    title: "Practice",
    submittedAt: "2026-12-05T09:00:00",
    questionCount: 10,
    marksCorrect: 1,
    score: 7,
    secondsSpent: 600,
    answered: 10,
    correct: 7,
  },
  {
    kind: "exam",
    title: "Mock 1",
    submittedAt: "2026-12-03T10:00:00",
    questionCount: 20,
    marksCorrect: 4,
    score: 53,
    secondsSpent: 1800,
    answered: 18,
    correct: 14,
  },
  {
    kind: "exam",
    title: "Mock 2",
    submittedAt: "2026-11-28T10:00:00",
    questionCount: 7,
    marksCorrect: 1,
    score: 3.5,
    secondsSpent: 900,
    answered: 7,
    correct: 3,
  },
  {
    kind: "practice",
    title: "Skipped all",
    submittedAt: "2026-12-01T10:00:00",
    questionCount: 5,
    marksCorrect: 1,
    score: 0,
    secondsSpent: 30,
    answered: 0,
    correct: 0,
  },
  {
    kind: "practice",
    title: "Old",
    submittedAt: "2026-11-01T10:00:00",
    questionCount: 5,
    marksCorrect: 1,
    score: 4,
    secondsSpent: 300,
    answered: 5,
    correct: 4,
  },
];
const insightCards = [
  "2026-11-30T08:00:00",
  "2026-12-05T08:00:00",
  "2026-12-05T23:00:00",
  "2026-12-06T08:00:00",
  "2026-12-08T08:00:00",
  "2026-12-12T08:00:00",
  "2026-12-20T08:00:00",
];
const asFacts = (list) => list.map((f) => ({ ...f }));
const insightCases = [
  new Date(2026, 11, 5, 12),
  new Date(2026, 11, 5, 20, 30),
  new Date(2026, 11, 20, 12),
  new Date(2027, 0, 2, 12),
].map((today) => {
  const f = asFacts(insightFacts);
  const key = `${today.getFullYear()}-${pad(today.getMonth() + 1)}-${pad(today.getDate())}T${pad(today.getHours())}:${pad(today.getMinutes())}:00`;
  return {
    today: key,
    expected: {
      overall: overall(f),
      byArea1: byArea(f, 1),
      byArea2: byArea(f, 2),
      weak: weakAreas(f),
      weakLoose: weakAreas(f, 2, 0.9, 1),
      accuracy30: accuracyByDay(f, today),
      accuracy7: accuracyByDay(f, today, 7),
      answeredToday: answeredOn(f, today),
      activeDays: [...activeDaySet(insightSessions, f)].sort(),
      streak: streak(activeDaySet(insightSessions, f), today),
      exams: examHistory(insightSessions),
      studyTime: studyTimeByDay(insightSessions, today),
      reasons: byReason(f),
      activity14: activityByDay(f, today, 14),
      activity84: activityByDay(f, today, 84),
      bestWorst: bestAndWorst(f),
      forecast: dueForecast(
        insightCards.map((due) => ({ due })),
        today,
      ),
      speed: speedByArea(f),
      speedLoose: speedByArea(f, 2, 2),
      confidence: byConfidence(f),
      readiness1: readiness(f, today),
      readiness2: readiness(f, today, 2),
      readinessFew: readiness(f.slice(0, 12), today),
      readinessEarly: readiness(f.slice(0, 40), today),
    },
  };
});
write("insights.json", {
  facts: insightFacts,
  sessions: insightSessions,
  cards: insightCards,
  cases: insightCases,
});

// ---- flashcards and glossary ----
const attempt = (fn) => {
  try {
    return { ok: true, value: fn() };
  } catch (e) {
    return { ok: false, message: e.message };
  }
};
const cardInputs = [
  { id: null, front: "  Front  ", back: " Back " },
  { id: "c1", front: "Q", back: "A" },
  { id: null, front: "   ", back: "A" },
  { id: null, front: "Q", back: "" },
  { id: null, front: "x".repeat(2001), back: "A" },
  { id: null, front: "Q", back: "y".repeat(5001) },
  { id: null, newId: "n1", front: "হৃৎপিণ্ড", back: "Heart" },
];
const termInputs = [
  { id: null, term: " Aorta ", definition: " Main artery " },
  { id: null, term: "", definition: "x" },
  { id: null, term: "x", definition: "  " },
  { id: null, term: "t".repeat(81), definition: "x" },
  { id: null, term: "t", definition: "d".repeat(2001) },
  { id: "t1", newId: "ignored", term: "Ok", definition: "Fine" },
];
const glossary = [
  { id: "1", term: "Aorta", definition: "The main artery" },
  { id: "2", term: "aortic valve", definition: "Valve at the start of the aorta" },
  { id: "3", term: "ECG", definition: "Heart trace" },
  { id: "4", term: "a", definition: "too short to underline" },
  { id: "5", term: "C++ (old)", definition: "Regex characters in a term" },
  { id: "6", term: "হৃৎপিণ্ড", definition: "Heart in Bangla" },
  { id: "7", term: "Bone", definition: "Hard tissue" },
];
const texts = [
  "The aorta leaves the heart.",
  "AORTA, aortic valve and the Aortic valve.",
  "An aortic valve problem; the aortas are many.",
  "ECG: a trace. Not ECGs.",
  "a b c",
  "Learn C++ (old) today",
  "হৃৎপিণ্ড একটি পেশি। হৃৎপিণ্ডের ভাল্ভ",
  "Bone-marrow and bones and Bone",
  "",
  "nothing here",
];
write("cards.json", {
  flashcards: cardInputs.map((input) => ({
    input,
    expected: attempt(() => cleanFlashcard(input)),
  })),
  terms: termInputs.map((input) => ({ input, expected: attempt(() => cleanTerm(input)) })),
  glossary,
  sorted: sortTerms(glossary.map((g) => ({ ...g, term: g.term }))).map((g) => g.id),
  searches: ["", "  ", "aort", "HEART", "valve at", "zzz", "c++"].map((q) => ({
    query: q,
    expected: searchTerms(glossary, q).map((g) => g.id),
  })),
  splits: texts.map((text) => ({
    text,
    expected: splitByTerms(text, glossary).map((p) => ({ text: p.text, term: p.term?.id ?? null })),
  })),
});

console.log("fixtures written to", out);

// ---- achievements, exam target, week plan ----
const goalCases = [
  { facts: [], sessions: [] },
  { facts: insightFacts.slice(0, 5), sessions: insightSessions.slice(0, 1) },
  { facts: insightFacts, sessions: insightSessions },
  {
    facts: insightFacts.slice(0, 60).map((f) => ({ ...f, correct: true })),
    sessions: [
      {
        kind: "practice",
        title: "Clean",
        submittedAt: "2026-12-05T09:00:00",
        questionCount: 12,
        marksCorrect: 1,
        score: 12,
        secondsSpent: 600,
        answered: 12,
        correct: 12,
      },
      {
        kind: "exam",
        title: "Mock",
        submittedAt: "2026-12-04T09:00:00",
        questionCount: 10,
        marksCorrect: 1,
        score: 9,
        secondsSpent: 600,
        answered: 10,
        correct: 9,
      },
    ],
  },
];
const runCases = [
  [],
  ["2026-12-01"],
  ["2026-12-01", "2026-12-02", "2026-12-03", "2026-12-05"],
  ["2026-02-27", "2026-02-28", "2026-03-01", "2026-03-02", "2026-12-31", "2027-01-01"],
];
const targetInputs = [
  { title: "  Final  ", date: "2026-12-20", subjectIds: ["a", "b", "a", ""] },
  { title: "x".repeat(130), date: "2026-12-20", subjectIds: [] },
  { title: "No date", date: null, subjectIds: ["a"] },
  { title: "Bad", date: "20-12-2026", subjectIds: [] },
  { title: "Bad2", date: "2026-13-45x", subjectIds: [] },
  null,
  { title: 5, date: "2026-12-20", subjectIds: "a" },
];
const nowCases = [
  new Date(2026, 11, 5, 12),
  new Date(2026, 11, 5, 23, 59),
  new Date(2026, 11, 19, 8),
  new Date(2027, 0, 2, 12),
];
const dueRows = [
  { day: "2026-12-06", count: 4 },
  { day: "2026-12-08", count: 2 },
  { day: "2026-12-12", count: 9 },
];
const planArgs = [
  ["2026-12-12", 700, 200, dueRows],
  ["2026-12-06", 700, 200, dueRows],
  ["2026-12-07", 50, 50, dueRows],
  ["2026-12-30", 1000, 0, dueRows],
  ["2026-12-05", 100, 0, dueRows],
  ["2026-12-01", 100, 0, dueRows],
  [null, 100, 0, dueRows],
  ["2026-12-09", 0, 0, []],
];
const stamp = (d) =>
  `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}:00`;
write("goals.json", {
  achievements: goalCases.map((c) => ({ ...c, expected: achievements(c.facts, c.sessions) })),
  longest: runCases.map((days) => ({ days, expected: longestStreak(new Set(days)) })),
  targets: targetInputs.map((input) => ({ input, expected: cleanExamTarget(input) })),
  daysUntil: nowCases.flatMap((now) =>
    ["2026-12-05", "2026-12-06", "2026-12-25", "2026-12-01", "2027-03-01", "bad"].map((date) => ({
      now: stamp(now),
      date,
      expected: Number.isNaN(daysUntil(date, now)) ? null : daysUntil(date, now),
    })),
  ),
  pace: [
    [0, 5],
    [10, 0],
    [10, 3],
    [100, 7],
    [1, 1],
  ].map(([n, d]) => ({ n, d, expected: paceFor(n, d) })),
  studyPlans: [
    [100, 40, 10],
    [100, 100, 10],
    [0, 0, 5],
    [100, 150, 4],
    [100, -5, 0],
    [7, 2.9, 3],
  ].map(([total, seen, days]) => ({ total, seen, days, expected: studyPlan(total, seen, days) })),
  live: { expected: liveSubjects(["a", "b", "c"], ["c", "a", "z"]) },
  plans: nowCases.flatMap((now) =>
    planArgs.map(([date, total, seen, due]) => ({
      now: stamp(now),
      date,
      total,
      seen,
      due,
      expected: weekPlan(date, total, seen, due, now),
    })),
  ),
});

// ---- saved exam rules ----
{
  const ids = (n, prefix) => Array.from({ length: n }, (_, i) => `${prefix}${i + 1}`);
  const pool = [...ids(4, "a"), ...ids(3, "b"), ...ids(2, "c")].map((id) => ({ id }));
  const sets = {
    anatomy: new Set([...ids(4, "a"), "c1"]),
    physio: new Set(ids(3, "b")),
    empty: new Set(),
  };
  const inside = (nodeId, q) => nodeId === null || (sets[nodeId]?.has(q.id) ?? false);
  const ruleSets = [
    [],
    [{ nodeId: "anatomy", count: 2 }],
    [{ nodeId: "anatomy", count: 10 }],
    [
      { nodeId: null, count: 5 },
      { nodeId: "anatomy", count: 3 },
    ],
    [
      { nodeId: "anatomy", count: 3 },
      { nodeId: "anatomy", count: 3 },
      { nodeId: "physio", count: 3 },
    ],
    [
      { nodeId: "empty", count: 1 },
      { nodeId: "gone", count: 2 },
    ],
  ];
  write("exam_rules.json", {
    pool: pool.map((q) => q.id),
    sets: Object.fromEntries(Object.entries(sets).map(([k, v]) => [k, [...v]])),
    checks: ruleSets.map((rules) => ({
      rules,
      expected: checkRules(rules, pool, inside).map((c) => ({
        nodeId: c.rule.nodeId,
        count: c.rule.count,
        available: c.available,
        short: c.short,
      })),
    })),
  });
}

// ---- practice picking ----
{
  const ids = Array.from({ length: 12 }, (_, i) => `q${i + 1}`);
  const pool = ids.map((id) => ({ id }));
  const past = new Map([
    ["q1", { last: "correct", times: 3, reason: null, confidence: "sure" }],
    ["q2", { last: "wrong", times: 2, reason: "careless", confidence: "sure" }],
    ["q3", { last: "wrong", times: 1, reason: "not_known", confidence: "guess" }],
    ["q4", { last: "correct", times: 1, reason: null, confidence: "unsure" }],
    ["q5", { last: "correct", times: 2, reason: null, confidence: "guess" }],
    ["q6", { last: "wrong", times: 4, reason: "mixed_up", confidence: null }],
    ["q7", { last: "wrong", times: 1, reason: "guessed", confidence: "unsure" }],
    ["q8", { last: "correct", times: 1, reason: null, confidence: null }],
  ]);
  const bookmarks = new Set(["q1", "q9", "q12"]);
  const skipped = new Set(["q8", "q10"]);
  const filters = [
    "all",
    "unattempted",
    "bookmarked",
    "skipped",
    "incorrect",
    "careless",
    "not_known",
    "mixed_up",
    "guessed",
    "overconfident",
    "shaky",
  ];
  const rands = [1, 2, 7, 12345];
  const items = ids.map((id, i) => ({ id, focus: i % 3 === 0 }));
  const pools = {
    due: ["q2", "q3"],
    weak: ["q3", "q6", "q7", "q9"],
    fresh: ["q9", "q10", "q11", "q12"],
    rest: ids,
  };
  write("practice_pick.json", {
    ids,
    past: [...past].map(([id, p]) => ({ id, ...p })),
    bookmarks: [...bookmarks],
    skipped: [...skipped],
    filters: filters.map((f) => ({
      filter: f,
      expected: applyFilter(pool, f, past, bookmarks, skipped).map((q) => q.id),
    })),
    shuffles: rands.flatMap((seed) =>
      [0, 1, 2, 5, 12].map((n) => ({
        seed,
        n,
        expected: shuffled(ids.slice(0, n), mulberry32(seed)),
      })),
    ),
    focused: rands.flatMap((seed) =>
      [
        [4, 0.5],
        [6, 0.5],
        [12, 0.5],
        [3, 1],
        [5, 0],
        [20, 0.5],
      ].map(([count, share]) => ({
        seed,
        count,
        share,
        focus: items.filter((i) => i.focus).map((i) => i.id),
        expected: focusedDraw(
          ids,
          count,
          (id) => items.find((i) => i.id === id).focus,
          share,
          mulberry32(seed),
        ),
      })),
    ),
    smart: rands.flatMap((seed) =>
      [1, 5, 10, 20].map((count) => ({
        seed,
        count,
        pools,
        expected: composeSmart(pools, count, (xs) => shuffled(xs, mulberry32(seed))),
        focus: ["q1", "q2", "q3", "q9"],
        expectedFocused: composeSmartFocused(
          pools,
          count,
          (id) => ["q1", "q2", "q3", "q9"].includes(id),
          0.5,
          (xs) => shuffled(xs, mulberry32(seed)),
        ),
      })),
    ),
  });
}

// Printable paper: the exact HTML the web makes, so the Android page can be compared character for character.
{
  const opt = (text, correct) => ({ text, correct });
  const questions = [
    {
      qtype: "single_choice",
      stem: "Which vessel leaves the heart?",
      explanation: "The aorta carries blood out.",
      answer: {
        options: [opt("Aorta", true), opt("Vena cava", false), opt("Pulmonary vein", false)],
      },
    },
    {
      qtype: "sba",
      stem: 'Best <b>answer</b> & "quoted"?',
      explanation: "",
      answer: { options: [opt("A < B", false), opt("A > B", true)] },
    },
    {
      qtype: "multi_select",
      stem: "Pick all primes",
      explanation: "2, 3 and 5.",
      answer: { options: [opt("2", true), opt("3", true), opt("4", false), opt("5", true)] },
    },
    {
      qtype: "true_false",
      stem: "Judge each",
      explanation: "",
      answer: { options: [opt("The sun is a star", true), opt("Water boils at 50 C", false)] },
    },
    {
      qtype: "fill_blank",
      stem: "The {{1}} pumps blood to the {{ 2 }}.",
      explanation: "Heart and body.",
      answer: { blanks: [{ accepted: ["heart", "cor"] }, { accepted: ["body", ""] }] },
    },
    {
      qtype: "single_choice",
      stem: "বাংলা প্রশ্ন: রাজধানী কোনটি?",
      explanation: "ঢাকা",
      answer: { options: [opt("ঢাকা", true), opt("চট্টগ্রাম", false)] },
    },
    {
      qtype: "multi_select",
      stem: "No right answer chosen",
      explanation: "",
      answer: { options: [opt("x", false), opt("y", false)] },
    },
  ];
  const exam = (o = {}) => ({
    instructions: "Read each question.\nUse a <pen>.",
    minutes: 45,
    marksCorrect: 1,
    marksWrong: 0.25,
    ...o,
  });
  const cases = [
    { name: "plain list", q: questions, opts: { title: "  ", key: false, explanations: false } },
    {
      name: "plain with key",
      q: questions,
      opts: { title: 'Quiz "1" <x>', key: true, explanations: false },
    },
    {
      name: "plain with key and explanations",
      q: questions,
      opts: { title: "Quiz", key: true, explanations: true },
    },
    {
      name: "exam full",
      q: questions,
      opts: { title: "Final exam", key: true, explanations: true, exam: exam() },
    },
    {
      name: "exam no key",
      q: questions,
      opts: { title: "Mock", key: false, explanations: true, exam: exam() },
    },
    {
      name: "exam untimed no instructions",
      q: questions.slice(0, 2),
      opts: {
        title: "Short",
        key: true,
        explanations: false,
        exam: exam({ minutes: null, instructions: "   ", marksCorrect: 2, marksWrong: 0 }),
      },
    },
    {
      name: "exam fractional marks",
      q: questions.slice(2, 5),
      opts: {
        title: "Marks",
        key: true,
        explanations: true,
        exam: exam({ marksCorrect: 0.5, marksWrong: 1.5 }),
      },
    },
    {
      name: "one question",
      q: questions.slice(0, 1),
      opts: { title: "One", key: true, explanations: true },
    },
    { name: "empty", q: [], opts: { title: "Empty", key: true, explanations: true } },
  ];
  write("paper.json", {
    cases: cases.map((c) => ({
      name: c.name,
      questions: c.q,
      opts: c.opts,
      expected: paperHtml(c.q, c.opts),
    })),
  });
}

// PDF highlight boxes: slim each text box and join the ones on one line.
{
  const r = (x, y, w, h) => ({ x, y, w, h });
  const sets = [
    [],
    [r(0.1, 0.2, 0.3, 0.02)],
    [r(0.1, 0.2, 0.1, 0.02), r(0.21, 0.2, 0.1, 0.02), r(0.32, 0.2, 0.05, 0.02)],
    [r(0.5, 0.3, 0.2, 0.02), r(0.1, 0.2, 0.2, 0.02), r(0.1, 0.25, 0.4, 0.02)],
    [r(0.1, 0.2, 0.1, 0.02), r(0.6, 0.2, 0.1, 0.02)],
    [r(0.1, 0.2, 0.3, 0.02), r(0.2, 0.205, 0.3, 0.025), r(0.7, 0.2, 0.1, 0.02)],
    [r(0.1, 0.2, 0.1, 0.02), r(0.1, 0.2, 0.1, 0.02)],
  ];
  write("pdf_marks.json", { cases: sets.map((boxes) => ({ boxes, expected: tighten(boxes) })) });
}

// Focus timer engine: scripted runs, with every state and answer after each step.
{
  const MIN = 60000;
  const plan = (o = {}) => ({
    mode: "pomodoro",
    focusMin: 25,
    shortMin: 5,
    longMin: 15,
    cycles: 2,
    autoBreak: true,
    autoFocus: false,
    ...o,
  });
  const T0 = 1_700_000_000_000;
  const run = (name, steps) => {
    let t = null;
    const out = [];
    for (const s of steps) {
      let record = null;
      switch (s.op) {
        case "start":
          t = E.start(s.plan, s.now, s.id);
          break;
        case "pause":
          t = E.pause(t, s.now);
          break;
        case "resume":
          t = E.resume(t, s.now);
          break;
        case "reset":
          t = E.reset(t, s.now, s.id);
          break;
        case "restart":
          t = E.restart(t, s.now, s.id);
          break;
        case "skipBreak":
          t = E.skipBreak(t, s.now, s.id);
          break;
        case "finish": {
          const r = E.finishPhase(t, s.now, s.id);
          t = r.next;
          record = r.record;
          break;
        }
        case "next": {
          const r = E.nextSession(t, s.now, s.id);
          t = r.next;
          record = r.record;
          break;
        }
        case "stop":
          record = E.stop(t, s.now);
          break;
      }
      const q = t
        ? {
            elapsed: E.elapsedMs(t, s.now),
            remaining: E.remainingMs(t, s.now),
            progress: E.progress(t, s.now),
            running: E.isRunning(t),
            finished: E.isFinished(t, s.now),
            endedAt: E.endedAtMs(t),
            planned: E.plannedMs(t),
          }
        : null;
      out.push({
        step: s,
        timer: t,
        record: record ? { ...record, localDay: undefined } : null,
        q,
      });
    }
    return { name, steps: out };
  };
  const scenarios = [
    run("pomodoro full cycle", [
      { op: "start", now: T0, id: "id-focus-1", plan: plan() },
      { op: "pause", now: T0 + 10 * MIN },
      { op: "resume", now: T0 + 12 * MIN },
      { op: "finish", now: T0 + 27 * MIN, id: "id-break-1" },
      { op: "finish", now: T0 + 33 * MIN, id: "id-focus-2" },
      { op: "resume", now: T0 + 34 * MIN },
      { op: "finish", now: T0 + 60 * MIN, id: "id-long-1" },
      { op: "skipBreak", now: T0 + 61 * MIN, id: "id-focus-3" },
    ]),
    run("pomodoro closed past the end", [
      { op: "start", now: T0, id: "id-a", plan: plan({ focusMin: 10 }) },
      { op: "finish", now: T0 + 3 * 60 * MIN, id: "id-b" },
    ]),
    run("pomodoro stopped early and under a minute", [
      { op: "start", now: T0, id: "id-a", plan: plan() },
      { op: "stop", now: T0 + 30_000 },
      { op: "stop", now: T0 + 7 * MIN },
      { op: "next", now: T0 + 7 * MIN, id: "id-b" },
      { op: "next", now: T0 + 8 * MIN, id: "id-c" },
    ]),
    run("pomodoro auto both ways", [
      {
        op: "start",
        now: T0,
        id: "id-a",
        plan: plan({ autoBreak: false, autoFocus: true, cycles: 1 }),
      },
      { op: "finish", now: T0 + 25 * MIN, id: "id-b" },
      { op: "resume", now: T0 + 26 * MIN },
      { op: "finish", now: T0 + 40 * MIN, id: "id-c" },
    ]),
    run("stopwatch", [
      { op: "start", now: T0, id: "id-sw", plan: plan({ mode: "stopwatch" }) },
      { op: "pause", now: T0 + 90 * MIN },
      { op: "resume", now: T0 + 95 * MIN },
      { op: "stop", now: T0 + 100 * MIN },
      { op: "restart", now: T0 + 101 * MIN, id: "id-y" },
      { op: "reset", now: T0 + 102 * MIN, id: "id-z" },
      { op: "next", now: T0 + 103 * MIN, id: "id-x" },
    ]),
    run("stopwatch over a day is capped", [
      { op: "start", now: T0, id: "id-sw", plan: plan({ mode: "stopwatch" }) },
      { op: "stop", now: T0 + 30 * 60 * MIN },
    ]),
    run("countdown and custom end the run", [
      { op: "start", now: T0, id: "id-c1", plan: plan({ mode: "countdown", focusMin: 20 }) },
      { op: "finish", now: T0 + 20 * MIN, id: "id-n" },
      { op: "start", now: T0, id: "id-c2", plan: plan({ mode: "custom", focusMin: 45 }) },
      { op: "pause", now: T0 + 5 * MIN },
      { op: "stop", now: T0 + 30 * MIN },
    ]),
    run("clock jumps backwards", [
      { op: "start", now: T0, id: "id-a", plan: plan() },
      { op: "pause", now: T0 - 5 * MIN },
      { op: "resume", now: T0 - 4 * MIN },
      { op: "stop", now: T0 + 3 * MIN },
    ]),
  ];
  const plans = [
    null,
    5,
    "x",
    {},
    { mode: "zzz" },
    { mode: "pomodoro" },
    {
      mode: "pomodoro",
      focusMin: 0,
      shortMin: 999,
      longMin: -3,
      cycles: 99.6,
      autoBreak: false,
      autoFocus: 1,
    },
    { mode: "stopwatch", focusMin: "9", shortMin: NaN },
    { mode: "custom", focusMin: 12.4, autoFocus: true },
  ];
  const actives = [
    null,
    7,
    {},
    {
      id: "short",
      plan: plan(),
      phase: "focus",
      done: 0,
      startedAt: 1,
      runningSince: null,
      carriedMs: 0,
    },
    {
      id: "long-enough-id",
      plan: plan(),
      phase: "focus",
      done: 1.7,
      startedAt: 5,
      runningSince: null,
      carriedMs: 10,
    },
    {
      id: "long-enough-id",
      plan: plan(),
      phase: "long",
      done: 0,
      startedAt: 5,
      runningSince: 9,
      carriedMs: 0,
    },
    {
      id: "long-enough-id",
      plan: plan(),
      phase: "nope",
      done: 0,
      startedAt: 5,
      runningSince: null,
      carriedMs: 0,
    },
    {
      id: "long-enough-id",
      plan: plan(),
      phase: "short",
      done: 0,
      startedAt: 5,
      runningSince: "x",
      carriedMs: 0,
    },
    {
      id: "long-enough-id",
      plan: plan(),
      phase: "short",
      done: 0,
      startedAt: 5,
      runningSince: null,
      carriedMs: -1,
    },
    {
      id: "long-enough-id",
      plan: { mode: "bad" },
      phase: "short",
      done: 0,
      startedAt: 5,
      runningSince: null,
      carriedMs: 0,
    },
  ];
  write("focus_engine.json", {
    scenarios,
    plans: plans.map((p) => ({
      input: p === null ? null : typeof p === "number" && Number.isNaN(p) ? null : p,
      expected: E.cleanPlan(p),
    })),
    actives: actives.map((a) => ({ input: a, expected: E.cleanActive(a) })),
    clocks: [0, 999, 1000, 59_999, 60_000, 3_599_999, 3_600_000, 3_661_000, 86_399_000].flatMap(
      (ms) => [
        { ms, round: "down", expected: E.clock(ms) },
        { ms, round: "up", expected: E.clock(ms, "up") },
      ],
    ),
    durations: [0, 5, 59, 60, 61, 3599, 3600, 3660, 7325, 90061].map((sec) => ({
      sec,
      expected: E.duration(sec),
    })),
  });
}

// AI prompt maker: the exact prompts the web builds, compared character for character.
{
  const spec = (o = {}) => ({ ...DEFAULT_SPEC, ...o });
  const specs = [
    { name: "defaults", spec: spec() },
    {
      name: "anatomy exam style",
      spec: spec({
        subject: "Anatomy",
        chapter: "Thorax",
        topic: "Heart",
        subtopic: "Blood supply",
        examName: "MBBS 2nd Prof",
        institution: "DMC",
        examYear: "2024",
        source: "Past paper",
        tags: "heart, thorax;heart",
        level: "MBBS second professional",
        count: 10,
        types: ["sba", "true_false"],
      }),
    },
    {
      name: "auto count key",
      spec: spec({
        subject: "Physiology",
        topic: "Renal",
        autoCount: true,
        coverage: "key",
        explanation: "detailed",
      }),
    },
    {
      name: "auto count complete",
      spec: spec({
        subject: "Medicine",
        autoCount: true,
        coverage: "complete",
        difficulty: 4,
        optionCount: 4,
      }),
    },
    { name: "auto count standard", spec: spec({ subject: "Biochem", autoCount: true }) },
    {
      name: "recall style no explanation",
      spec: spec({
        subject: "Pharm",
        style: "recall",
        explanation: "none",
        difficulty: 2,
        types: ["single_choice"],
        optionCount: "auto",
      }),
    },
    {
      name: "scenario multi fill",
      spec: spec({
        subject: "Path",
        style: "scenario",
        types: ["multi_select", "fill_blank"],
        optionCount: 3,
        count: 40,
      }),
    },
    {
      name: "bangla",
      spec: spec({
        subject: "বাংলা",
        questionLanguage: "Bangla",
        explanationLanguage: "বাংলা",
        count: 5,
        extra: "  Keep it\n short  ",
      }),
    },
    {
      name: "language mismatch",
      spec: spec({
        subject: "Law",
        questionLanguage: "English",
        explanationLanguage: "French",
        count: 1,
        examYear: "20x4",
      }),
    },
    {
      name: "material",
      spec: spec({
        subject: "Notes",
        material: "The heart has four chambers.\nLine two.  ",
        count: 3,
      }),
    },
    { name: "material too long", spec: spec({ subject: "Long", material: "x".repeat(12500) }) },
    { name: "convert plain", spec: spec({ mode: "convert" }) },
    {
      name: "convert with level and options",
      spec: spec({
        mode: "convert",
        subject: "Physiology",
        level: "Final",
        optionCount: 4,
        examName: "FCPS",
        tags: "a,b",
        material: "Q1. text",
      }),
    },
    {
      name: "convert auto options",
      spec: spec({ mode: "convert", optionCount: "auto", types: ["sba"] }),
    },
    {
      name: "quotes and newlines",
      spec: spec({
        subject: 'A "quoted"\nname',
        topic: "tab\there",
        source: "back\\slash",
        count: 7,
      }),
    },
    { name: "count extremes", spec: spec({ subject: "X", count: 0 }) },
    { name: "count big", spec: spec({ subject: "X", count: 500 }) },
    { name: "count exactly 25 and 26", spec: spec({ subject: "X", count: 26 }) },
    {
      name: "all types explicit",
      spec: spec({
        subject: "X",
        types: ["sba", "single_choice", "multi_select", "true_false", "fill_blank"],
        difficulty: 5,
        count: 25,
      }),
    },
    {
      name: "many tags",
      spec: spec({ subject: "X", tags: Array.from({ length: 25 }, (_, i) => "t" + i).join(", ") }),
    },
  ];
  const issues = [
    [],
    [
      { row: 2, message: "Needs a stem." },
      { row: 1, message: "Needs options." },
      { row: 2, message: "Needs a stem." },
      { row: 2, message: "Pick one answer." },
    ],
    Array.from({ length: 120 }, (_, i) => ({ row: i + 1, message: "Bad " + i })),
  ];
  write("prompt_builder.json", {
    cases: specs.map((c) => ({
      name: c.name,
      spec: c.spec,
      prompt: buildPrompt(c.spec),
      plan: buildPlanPrompt(c.spec),
    })),
    fixes: issues.map((errors) => ({ errors, expected: buildFixPrompt(errors) })),
  });

  // Racing: scripted drives (steering and nitro by frame number) recorded every 30 frames.
  {
    const seededR = (seed) => {
      let x = seed >>> 0;
      return () => {
        x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
        return x / 4294967296;
      };
    };
    const runs = [];
    for (let seed = 1; seed <= 8; seed++) {
      const r = new Race(seededR(seed));
      const snaps = [];
      const events = [];
      const frames = 60 * 40;
      for (let f = 0; f < frames && !r.over; f++) {
        const mode = seed % 3;
        if (mode === 0) {
          // follow the open lane like a driver
          const next = r.rows.filter((w) => w.y > -0.9).sort((p, q) => p.y - q.y)[0];
          if (next) r.steer(raceLaneX(next.to));
        } else {
          r.steer(raceLaneX(Math.floor(f / 50 + seed) % 4) + (mode === 1 ? 0 : 0.5));
        }
        r.setNitro(Math.floor(f / 90) % 3 === 0);
        // uneven frame lengths so the fixed step accumulator is exercised
        const dt = f % 7 === 0 ? 1 / 30 : f % 5 === 0 ? 0.0123 : 1 / 60;
        for (const e of r.advance(dt)) events.push(`${f}:${e.type}${e.livesLeft ?? ""}`);
        if (f % 30 === 0) {
          const v = r.view();
          snaps.push({
            f,
            x: v.x,
            speed: v.speed,
            distance: v.distance,
            score: v.score,
            lives: v.lives,
            nitro: v.nitro,
            cars: v.cars.length,
            bolts: v.bolts.length,
            open: r.openLane,
          });
        }
      }
      runs.push({ seed, snaps, events, over: r.over });
    }
    write("racing.json", { runs });
  }

  // Table tennis: scoring, rally rules, physics samples and whole bot-vs-bot / scripted matches.
  {
    const seededP = (seed) => {
      let x = seed >>> 0;
      return () => {
        x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
        return x / 4294967296;
      };
    };
    const f6 = (n) => (typeof n === "number" ? n.toFixed(6) : String(n));
    const scoring = [];
    for (const rules of [
      { target: 11, winBy: 2, bestOf: 3 },
      { target: 5, winBy: 2, bestOf: 5 },
      { target: 21, winBy: 2, bestOf: 1 },
    ]) {
      for (let seed = 1; seed <= 12; seed++) {
        const r = seededP(seed * 7 + rules.target);
        let sc = ppNewScore(seed % 2);
        const rows = [];
        for (let i = 0; i < 160; i++) {
          const mp = ppMatchPoint(sc, rules);
          const w = r() < 0.3 + (seed % 5) * 0.1 ? 0 : 1;
          const a = ppAward(sc, rules, w);
          rows.push(
            `${w},${a.score.points},${a.score.sets},${a.score.setIndex},${a.setWon},${a.matchWon},${ppServerFor(a.score, rules)},${mp},${ppDeuce(a.score, rules)}`,
          );
          sc = a.score;
          if (a.matchWon !== null) break;
        }
        scoring.push({ rules, first: seed % 2, rows });
      }
    }
    const rallies = [];
    for (let seed = 1; seed <= 300; seed++) {
      const r = seededP(seed);
      const j = new PPRules();
      const server = seed % 2;
      j.begin(server);
      const rows = [];
      for (let i = 0; i < 12; i++) {
        const k = Math.floor(r() * 5);
        let v = null;
        let what;
        if (k === 0) {
          const p = Math.floor(r() * 2);
          j.hit(p);
          what = `h${p}`;
        } else if (k <= 2) {
          const s = Math.floor(r() * 2);
          v = j.bounce(s);
          what = `b${s}`;
        } else if (k === 3) {
          v = j.floor();
          what = "f";
        } else {
          const p = Math.floor(r() * 2);
          what = `c${p}=${j.canHit(p)}`;
        }
        rows.push(`${what}|${j.stage}|${j.hitter}|${j.bounced}|${v ? v.winner + v.reason : "-"}`);
      }
      rallies.push({ server, rows });
    }
    const physics = [];
    for (let i = 0; i < 80; i++) {
      const r = seededP(500 + i);
      const p = i % 2;
      const b = ppBall();
      b.x = 0.2 + r() * 1.1;
      b.y = p === 0 ? 2.2 + r() * 0.6 : 0.5 - r() * 0.5;
      b.z = 0.03 + r() * 0.35;
      b.vx = (r() - 0.5) * 2;
      b.vy = (p === 0 ? 1 : -1) * (1.5 + r() * 3.5);
      b.vz = r() - 0.5;
      b.top = r() * 1.2 - 0.6;
      b.side = r() * 0.8 - 0.4;
      const pad = ppPaddle();
      pad.x = b.x + (r() - 0.5) * 0.25;
      pad.vx = (r() - 0.5) * 6;
      pad.d = r() * 0.6 - 0.1;
      pad.vd = (r() - 0.4) * 9;
      const rally = Math.floor(r() * 20);
      const scale = i % 3 === 0 ? 0.78 : 1;
      const bonus = i % 4 === 0 ? 0.1 : null;
      const bin = { ...b };
      const arr = ppArrival(b, p, true);
      const hit = ppReturn(b, p, pad, { rally, scale, bonus: bonus ?? undefined });
      const sb = ppBall();
      ppToss(sb, p, pad.x);
      sb.z = 0.25;
      sb.vz = -1;
      const sbin = { ...sb };
      const plan = ppServe(sb, p, pad, scale);
      physics.push({
        ball: bin,
        paddle: { x: pad.x, vx: pad.vx, d: pad.d, vd: pad.vd },
        p,
        rally,
        scale,
        bonus,
        arrival: arr,
        hit: {
          u: hit.u,
          power: hit.power,
          perfect: hit.perfect,
          smash: hit.smash,
          speed: hit.speed,
          top: hit.top,
          side: hit.side,
          legal: hit.legal,
        },
        out: { x: b.x, y: b.y, z: b.z, vx: b.vx, vy: b.vy, vz: b.vz, top: b.top, side: b.side },
        serveIn: sbin,
        serve: {
          vx: plan.vx,
          vy: plan.vy,
          vz: plan.vz,
          legal: plan.legal,
          landX: plan.landX,
          landY: plan.landY,
          top: sb.top,
          side: sb.side,
        },
      });
    }
    const matches = [];
    const lv = ["easy", "normal", "hard", "expert"];
    const runGame = (opts, script, seconds) => {
      const events = [];
      const g = new PPGame({ ...opts, onEvent: (e) => events.push(e) });
      g.start();
      const rows = [];
      for (let f = 0; f < seconds * 60 && g.phase !== "matchComplete"; f++) {
        script?.(g, f);
        g.advance(1 / 60);
        if (f % 120 === 0)
          rows.push(
            `${f},${g.phase},${g.score.points},${g.score.sets},${g.rally},${f6(g.world.ball.x)},${f6(g.world.ball.y)},${f6(g.world.ball.z)}`,
          );
      }
      const ev = events.map((e) => {
        switch (e.type) {
          case "tick":
            return `tick${e.n}`;
          case "toss":
            return `toss${e.server}`;
          case "hit":
            return `hit${e.hit.player},${e.rally},${e.combo},${f6(e.hit.power)},${f6(e.hit.speed)},${e.hit.legal}`;
          case "bounce":
            return `bounce${e.side},${f6(e.speed)}`;
          case "milestone":
            return `mile${e.rally}`;
          case "point":
            return `point${e.winner},${e.rally},${e.reason}`;
          case "setEnd":
            return `set${e.winner}`;
          case "matchEnd":
            return `match${e.winner}`;
          case "matchPoint":
            return `mp${e.player}`;
          default:
            return e.type;
        }
      });
      const st = g.stats;
      return {
        rows,
        events: ev,
        final: {
          phase: g.phase,
          points: g.score.points,
          sets: g.score.sets,
          winner: g.winner,
          hits: st.players.map((x) => x.hits),
          longest: st.longestRally,
          rallies: st.rallies,
        },
      };
    };
    for (let i = 0; i < 6; i++) {
      const a = lv[i % 4],
        b = lv[(i + 1) % 4];
      const rules =
        i % 2 === 0 ? { target: 5, winBy: 2, bestOf: 1 } : { target: 7, winBy: 2, bestOf: 3 };
      matches.push({
        kind: "bots",
        seed: 40 + i,
        a,
        b,
        rules,
        ...runGame({ mode: "local", rules, bots: [a, b], rnd: seededP(40 + i) }, null, 600),
      });
    }
    for (let i = 0; i < 4; i++) {
      const rules = { target: 5, winBy: 2, bestOf: 1 };
      const level = lv[i];
      const script = (g, f) => {
        if (g.phase === "serve" && g.view().serveWait === 0) g.serve(0);
        const b = g.world.ball;
        g.setTarget(0, b.x + Math.sin(f / 40) * 0.1);
        g.setDepth(0, 0.15 + 0.35 * Math.max(0, Math.sin(f / 25)));
        if (f === 900 || f === 1500) g.pause();
        if (f === 960 || f === 1560) g.resume();
      };
      matches.push({
        kind: "human",
        seed: 70 + i,
        level,
        rules,
        ...runGame({ mode: "ai", level, rules, rnd: seededP(70 + i) }, script, 600),
      });
    }
    {
      const rules = { target: 11, winBy: 2, bestOf: 3 };
      const script = (g) => {
        const b = g.world.ball;
        g.setTarget(0, b.x);
        g.setDepth(0, 0.2);
        if (g.phase === "serve" && g.view().serveWait === 0) g.serve(0);
      };
      matches.push({
        kind: "practice",
        seed: 90,
        rules,
        ...runGame(
          { mode: "practice", rules, practiceSpeed: "slow", rnd: seededP(90) },
          script,
          60,
        ),
      });
    }
    write("pingpong_scoring.json", { scoring });
    write("pingpong_rules.json", { rallies });
    write("pingpong_physics.json", { physics });
    write("pingpong_matches.json", { matches });
  }

  // Cricket: delivery dice, shots, fielding outcomes and whole scripted innings with a fake clock.
  {
    // seeds are spread first (and four draws burnt) so neighbouring seeds give unrelated dice
    const seededC = (seed) => {
      let x = Math.imul(seed, 2654435761) >>> 0;
      const next = () => {
        x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
        return x / 4294967296;
      };
      for (let i = 0; i < 4; i++) next();
      return next;
    };
    const f6 = (n) => (typeof n === "number" ? n.toFixed(6) : String(n));
    const ds = ["easy", "medium", "hard"];
    const deliveries = [];
    for (let i = 0; i < 60; i++) {
      const d = ds[i % 3];
      const dl = crNewDelivery(i % 20, d, seededC(300 + i));
      deliveries.push(
        `${i % 20},${d},${300 + i},${dl.type},${dl.delayMs},${dl.speedMs},${dl.swing}`,
      );
    }
    const shots = [];
    const outcomes = [];
    for (let i = 0; i < 400; i++) {
      const r = seededC(900 + i);
      const d = ds[i % 3];
      const offset = (r() * 2 - 1) * 460;
      const aim = r() * 2 - 1;
      const dl = crNewDelivery(i % 10, d, r);
      const seed = 1500 + i;
      const sh = crMakeShot(offset, aim, dl, d, seededC(seed));
      shots.push({
        offset,
        aim,
        d,
        swing: dl.swing,
        seed,
        shot: sh ? { timing: sh.timing, angle: sh.angle, power: sh.power, air: sh.air } : null,
      });
      if (sh) {
        const oc = crResolve(sh, d, seededC(seed + 7));
        const fl = oc.flight;
        outcomes.push({
          angle: sh.angle,
          power: sh.power,
          air: sh.air,
          timing: sh.timing,
          d,
          seed: seed + 7,
          kind: oc.kind,
          runs: oc.runs,
          out: oc.out,
          label: oc.label,
          flight: fl
            ? {
                carry: fl.carry,
                airTime: fl.airTime,
                rollDist: fl.rollDist,
                rollT: fl.rollT,
                rollTime: fl.rollTime,
                stopX: fl.stop.x,
                stopY: fl.stop.y,
                fielder: fl.fielder,
                fielderTime: fl.fielderTime,
                caught: fl.caught,
                dropped: fl.dropped,
                duration: fl.duration,
              }
            : null,
        });
      }
    }
    const innings = [];
    const modesList = ["quick", "six", "wickets", "chase"];
    for (let i = 0; i < 12; i++) {
      const mode = modesList[i % 4];
      const d = ds[i % 3];
      const seed = 2100 + i;
      const kinds = [];
      let clock = 0;
      const eng = new CricketEngine({
        mode,
        difficulty: d,
        now: () => clock,
        rnd: seededC(seed),
        onEvent: (e, o) => kinds.push(`${e}:${o ? o.kind + o.runs : "-"}`),
      });
      eng.start();
      const views = [];
      // swing when the ball has covered this share of the way (offsets differ per ball); skip some balls
      const swingAtY = (n) => [0.26, 0.255, 0.27, 0.24, 0.262, 0.2, 9, 0.258][(n + i) % 8];
      for (let f = 0; f < 60 * 400 && eng.phase !== "over"; f++) {
        clock = f * 16;
        eng.update();
        if (eng.phase === "bowling") {
          const v = eng.view();
          if (v.ball.y >= swingAtY(eng.tally.balls)) eng.swing(((f % 7) - 3) / 3);
        }
        if (f === 700 || f === 1900) eng.pause();
        if (f === 760 || f === 1960) {
          clock = f * 16;
          eng.resume();
        }
        if (f % 27 === 0) {
          const v = eng.view();
          views.push(
            `${f},${v.phase},${f6(v.ball.x)},${f6(v.ball.y)},${f6(v.ball.h)},${v.ball.visible},${f6(v.swing)},${f6(v.stumpsDown)},${f6(v.fielders[0].x)},${f6(v.fielders[0].y)},${f6(v.bowler.y)},${f6(v.sincePlay)}`,
          );
        }
      }
      const t = eng.tally;
      innings.push({
        mode,
        d,
        seed,
        views,
        kinds,
        final: {
          phase: eng.phase,
          runs: t.runs,
          balls: t.balls,
          wickets: t.wickets,
          results: t.results.map((r) => `${r.kind}${r.runs}${r.timing}`),
        },
      });
    }
    write("cricket.json", { deliveries, shots, outcomes, innings });
  }

  // Pen writing: simplifying a line and finding the strokes under the eraser.
  {
    const seededI = (seed) => {
      let x = Math.imul(seed, 2654435761) >>> 0;
      const next = () => {
        x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
        return x / 4294967296;
      };
      for (let i = 0; i < 4; i++) next();
      return next;
    };
    const lines = [];
    for (let i = 0; i < 80; i++) {
      const r = seededI(7000 + i);
      const n = 1 + Math.floor(r() * (i % 4 === 0 ? 150 : 40));
      let x = r(),
        y = r();
      const pts = [];
      for (let k = 0; k < n; k++) {
        x = Math.min(1, Math.max(0, x + (r() - 0.5) * 0.02));
        y = Math.min(1, Math.max(0, y + (r() - 0.5) * 0.02));
        pts.push([x, y]);
      }
      lines.push({ pts, simplified: inkSimplify(pts), flat: inkSimplify(pts, 0.01) });
    }
    const strokes = lines.slice(0, 40).map((l, i) => ({
      id: `s${i}`,
      page: 1 + (i % 3),
      color: "blue",
      width: "medium",
      points: l.pts.slice(0, 30),
      createdAt: "",
    }));
    const queries = [];
    for (let i = 0; i < 300; i++) {
      const r = seededI(9000 + i);
      const at = [r(), r()];
      const page = 1 + (i % 3);
      const radius = [0.02, 0.05, 0.1][i % 3];
      const aspect = [1.0, 1.414, 0.7][i % 3];
      queries.push({ at, page, radius, aspect, hits: inkNear(strokes, page, at, radius, aspect) });
    }
    write("ink.json", { lines, strokes, queries });
  }
}

// Own-key AI: the requests the web sends to each provider, how it reads answers and errors, and
// whole multi-batch writing runs against scripted replies.
{
  const KEY = "sk-test-SECRET-123";
  const mkRes = (status, body, headers = {}) =>
    new Response(typeof body === "string" ? body : JSON.stringify(body), { status, headers });
  const outcome = async (cfg, status, body, headers) => {
    try {
      const text = await askAi(cfg, "p", {
        retryWaits: [],
        fetchImpl: async () => mkRes(status, body, headers),
      });
      return { ok: true, text };
    } catch (e) {
      return {
        ok: false,
        kind: e instanceof AiError ? e.kind : "plain",
        message: String(e.message),
      };
    }
  };
  const cfgOf = (provider, model) => ({ provider, key: KEY, model });
  const requests = [];
  for (const p of PROVIDERS) {
    for (const model of [p.defaultModel, "my model/v1:free"]) {
      for (const [prompt, maxTokens] of [
        ['Write 5 questions.\nসুন্দর "quoted"', undefined],
        ["short", 1234],
      ]) {
        let seen;
        await askAi(cfgOf(p.id, model), prompt, {
          maxTokens,
          retryWaits: [],
          fetchImpl: async (url, init) => {
            seen = { url, headers: init.headers, body: JSON.parse(init.body), method: init.method };
            return mkRes(200, {
              choices: [{ message: { content: "ok" } }],
              content: [{ text: "ok" }],
              candidates: [{ content: { parts: [{ text: "ok" }] } }],
            });
          },
        });
        requests.push({ provider: p.id, model, prompt, maxTokens: maxTokens ?? null, ...seen });
      }
    }
  }
  const answers = [];
  const good = {
    gemini: [
      { candidates: [{ content: { parts: [{ text: " hello " }, { text: "world" }] } }] },
      { candidates: [{ content: { parts: [] } }] },
      { promptFeedback: { blockReason: "SAFETY" } },
      {
        candidates: [{ content: { parts: [{ text: "x" }] } }],
        promptFeedback: { blockReason: "SAFETY" },
      },
      {},
      [],
      null,
    ],
    anthropic: [
      {
        content: [
          { type: "text", text: "A" },
          { type: "text", text: "B" },
        ],
      },
      { content: [] },
      { content: "nope" },
      {},
    ],
    openai: [
      { choices: [{ message: { content: "  hi there \n" } }] },
      { choices: [{ message: { content: "" } }] },
      { choices: [] },
      { choices: [{ message: { content: 5 } }] },
      {},
    ],
    openrouter: [{ choices: [{ message: { content: "via router" } }] }, { choices: [] }],
  };
  for (const [prov, bodies] of Object.entries(good)) {
    for (const body of bodies)
      answers.push({ provider: prov, body, result: await outcome(cfgOf(prov, "m"), 200, body) });
  }
  const failBodies = [
    { error: { message: "API key not valid. Please pass a valid API key." } },
    { error: { message: `Incorrect key ${KEY} provided` } },
    { message: "top level message" },
    { error: { message: "x".repeat(400) } },
    { error: { message: "multi\n  line\t text" } },
    "this is not json",
    {},
    null,
  ];
  const failures = [];
  for (const prov of ["gemini", "openai", "anthropic", "openrouter"]) {
    for (const status of [400, 401, 402, 403, 404, 418, 429, 500, 503]) {
      for (const body of failBodies) {
        failures.push({
          provider: prov,
          status,
          body,
          result: await outcome(cfgOf(prov, "bad-model"), status, body),
        });
      }
    }
  }
  // Retry behaviour: scripted statuses with waits recorded instead of slept.
  const retryCases = [];
  const scripts = [
    [[500], [200, "done"]],
    [
      [429, { "retry-after": "2" }],
      [200, "done"],
    ],
    [
      [429, { "retry-after": "100" }],
      [200, "done"],
    ],
    [[429], [429], [200, "done"]],
    [[503], [503], [503]],
    [[500], [500], [500], [200, "never"]],
    [[401], [200, "never"]],
    [["net"], [200, "done"]],
    [["net"], ["net"], ["net"]],
    [["net"], [500], [429, { "retry-after": "abc" }]],
  ];
  for (const script of scripts) {
    let i = 0;
    const waits = [];
    let calls = 0;
    let result;
    try {
      const text = await askAi(cfgOf("openai", "m"), "p", {
        retryWaits: [3, 9],
        onWait: (sec, why) => waits.push([sec, why]),
        fetchImpl: async () => {
          calls++;
          const [st, extra] = script[Math.min(i++, script.length - 1)];
          if (st === "net") throw new TypeError("fetch failed");
          if (st === 200) return mkRes(200, { choices: [{ message: { content: extra } }] });
          return mkRes(st, { error: { message: "busy" } }, typeof extra === "object" ? extra : {});
        },
      });
      result = { ok: true, text };
    } catch (e) {
      result = { ok: false, kind: e.kind, message: String(e.message) };
    }
    retryCases.push({ script: script.map(([a, b]) => [a, b ?? null]), calls, waits, result });
  }
  write("ai_providers.json", {
    providers: PROVIDERS,
    key: KEY,
    requests,
    answers,
    failures,
    retryCases,
  });

  const planTexts = [
    '{"plan":[{"point":"Anatomy of heart","questions":3},{"point":"Valves","questions":2}]}',
    '```json\n{"plan":[{"point":"A","questions":9},{"point":"","questions":2},{"point":"B","questions":0},{"point":"C","questions":"3"}]}\n```',
    'Here you go: {"plan":[{"point":"A","questions":5}]} thanks',
    "no json here",
    '{"plan":"nope"}',
    '{"plan":[]}',
    '{"plan":[{"point":"A","questions":2.6}]}',
    "{broken",
    JSON.stringify({
      plan: Array.from({ length: 40 }, (_, i) => ({
        point: "P" + i + "x".repeat(150),
        questions: 5,
      })),
    }),
    JSON.stringify({
      plan: Array.from({ length: 30 }, (_, i) => ({ point: "P" + i, questions: 4 })),
    }),
  ];
  const plans = planTexts.map((t) => ({ text: t, plan: parsePlan(t) }));
  const batchInputs = [
    [],
    [{ point: "a", questions: 5 }],
    [
      { point: "a", questions: 20 },
      { point: "b", questions: 5 },
      { point: "c", questions: 1 },
    ],
    [
      { point: "a", questions: 5 },
      { point: "b", questions: 5 },
      { point: "c", questions: 5 },
      { point: "d", questions: 5 },
      { point: "e", questions: 5 },
      { point: "f", questions: 5 },
    ],
    [
      { point: "a", questions: 24 },
      { point: "b", questions: 2 },
      { point: "c", questions: 24 },
    ],
  ];
  const batches = batchInputs.map((plan) => ({ plan, batches: planBatches(plan) }));

  const q = (n, tag) =>
    JSON.stringify(
      Array.from({ length: n }, (_, i) => ({
        type: "sba",
        stem: `${tag} question number ${i + 1} about the heart?`,
        options: [
          { text: "A", correct: true },
          { text: "B", correct: false },
          { text: "C", correct: false },
        ],
      })),
    );
  // Unusable replies are valid JSON with bad questions: the text of a JSON syntax error differs
  // between engines (Node, the phone), so a syntax error would make the web fixture engine-dependent.
  const bad = JSON.stringify([{ type: "sba", stem: "", options: [] }]);
  const base = { ...DEFAULT_SPEC, subject: "Anatomy" };
  const runs = [
    { name: "one batch", spec: { ...base, count: 5 }, replies: [{ text: q(5, "a") }] },
    {
      name: "fenced reply",
      spec: { ...base, count: 3 },
      replies: [{ text: "```json\n" + q(3, "a") + "\n```" }],
    },
    {
      name: "three batches",
      spec: { ...base, count: 60 },
      replies: [{ text: q(25, "a") }, { text: q(25, "b") }, { text: q(10, "c") }],
    },
    {
      name: "bad questions then good",
      spec: { ...base, count: 5 },
      replies: [{ text: bad }, { text: q(5, "a") }],
    },
    {
      name: "bad questions twice",
      spec: { ...base, count: 5 },
      replies: [{ text: bad }, { text: bad }],
    },
    {
      name: "later batch fails",
      spec: { ...base, count: 60 },
      replies: [{ text: q(25, "a") }, { status: 500 }, { status: 500 }, { status: 500 }],
    },
    { name: "first batch fails on key", spec: { ...base, count: 30 }, replies: [{ status: 401 }] },
    {
      name: "later batch with bad questions",
      spec: { ...base, count: 50 },
      replies: [{ text: q(25, "a") }, { text: bad }, { text: q(25, "b") }],
    },
    {
      name: "auto plan",
      spec: { ...base, autoCount: true },
      replies: [
        {
          text: '{"plan":[{"point":"Chambers","questions":5},{"point":"Valves","questions":5},{"point":"Vessels","questions":5},{"point":"Nerves","questions":5},{"point":"Embryology","questions":5},{"point":"Clinical","questions":5}]}',
        },
        { text: q(25, "a") },
        { text: q(5, "b") },
      ],
    },
    {
      name: "auto plan unreadable twice",
      spec: { ...base, autoCount: true },
      replies: [{ text: "nope" }, { text: "nope again" }],
    },
    {
      name: "auto plan needs second try",
      spec: { ...base, autoCount: true, coverage: "key" },
      replies: [
        { text: "hmm" },
        { text: '{"plan":[{"point":"Only","questions":2}]}' },
        { text: q(2, "z") },
      ],
    },
    {
      name: "convert",
      spec: { ...base, mode: "convert", material: "Q1. text" },
      replies: [{ text: q(7, "c") }],
    },
    {
      name: "count over 200",
      spec: { ...base, count: 500 },
      replies: Array.from({ length: 8 }, (_, i) => ({ text: q(25, "k" + i) })),
    },
  ];
  const generated = [];
  for (const r of runs) {
    let i = 0;
    const prompts = [];
    const progress = [];
    let result;
    try {
      const out = await generateMany(cfgOf("openai", "m"), r.spec, {
        retryWaits: [],
        onProgress: (p) => progress.push(p),
        fetchImpl: async (_url, init) => {
          prompts.push(JSON.parse(init.body).messages[0].content);
          const rep = r.replies[i++] ?? { text: "" };
          if (rep.status) return mkRes(rep.status, { error: { message: "nope" } });
          return mkRes(200, { choices: [{ message: { content: rep.text } }] });
        },
      });
      result = { ok: true, ...out };
    } catch (e) {
      result = { ok: false, message: String(e.message) };
    }
    generated.push({ name: r.name, spec: r.spec, replies: r.replies, prompts, progress, result });
  }
  write("ai_generate.json", { plans, batches, generated });
}

// Theme tokens: the website's colours, radii, fonts and motion for each theme, as Dart constants.
{
  const { themeList } = await import("../src/ui-kit/themes/registry.ts");
  const dartEnum = { default: "defaultTheme", forest: "forest", space: "space", amoled: "amoled" };
  const fontName = (css) =>
    css.split(",")[0].replace(/["']/g, "").replace(" Variable", "").replace(/\s+/g, "");
  const px = (v) => parseFloat(v);
  const ms = (v) => parseFloat(v);
  const col = (h) => `Color(0xFF${h.replace("#", "").toUpperCase()})`;
  const names = [
    "bg",
    "surface1",
    "surface2",
    "surface3",
    "text",
    "textMuted",
    "accent",
    "accentContrast",
    "border",
    "borderStrong",
    "focus",
    "success",
    "warning",
    "danger",
    "chart1",
    "chart2",
    "chart3",
    "chart4",
  ];
  let dart = `// GENERATED by scripts/android-fixtures.mjs from src/ui-kit/themes (the website's tokens). Do not edit by hand.
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// One theme in one light or dark mode: the same names and values as the website.
class ThemeTokens {
  const ThemeTokens({
${names.map((n) => `    required this.${n},`).join("\n")}
    required this.radiusControl,
    required this.radiusCard,
    required this.fontHeading,
    required this.fontBody,
    required this.fontMono,
    required this.motionFastMs,
    required this.motionBaseMs,
    required this.ringRound,
  });
${names.map((n) => `  final Color ${n};`).join("\n")}
  final double radiusControl, radiusCard;
  final String fontHeading, fontBody, fontMono;
  final int motionFastMs, motionBaseMs;
  final bool ringRound;
}

/// Modes each theme supports (Space and AMOLED are dark only, like the website).
const themeModes = <LearivoTheme, List<Brightness>>{
${themeList
  .map(
    (t) =>
      `  LearivoTheme.${dartEnum[t.id]}: [${Object.keys(t.modes)
        .map((m) => "Brightness." + m)
        .join(", ")}],`,
  )
  .join("\n")}
};

const themeTokens = <LearivoTheme, Map<Brightness, ThemeTokens>>{
`;
  for (const t of themeList) {
    dart += `  LearivoTheme.${dartEnum[t.id]}: {\n`;
    for (const [mode, set] of Object.entries(t.modes)) {
      const st = set.style;
      dart += `    Brightness.${mode}: ThemeTokens(\n`;
      for (const n of names) dart += `      ${n}: ${col(set.colors[n])},\n`;
      dart += `      radiusControl: ${px(st.radiusControl)},\n      radiusCard: ${px(st.radiusCard)},\n      fontHeading: '${fontName(st.fontHeading)}',\n      fontBody: '${fontName(st.fontBody)}',\n      fontMono: '${fontName(st.fontMono)}',\n      motionFastMs: ${ms(st.motionFast)},\n      motionBaseMs: ${ms(st.motionBase)},\n      ringRound: ${st.ringCap === "round"},\n    ),\n`;
    }
    dart += `  },\n`;
  }
  dart += `};\n`;
  writeFileSync(new URL("../mobile/lib/app/theme_tokens.g.dart", import.meta.url), dart);
}

// Coach: the words and the rules of the notification coach, shared with the phone.
{
  const { BANK, compose } = await import("../supabase/functions/push/messages.ts");
  const coach = await import("../supabase/functions/push/coach.ts");
  const q = (t) =>
    "'" + t.replaceAll("\\", "\\\\").replaceAll("'", "\\'").replaceAll("$", "\\$") + "'";
  let dart = `// GENERATED by scripts/android-fixtures.mjs from supabase/functions/push/messages.ts. Do not edit by hand.
// ignore_for_file: lines_longer_than_80_chars

/// The words of the Coach: kind -> voice -> list of (title, body) templates.
const coachBank = <String, Map<String, List<(String, String)>>>{
`;
  for (const [kind, voices] of Object.entries(BANK)) {
    dart += `  '${kind}': {\n`;
    for (const [voice, list] of Object.entries(voices)) {
      dart += `    '${voice}': [\n`;
      for (const w of list) dart += `      (${q(w.title)}, ${q(w.body)}),\n`;
      dart += `    ],\n`;
    }
    dart += `  },\n`;
  }
  dart += `};\n`;
  writeFileSync(new URL("../mobile/lib/domain/coach_bank.g.dart", import.meta.url), dart);

  // compose() cases
  const toks = {
    name: "Rahim",
    left: "12 questions",
    goal: "20 questions",
    streak: "6-day",
    streakN: "6",
    due: "9 cards",
    days: "7 days",
    exam: "your exam",
    subject: "Renal physiology",
    pct: "54%",
    wkN: "84 questions",
    wkPct: "71%",
    trend: "up 6 points",
    away: "3 days",
  };
  const composeCases = [];
  for (const kind of Object.keys(BANK))
    for (const tone of ["mix", "motivating", "funny", "firm"])
      for (const day of [0, 1, 2, 3, 20000, 20800])
        for (const seed of ["u1:" + kind, "preview", "another-user:" + kind]) {
          composeCases.push({
            kind,
            tone,
            day,
            seed,
            tokens: toks,
            out: compose(kind, tone, toks, seed, day),
          });
        }
  write("coach_compose.json", composeCases);

  // decide() cases from a fixed pseudo-random walk over the facts
  let x = 987654321;
  const rnd = (n) => {
    x = (Math.imul(x, 1664525) + 1013904223) >>> 0;
    return x % n;
  };
  const pick = (a) => a[rnd(a.length)];
  const days = ["2026-12-06", "2026-12-07", "2026-12-08", "2026-12-12", "2026-12-13", "2026-12-14"];
  const times = [
    "06:30",
    "08:00",
    "10:15",
    "18:00",
    "18:30",
    "19:00",
    "19:30",
    "20:15",
    "20:45",
    "20:45",
    "21:00",
    "21:35",
    "22:30",
    "23:50",
  ];
  const decideCases = [];
  const perKind = {};
  for (let i = 0; i < 20000; i++) {
    const date = pick(days);
    const time = pick(times);
    const f = {
      userId: pick(["u1", "u2", "student-7"]),
      localNow: `${date}T${time}:00`,
      tone: pick(["mix", "motivating", "funny", "firm"]),
      studyTime: pick(["18:00:00", "07:00:00", "20:00:00", "19:00:00"]),
      quietStart: pick(["22:00:00", "23:00:00", "21:30:00", "22:00:00"]),
      quietEnd: pick(["07:00:00", "06:00:00", "08:00:00"]),
      kinds: pick([
        {},
        {},
        { exam: false },
        { streak: false, daily: false },
        { weekly: false },
        { revision: false, weak: false },
        { comeback: false },
      ]),
      maxPerDay: pick([1, 2, 3]),
      snoozeUntil: pick([
        null,
        null,
        null,
        null,
        null,
        null,
        null,
        "2030-01-01T00:00:00Z",
        "2020-01-01T00:00:00Z",
      ]),
      displayName: pick(["Rahim Uddin", "", "  Sara ", "Ayesha Khan"]),
      dailyGoal: pick([10, 20, 30]),
      answeredToday: pick([0, 0, 0, 3, 10, 25, 40]),
      streak: pick([0, 1, 2, 6, 15]),
      daysAway: pick([null, null, 0, 1, 2, 3, 5, 7, 14, 20]),
      dueCards: pick([0, 3, 7, 8, 30]),
      examDate: pick([
        null,
        null,
        ...[0, 1, 3, 5, 7, 14, 30, 30].map((n) =>
          new Date(Date.parse(date) + n * 86400000).toISOString().slice(0, 10),
        ),
      ]),
      examTitle: pick(["", "Final MBBS", "  Anatomy  "]),
      weakSubject: pick([null, "Renal physiology", "Anatomy"]),
      weakPercent: pick([null, 40, 59, 60, 85]),
      weekAnswered: pick([0, 12, 84]),
      weekPercent: pick([null, 71, 54]),
      prevWeekPercent: pick([null, 65, 71, 80]),
      sentToday: pick([0, 0, 0, 0, 0, 0, 1, 2, 3]),
      sentKindsToday: pick([
        [],
        [],
        [],
        [],
        [],
        ["daily"],
        ["streak"],
        ["exam"],
        ["weekly"],
        ["revision", "streak"],
      ]),
      lastSentAt: pick([null, null, null, null, "2026-12-12T00:00:00Z", "2020-01-01T00:00:00Z"]),
      ignoredInARow: pick([0, 0, 0, 0, 0, 0, 0, 4, 5, 9, 10, 12]),
      totalAnswers: pick([40, 40, 40, 400, 0]),
    };
    const now = new Date(`${date}T${time}:00Z`);
    const res = coach.decide(f, now);
    const key = res ? res.kind + ":" + res.voice : "none";
    perKind[key] = (perKind[key] ?? 0) + 1;
    if (perKind[key] <= (res ? 8 : 150))
      decideCases.push({ facts: f, nowIso: now.toISOString(), out: res });
  }
  write("coach_decide.json", decideCases);
}

// ---- backup file (format learivo-backup, version 3) ----
{
  const { createHash } = await import("node:crypto");
  const { seal } = await import("../src/account/backup/seal.ts");
  const answer = (...t) => ({ options: t.map((x, i) => ({ text: x, correct: i === 0 })) });
  const body = {
    format: "learivo-backup",
    version: 3,
    createdAt: "2026-12-01T10:00:00.000Z",
    questions: [
      {
        type: "sba",
        stem: "Which nerve supplies the diaphragm? \u2014 \u09b8\u09cd\u09a8\u09be\u09af\u09bc\u09c1",
        explanation: "C3-C5 keeps the diaphragm alive.",
        options: [
          { text: "Phrenic", correct: true },
          { text: "Vagus", correct: false },
        ],
        subject: "Anatomy",
      },
    ],
    notes: [{ questionHash: null, title: 'Ward "round"', body: "line one\nline two\ttabbed" }],
    bookmarks: ["abc123"],
    flashcards: [{ front: "ECG lead I", back: "Left arm vs right arm" }],
    glossary: [{ term: "Ischaemia", definition: "Low blood supply" }],
    examTarget: { title: "Final", date: "2027-06-01", subjectIds: [] },
    dailyGoal: 25,
    cards: [
      {
        questionHash: "abc123",
        card: {
          state: "review",
          due: "2026-12-20T00:00:00.000Z",
          stability: 4.5,
          difficulty: 6,
          reps: 3,
          lapses: 1,
          lastReview: "2026-12-10T00:00:00.000Z",
        },
      },
    ],
    exams: [
      {
        title: "Mock 1",
        instructions: "",
        timeLimitSec: 3600,
        marksCorrect: 1,
        marksWrong: 0.25,
        randomize: true,
        rules: [{ path: ["Anatomy"], count: 10 }],
      },
    ],
    attempts: [
      {
        kind: "practice",
        title: "Quick practice",
        examTitle: null,
        instantFeedback: true,
        timeLimitSec: null,
        marksCorrect: 1,
        marksWrong: 0,
        startedAt: "2026-12-02T08:00:00.000Z",
        submittedAt: "2026-12-02T08:05:00.000Z",
        secondsSpent: 300,
        items: [
          {
            questionHash: "abc123",
            snapshot: {
              qtype: "sba",
              stem: "Which nerve supplies the diaphragm?",
              explanation: "",
              answer: answer("Phrenic", "Vagus"),
              difficulty: 2,
              path: ["Anatomy"],
            },
            response: { choices: [0] },
            flagged: true,
            seconds: 20,
            mistakeReason: null,
            confidence: "sure",
            verdict: "correct",
            credit: 1,
            marks: 1,
          },
        ],
      },
    ],
    collections: [{ name: "Revise soon", hashes: ["abc123"] }],
    homeLayout: null,
  };
  const COUNTED = [
    "questions",
    "notes",
    "bookmarks",
    "flashcards",
    "glossary",
    "cards",
    "exams",
    "attempts",
    "collections",
  ];
  const withManifest = (b) => ({
    ...b,
    manifest: {
      schema: 3,
      counts: Object.fromEntries(COUNTED.map((k) => [k, b[k].length])),
      sha256: createHash("sha256").update(JSON.stringify(b)).digest("hex"),
    },
  });
  const file = JSON.stringify(withManifest(body), null, 2);
  write("backup_v3.json", JSON.parse(file));
  // Sealing uses a random salt, so this file is made once and kept (the drift check must not rewrite it).
  const sealedPath = `${out}/backup_v3_sealed.json`;
  if (!existsSync(sealedPath))
    writeFileSync(sealedPath, (await seal(file, "correct horse battery")) + "\n");
}
process.exit(0); // askAi leaves a 90 s timeout timer pending

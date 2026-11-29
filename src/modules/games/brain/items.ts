import { normalizeAnswer } from "../../practice/domain/grading.ts";
import type { QuestionRecord } from "../../question-bank/data/repo.ts";
import type { GlossaryTerm } from "../../workspace/domain/cards.ts";

/** One thing to answer: a prompt and a few options, exactly one of them right. Built from the student's own content. */
export interface Item {
  /** Unique within a round. */
  key: string;
  prompt: string;
  /** A line of extra context. */
  note?: string;
  /** Show the note above the prompt (the question a statement belongs to) instead of below it. */
  noteAbove?: boolean;
  options: string[];
  correct: number;
  explanation: string;
  /** Subject and chapter, for the result line. */
  area: string;
}

export const areaOf = (path: readonly string[], depth = 2) =>
  path.slice(0, depth).join(" › ") || "Unclassified";

export function shuffle<T>(list: readonly T[], rnd: () => number = Math.random): T[] {
  const a = [...list];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rnd() * (i + 1));
    [a[i], a[j]] = [a[j]!, a[i]!];
  }
  return a;
}

const distinct = (texts: readonly string[]) =>
  new Set(texts.map(normalizeAnswer)).size === texts.length;

/** Single best answer and single choice questions, with their options shuffled. */
export function choiceItems(
  qs: readonly QuestionRecord[],
  rnd: () => number = Math.random,
): Item[] {
  const out: Item[] = [];
  for (const q of qs) {
    if (q.qtype !== "sba" && q.qtype !== "single_choice") continue;
    if (!("options" in q.answer)) continue;
    const opts = q.answer.options;
    if (opts.length < 2 || opts.filter((o) => o.correct).length !== 1) continue;
    if (!distinct(opts.map((o) => o.text))) continue;
    const order = shuffle(opts, rnd);
    out.push({
      key: q.id,
      prompt: q.stem,
      options: order.map((o) => o.text),
      correct: order.findIndex((o) => o.correct),
      explanation: q.explanation,
      area: areaOf(q.path),
    });
  }
  return out;
}

export const TRUE_FALSE = ["True", "False"] as const;

/**
 * Statements to judge as true or false.
 * A true or false question gives each of its statements. A choice question gives one true claim
 * (the stem with the right option) and one false claim (the stem with a wrong option).
 */
export function statementItems(
  qs: readonly QuestionRecord[],
  rnd: () => number = Math.random,
): Item[] {
  const out: Item[] = [];
  const make = (
    q: QuestionRecord,
    i: number,
    prompt: string,
    note: string | undefined,
    truth: boolean,
    noteAbove = false,
  ) =>
    out.push({
      key: `${q.id}:${i}`,
      prompt,
      note,
      noteAbove,
      options: [...TRUE_FALSE],
      correct: truth ? 0 : 1,
      explanation: q.explanation,
      area: areaOf(q.path),
    });
  for (const q of qs) {
    if (!("options" in q.answer)) continue;
    const opts = q.answer.options;
    if (q.qtype === "true_false") {
      opts.forEach((o, i) => make(q, i, o.text, q.stem, o.correct, true));
    } else if (q.qtype === "sba" || q.qtype === "single_choice") {
      const right = opts.findIndex((o) => o.correct);
      const wrong = opts.flatMap((o, i) => (o.correct ? [] : [i]));
      if (right < 0 || wrong.length === 0) continue;
      const w = wrong[Math.floor(rnd() * wrong.length)]!;
      make(q, right, q.stem, `Answer: ${opts[right]!.text}`, true);
      make(q, w, q.stem, `Answer: ${opts[w]!.text}`, false);
    }
  }
  return out;
}

export const BLANK = "_____";
const sentencesOf = (text: string) =>
  text
    .split(/(?<=[.!?])\s+/)
    .map((s) => s.trim())
    .filter((s) => s.length >= 30 && s.length <= 240);
const escape = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

/**
 * Sentences with one key word hidden, and the word to pick back.
 * From fill in the blank questions (the stem with one blank hidden) and from explanations that
 * mention a glossary term (the term is hidden). The other choices come from the student's own
 * answers and terms.
 */
export function gapItems(
  qs: readonly QuestionRecord[],
  glossary: readonly GlossaryTerm[],
  rnd: () => number = Math.random,
): Item[] {
  const out: Item[] = [];
  const seen = new Set<string>();
  const blankAnswers: string[] = [];
  for (const q of qs)
    if ("blanks" in q.answer)
      for (const b of q.answer.blanks) if (b.accepted[0]) blankAnswers.push(b.accepted[0]);
  const terms = [...new Set(glossary.map((g) => g.term.trim()).filter((t) => t.length >= 3))];

  const push = (
    key: string,
    prompt: string,
    right: string,
    pool: readonly string[],
    q: QuestionRecord,
  ) => {
    const wrong = shuffle(
      [...new Set(pool)].filter((p) => normalizeAnswer(p) !== normalizeAnswer(right)),
      rnd,
    ).slice(0, 3);
    if (wrong.length < 2 || seen.has(prompt)) return;
    seen.add(prompt);
    const options = shuffle([right, ...wrong], rnd);
    out.push({
      key,
      prompt,
      options,
      correct: options.indexOf(right),
      explanation: q.explanation,
      area: areaOf(q.path),
    });
  };

  for (const q of qs) {
    if ("blanks" in q.answer && q.qtype === "fill_blank") {
      const blanks = q.answer.blanks;
      blanks.forEach((b, i) => {
        const right = b.accepted[0];
        if (!right) return;
        let prompt = q.stem;
        blanks.forEach((o, j) => {
          prompt = prompt.replaceAll(`{{${j + 1}}}`, j === i ? BLANK : (o.accepted[0] ?? BLANK));
        });
        push(`${q.id}:b${i}`, prompt, right, blankAnswers, q);
      });
    }
    if (terms.length >= 3 && q.explanation) {
      let n = 0;
      for (const s of sentencesOf(q.explanation)) {
        const term = terms.find((t) => new RegExp(`\\b${escape(t)}\\b`, "i").test(s));
        if (!term) continue;
        const shown = s.match(new RegExp(`\\b${escape(term)}\\b`, "i"))![0];
        const others = terms.filter((t) => !new RegExp(`\\b${escape(t)}\\b`, "i").test(s));
        push(
          `${q.id}:g${n++}`,
          s.replace(new RegExp(`\\b${escape(term)}\\b`, "i"), BLANK),
          shown,
          others,
          q,
        );
      }
    }
  }
  return out;
}

/** The boss made of the whole bank, for a bank where no single topic has enough questions. */
export const ALL_TOPICS = "All your questions";

export interface BossChoice {
  /** Subject and chapter, such as "Anatomy › Thorax". */
  area: string;
  /** Share right in past sessions, or null when there is no history for it yet. */
  accuracy: number | null;
  answered: number;
  questions: number;
}

/**
 * The areas a student could fight, weakest first. Areas the student has answered at least
 * `minAnswers` questions in come first, ordered by accuracy; then areas with no history, biggest first.
 * An area needs at least `minQuestions` choice questions to be a fight. When no area has that many but
 * the whole bank does, the boss is the whole bank.
 */
export function bossChoices(
  qs: readonly QuestionRecord[],
  stats: readonly { name: string; correct: number; total: number }[],
  minAnswers = 3,
  minQuestions = 4,
  max = 3,
): BossChoice[] {
  const count = new Map<string, number>();
  for (const it of choiceItems(qs, () => 0.5)) count.set(it.area, (count.get(it.area) ?? 0) + 1);
  const rows: BossChoice[] = [...count.entries()]
    .filter(([, n]) => n >= minQuestions)
    .map(([area, n]) => {
      const s = stats.find((x) => x.name === area);
      return {
        area,
        accuracy: s && s.total >= minAnswers ? s.correct / s.total : null,
        answered: s?.total ?? 0,
        questions: n,
      };
    });
  const known = rows
    .filter((r) => r.accuracy !== null)
    .sort(
      (a, b) =>
        a.accuracy! - b.accuracy! || b.answered - a.answered || a.area.localeCompare(b.area),
    );
  const unknown = rows
    .filter((r) => r.accuracy === null)
    .sort((a, b) => b.questions - a.questions || a.area.localeCompare(b.area));
  const out = [...known, ...unknown].slice(0, max);
  const all = [...count.values()].reduce((a, b) => a + b, 0);
  const rest = [...count.values()].some((n) => n >= minQuestions);
  if (!rest && all >= minQuestions)
    out.push({ area: ALL_TOPICS, accuracy: null, answered: 0, questions: all });
  return out;
}

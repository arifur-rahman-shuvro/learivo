/** Finding words inside a book's text. */

export interface Hit {
  page: number;
  /** Position of this hit among the hits on its page, from 0. */
  nth: number;
  snippet: string;
}

export function squash(text: string): string {
  return text.replace(/\s+/g, " ").trim();
}

/** Every position of `query` in `text`, ignoring case and extra spaces. */
export function findAll(text: string, query: string): number[] {
  const q = squash(query).toLowerCase();
  if (q.length < 2) return [];
  const hay = squash(text).toLowerCase();
  const out: number[] = [];
  let i = hay.indexOf(q);
  while (i !== -1 && out.length < 500) {
    out.push(i);
    i = hay.indexOf(q, i + q.length);
  }
  return out;
}

/** A short piece of text around a hit, for the results list. */
export function snippet(text: string, at: number, length: number): string {
  const t = squash(text);
  const start = Math.max(0, at - 36);
  const end = Math.min(t.length, at + length + 56);
  return `${start > 0 ? "…" : ""}${t.slice(start, end)}${end < t.length ? "…" : ""}`;
}

export function hitsOnPage(page: number, text: string, query: string): Hit[] {
  const t = squash(text);
  const q = squash(query);
  return findAll(t, q).map((at, nth) => ({ page, nth, snippet: snippet(t, at, q.length) }));
}

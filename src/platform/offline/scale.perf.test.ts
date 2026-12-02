import { describe, expect, it } from "vitest";
import { MemoryRepo } from "../../modules/question-bank/data/memoryRepo.ts";
import { DEFAULT_QUERY } from "../../modules/question-bank/data/repo.ts";
import { blankQuestion } from "../../modules/question-bank/domain/model.ts";
import { PackRepo, buildPack } from "./pack.ts";
import { TF_ANSWER } from "../../testing/fixtures.ts";

const N = 10_000;

/** Generous ceilings: they catch an accidental slowdown to something a phone would struggle with. */
describe("a large question bank", () => {
  it(`lists, searches and counts ${N} questions on this device within a few seconds`, async () => {
    const bank = new MemoryRepo();
    const inputs = Array.from({ length: N }, (_, i) => ({
      ...blankQuestion("true_false"),
      stem: `Question ${i} about ${["heart", "kidney", "liver", "lung"][i % 4]} physiology`,
      answer: TF_ANSWER,
      path: [`Subject ${i % 20}`, `Chapter ${i % 7}`],
      tags: [`tag${i % 15}`],
    }));
    await bank.create(inputs);

    let t = performance.now();
    const pack = await buildPack(bank);
    const build = performance.now() - t;
    const repo = new PackRepo(pack);

    t = performance.now();
    const page = await repo.list({ ...DEFAULT_QUERY });
    const first = performance.now() - t;
    t = performance.now();
    const found = await repo.list({ ...DEFAULT_QUERY, search: "kidney physiology" });
    const search = performance.now() - t;

    console.log(
      `scale: build ${build.toFixed(0)} ms, first page ${first.toFixed(0)} ms, search ${search.toFixed(0)} ms`,
    );
    expect(page.total).toBe(N);
    expect(found.total).toBe(N / 4);
    expect(build).toBeLessThan(8000);
    expect(first).toBeLessThan(1500);
    expect(search).toBeLessThan(1500);
  }, 60_000);
});

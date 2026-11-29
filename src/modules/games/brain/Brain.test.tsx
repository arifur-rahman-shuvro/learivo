import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { ThemeProvider } from "../../../ui-kit/themes/ThemeProvider.tsx";
import { MemoryRepo } from "../../question-bank/data/memoryRepo.ts";
import { BankProvider } from "../../question-bank/ui/bank.tsx";
import { blankQuestion, type QuestionInput } from "../../question-bank/domain/model.ts";
import { MemoryAttempts } from "../../practice/data/memoryAttempts.ts";
import { PracticeProvider } from "../../practice/ui/practice.tsx";
import { MemoryWorkspace } from "../../workspace/data/memoryWorkspace.ts";
import { WorkspaceProvider } from "../../workspace/ui/workspace.tsx";
import Streak from "./Streak.tsx";
import Boss from "./Boss.tsx";
import Blitz from "./Blitz.tsx";
import Gap from "./Gap.tsx";
import type { GameProps } from "../types.ts";

const sba = (i: number, path = ["Anatomy", "Thorax"]): QuestionInput => ({
  ...blankQuestion("sba"),
  stem: `Question ${i}`,
  explanation: `Because ${i}`,
  path,
  answer: {
    options: [
      { text: `right ${i}`, correct: true },
      { text: `wrong ${i}a`, correct: false },
      { text: `wrong ${i}b`, correct: false },
    ],
  },
});
const fill = (i: number, word: string): QuestionInput => ({
  ...blankQuestion("fill_blank"),
  stem: `Sentence ${i} hides {{1}} here`,
  answer: { blanks: [{ accepted: [word] }] },
});

async function open(Game: (p: GameProps) => React.ReactNode, qs: QuestionInput[]) {
  const bank = new MemoryRepo();
  if (qs.length) await bank.create(qs);
  const onExit = vi.fn();
  const onFinish = vi.fn();
  render(
    <ThemeProvider>
      <BankProvider repo={bank}>
        <PracticeProvider attempts={new MemoryAttempts()}>
          <WorkspaceProvider repo={new MemoryWorkspace()}>
            <Game onExit={onExit} onFinish={onFinish} />
          </WorkspaceProvider>
        </PracticeProvider>
      </BankProvider>
    </ThemeProvider>,
  );
  return { onExit, onFinish };
}
const start = async () => fireEvent.click(await screen.findByRole("button", { name: "Start" }));
const text = (id: string) => screen.getByTestId(id).textContent;
/** The button that holds the right answer for the question on screen (its text starts with "right"). */
const answer = (ok: boolean) => {
  const group = screen.getByRole("group", { name: "Answers" });
  const buttons = [...group.querySelectorAll("button")];
  const want = buttons.find((b) => (b.textContent ?? "").startsWith("right")) ?? buttons[0]!;
  const pickIt = ok ? want : buttons.find((b) => b !== want)!;
  fireEvent.click(pickIt);
};
const next = () => fireEvent.click(screen.getByRole("button", { name: /^(Next|See result)$/ }));

afterEach(() => {
  cleanup();
  window.localStorage.clear();
});

describe("Streak run", () => {
  it("says what is missing when the bank is too small", async () => {
    await open(Streak, [sba(1)]);
    expect(await screen.findByText("Not enough to play yet")).toBeTruthy();
    expect(screen.queryByRole("button", { name: "Start" })).toBeNull();
  });

  it("builds a streak, ends on the first wrong answer, reports once and keeps the best", async () => {
    const { onFinish } = await open(
      Streak,
      [1, 2, 3, 4, 5, 6].map((i) => sba(i)),
    );
    await start();
    for (let i = 0; i < 3; i++) {
      answer(true);
      expect(text("verdict")).toBe("Right!");
      next();
    }
    expect(text("streak")).toBe("3");
    answer(false);
    expect(text("verdict")).toMatch(/^Not quite\. The answer is: right/);
    expect(screen.getByText(/^Because/)).toBeTruthy();
    next();
    expect(text("headline")).toBe("New best!");
    expect(screen.getByText("Your streak: 3 in a row")).toBeTruthy();
    expect(onFinish).toHaveBeenCalledTimes(1);
    expect(onFinish.mock.calls[0]![0]).toMatchObject({
      gameId: "streak",
      score: 3,
      correct: 3,
      total: 4,
    });
    expect(JSON.parse(window.localStorage.getItem("learivo.brain.streak")!)).toEqual({
      score: 3,
      plays: 1,
    });
  });

  it("Play again starts a new run and does not lower the best", async () => {
    await open(
      Streak,
      [1, 2, 3, 4].map((i) => sba(i)),
    );
    await start();
    answer(true);
    next();
    answer(false);
    next();
    fireEvent.click(screen.getByRole("button", { name: "Play again" }));
    expect(text("streak")).toBe("0");
    expect(text("best")).toBe("1");
    answer(false);
    next();
    expect(JSON.parse(window.localStorage.getItem("learivo.brain.streak")!)).toEqual({
      score: 1,
      plays: 2,
    });
  });

  it("clearing the whole bank is a win", async () => {
    await open(
      Streak,
      [1, 2, 3].map((i) => sba(i)),
    );
    await start();
    for (let i = 0; i < 3; i++) {
      answer(true);
      next();
    }
    expect(screen.getByText("You answered all 3 questions in a row!")).toBeTruthy();
  });

  it("Back leaves the game", async () => {
    const { onExit } = await open(
      Streak,
      [1, 2, 3].map((i) => sba(i)),
    );
    fireEvent.click(await screen.findByRole("button", { name: /Brain Gym/ }));
    expect(onExit).toHaveBeenCalled();
  });
});

describe("Weak spot boss", () => {
  const bank = () => [1, 2, 3, 4, 5].map((i) => sba(i));

  it("needs enough questions", async () => {
    await open(Boss, [sba(1), sba(2)]);
    expect(await screen.findByText("Not enough to play yet")).toBeTruthy();
  });

  it("fights the whole bank when no topic is big enough", async () => {
    await open(Boss, [1, 2, 3].map((i) => sba(i, ["A", `t${i}`])).concat([sba(4, ["B", "z"])]));
    await start();
    fireEvent.click(await screen.findByRole("button", { name: /All your questions/ }));
    expect(text("hp")).toBe("10 of 10 health left");
  });

  it("lets the student pick a boss, then right answers hurt it and the fight can be won", async () => {
    const { onFinish } = await open(Boss, bank());
    await start();
    fireEvent.click(await screen.findByRole("button", { name: /Anatomy › Thorax/ }));
    expect(text("hp")).toBe("10 of 10 health left");
    answer(true);
    next();
    expect(text("hp")).toBe("9 of 10 health left");
    for (let i = 0; i < 20 && screen.queryByTestId("result") === null; i++) {
      answer(true);
      next();
    }
    expect(text("headline")).toBe("Boss defeated!");
    expect(onFinish).toHaveBeenCalledTimes(1);
    expect(onFinish.mock.calls[0]![0].gameId).toBe("boss");
  });

  it("three wrong answers lose the fight", async () => {
    await open(Boss, bank());
    await start();
    fireEvent.click(await screen.findByRole("button", { name: /Anatomy › Thorax/ }));
    for (let i = 0; i < 3; i++) {
      answer(false);
      next();
    }
    expect(text("headline")).toBe("Round over");
    expect(screen.getByText(/survived/)).toBeTruthy();
  });
});

describe("True or false blitz", () => {
  it("needs enough statements", async () => {
    await open(Blitz, [sba(1)]);
    expect(await screen.findByText("Not enough to play yet")).toBeTruthy();
  });

  it("asks statements with True and False and scores them", async () => {
    const { onFinish } = await open(
      Blitz,
      [1, 2, 3, 4].map((i) => sba(i)),
    );
    await start();
    expect(text("count")).toBe("1 / 8");
    const claim = screen.getByTestId("card");
    expect(claim.textContent).toMatch(/Answer: (right|wrong)/);
    expect(screen.getByRole("button", { name: "True" })).toBeTruthy();
    for (let i = 0; i < 8; i++) {
      const isTrue = /Answer: right/.test(screen.getByTestId("card").textContent ?? "");
      fireEvent.click(screen.getByRole("button", { name: isTrue ? "True" : "False" }));
      next();
    }
    expect(screen.getByText("8 of 8 right")).toBeTruthy();
    expect(onFinish.mock.calls[0]![0]).toMatchObject({
      gameId: "blitz",
      score: 8,
      correct: 8,
      total: 8,
    });
  });

  it("a wrong tap shows the right answer", async () => {
    await open(
      Blitz,
      [1, 2, 3, 4].map((i) => sba(i)),
    );
    await start();
    const isTrue = /Answer: right/.test(screen.getByTestId("card").textContent ?? "");
    fireEvent.click(screen.getByRole("button", { name: isTrue ? "False" : "True" }));
    expect(text("verdict")).toBe(`Not quite. The answer is: ${isTrue ? "True" : "False"}`);
  });
});

describe("Fill the gap", () => {
  it("needs enough gaps", async () => {
    await open(Gap, [fill(1, "heart")]);
    expect(await screen.findByText("Not enough to play yet")).toBeTruthy();
  });

  it("hides a word and the student picks it", async () => {
    const words = ["heart", "kidney", "liver", "spleen", "lung"];
    const { onFinish } = await open(
      Gap,
      words.map((w, i) => fill(i, w)),
    );
    await start();
    expect(text("count")).toBe("1 / 5");
    for (let i = 0; i < 5; i++) {
      const prompt = text("prompt")!;
      expect(prompt).toContain("_____");
      const idx = Number(/Sentence (\d)/.exec(prompt)![1]);
      fireEvent.click(screen.getByRole("button", { name: words[idx]! }));
      expect(text("verdict")).toBe("Right!");
      next();
    }
    expect(screen.getByText("5 of 5 right")).toBeTruthy();
    expect(onFinish).toHaveBeenCalledTimes(1);
    await waitFor(() => expect(window.localStorage.getItem("learivo.brain.gap")).toBeTruthy());
  });
});

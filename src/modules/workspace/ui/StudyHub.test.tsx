import { afterEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { ThemeProvider } from "../../../ui-kit/themes/ThemeProvider.tsx";
import { MemoryRepo } from "../../question-bank/data/memoryRepo.ts";
import { BankProvider } from "../../question-bank/ui/bank.tsx";
import { blankQuestion } from "../../question-bank/domain/model.ts";
import { MemoryWorkspace } from "../data/memoryWorkspace.ts";
import { WorkspaceProvider } from "./workspace.tsx";
import { FocusProvider } from "../../focus/ui/FocusProvider.tsx";
import { MemoryFocus } from "../../focus/data/memoryFocus.ts";
import StudyHub from "./StudyHub.tsx";

afterEach(() => {
  cleanup();
});

async function open(n = 2) {
  const bank = new MemoryRepo();
  if (n) {
    await bank.create(
      Array.from({ length: n }, (_, i) => ({
        ...blankQuestion("sba"),
        stem: `Q${i}`,
        answer: {
          options: [
            { text: "a", correct: true },
            { text: "b", correct: false },
          ],
        },
      })),
    );
  }
  const go = vi.fn();
  render(
    <ThemeProvider>
      <BankProvider repo={bank}>
        <WorkspaceProvider repo={new MemoryWorkspace()}>
          <FocusProvider userId="u" repo={new MemoryFocus()}>
            <StudyHub onNavigate={go} />
          </FocusProvider>
        </WorkspaceProvider>
      </BankProvider>
    </ThemeProvider>,
  );
  return go;
}

describe("Study hub", () => {
  it("has the main tools first, as big buttons, and shows the question count", async () => {
    await open(2);
    const main = screen.getByRole("region", { name: "Main tools" });
    const names = [...main.querySelectorAll("button")].map((b) => b.textContent);
    expect(names[0]).toMatch(/^Questions/);
    expect(names[1]).toMatch(/^Add questions/);
    expect(names[2]).toMatch(/^PDF reader/);
    expect(names[3]).toMatch(/^Focus timer/);
    await waitFor(() => expect(main.querySelector("button")!.textContent).toMatch(/2.*questions/));
  });

  it.each([
    ["Questions", "#/questions"],
    ["Add questions", "#/questions"],
    ["PDF reader", "#/pdf"],
    ["Focus timer", "#/focus"],
    ["Flashcards", "#/review"],
    ["Notes", "#/review"],
    ["Glossary", "#/review"],
    ["Subjects", "#/questions"],
    ["Make AI questions", "#/questions"],
    ["Import or export", "#/questions"],
    ["Mini games", "#/games"],
  ])("%s opens %s", async (name, route) => {
    const go = await open(0);
    fireEvent.click(screen.getByRole("button", { name: new RegExp(`^${name}`) }));
    expect(go).toHaveBeenCalledWith(route);
  });

  it("Add questions asks the Questions screen to open the Add hub", async () => {
    const seen: unknown[] = [];
    const { useIntent } = await import("../../../core/intents.ts");
    const { createElement } = await import("react");
    function Probe() {
      useIntent((i) => seen.push(i));
      return null;
    }
    const go = await open(0);
    render(createElement(Probe));
    fireEvent.click(screen.getByRole("button", { name: /^Add questions/ }));
    expect(go).toHaveBeenCalled();
    expect(seen).toContainEqual({ kind: "open", target: "hub" });
  });
});

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, fireEvent, render, screen, waitFor } from "@testing-library/react";
import { ThemeProvider } from "../../../ui-kit/themes/ThemeProvider.tsx";
import { PromptMaker } from "./PromptMaker.tsx";
import { removeKey, saveAi } from "../../ai/keys.ts";
import type { PoolAllowance } from "../../ai/pool.ts";

let allowance: PoolAllowance | null = null;
const refresh = vi.fn();
const confirmNotice = vi.fn(async () => null);
const askPool = vi.fn();

vi.mock("../../ai/usePool.ts", async (orig) => ({
  ...(await orig<typeof import("../../ai/usePool.ts")>()),
  usePoolAllowance: () => ({ allowance, refresh }),
  confirmNotice: () => confirmNotice(),
}));
vi.mock("../../ai/pool.ts", async (orig) => ({
  ...(await orig<typeof import("../../ai/pool.ts")>()),
  askPool: (...a: unknown[]) => askPool(...a),
}));

const make = (o: Partial<PoolAllowance>): PoolAllowance => ({
  pool_open: true,
  consented: true,
  notice_version: "x",
  timezone: "Asia/Dhaka",
  day: { requests_used: 1, requests_limit: 3, tokens_used: 0, tokens_limit: 100 },
  month: { requests_used: 1, requests_limit: 60, tokens_used: 0, tokens_limit: 100 },
  ...o,
});
const q = JSON.stringify([
  {
    stem: "Which nerve supplies the deltoid muscle?",
    type: "single_choice",
    options: [
      { text: "Axillary", correct: true },
      { text: "Radial", correct: false },
    ],
  },
]);
const show = (onGenerated = vi.fn()) =>
  render(
    <ThemeProvider>
      <PromptMaker mode="ai" onGenerated={onGenerated} />
    </ThemeProvider>,
  );

beforeEach(() => {
  localStorage.clear();
  allowance = null;
  askPool.mockReset();
  confirmNotice.mockClear();
});
afterEach(() => {
  cleanup();
  removeKey("openai");
});

describe("Generate with AI and the Learivo pool", () => {
  it("shows no choice and no Learivo AI while the pool is closed", () => {
    saveAi("openai", "sk-test", "");
    allowance = make({ pool_open: false });
    show();
    expect(screen.queryByText("Which AI?")).toBeNull();
    expect(screen.getByText(/Uses your/)).toBeTruthy();
  });

  it("with the pool open it still starts on the student's own key", () => {
    saveAi("openai", "sk-test", "");
    allowance = make({});
    show();
    expect(screen.getByText("Which AI?")).toBeTruthy();
    expect((screen.getByLabelText("My own AI key") as HTMLInputElement).checked).toBe(true);
    expect(screen.getByText(/Uses your/)).toBeTruthy();
  });

  it("asks for the adult and notice confirmation before the first Learivo AI request", async () => {
    allowance = make({ consented: false });
    show();
    fireEvent.click(screen.getByLabelText(/Learivo AI/));
    expect(screen.queryByRole("button", { name: /Generate questions/ })).toBeNull();
    const confirm = screen.getByRole("button", { name: "Confirm" }) as HTMLButtonElement;
    expect(confirm.disabled).toBe(true);
    fireEvent.click(screen.getByLabelText(/I am 18 or older/));
    fireEvent.click(confirm);
    await waitFor(() => expect(confirmNotice).toHaveBeenCalledTimes(1));
    expect(refresh).toHaveBeenCalled();
  });

  it("generates through the pool and shows the day's allowance", async () => {
    allowance = make({});
    const onGenerated = vi.fn();
    show(onGenerated);
    fireEvent.click(screen.getByLabelText(/Learivo AI/));
    expect(screen.getByText(/Used today: 1 of 3 requests/)).toBeTruthy();
    askPool.mockResolvedValue({ text: q, provider: "p", model: "m" });
    fireEvent.click(screen.getByRole("button", { name: /Generate questions/ }));
    await waitFor(() => expect(onGenerated).toHaveBeenCalled());
    expect(askPool.mock.calls[0]![0]).toBe("qgen.create");
  });

  it("a refusal never switches to the student's key by itself; a tap does", async () => {
    saveAi("openai", "sk-test", "");
    const f = vi.fn();
    vi.stubGlobal("fetch", f);
    allowance = make({});
    const { PoolError } = await import("../../ai/pool.ts");
    show();
    fireEvent.click(screen.getByLabelText(/Learivo AI/));
    askPool.mockRejectedValue(new PoolError("daily_limit", "You have used today's allowance."));
    fireEvent.click(screen.getByRole("button", { name: /Generate questions/ }));
    await screen.findByText("You have used today's allowance.");
    expect(f).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("button", { name: "Use my own AI key instead" }));
    expect((screen.getByLabelText("My own AI key") as HTMLInputElement).checked).toBe(true);
    expect(screen.getByText(/Uses your/)).toBeTruthy();
    vi.unstubAllGlobals();
  });
});

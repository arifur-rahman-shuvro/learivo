import type { ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { cleanup, fireEvent, render, waitFor } from "@testing-library/react";
import { AuthProvider, useAuth } from "../../../auth/AuthProvider.tsx";
import { fakeAuth } from "../../../testing/fakeAuth.ts";
import { ThemeProvider } from "../../../ui-kit/themes/ThemeProvider.tsx";
import { MemoryRepo } from "../data/memoryRepo.ts";
import { blankQuestion } from "../domain/model.ts";
import { BankProvider } from "./bank.tsx";
import { QuestionEditor } from "./QuestionEditor.tsx";

const LEGACY = "learivo:draft:new-question";

/** The app opens the editor only once someone is signed in; so does the test. */
function SignedIn({ children }: { children: ReactNode }) {
  return useAuth().status === "signed-in" ? <>{children}</> : null;
}

function open(userId: string) {
  return render(
    <ThemeProvider>
      <AuthProvider client={fakeAuth({ id: userId, email: `${userId}@x.test`, hasPassword: true })}>
        <SignedIn>
          <BankProvider repo={new MemoryRepo()}>
            <QuestionEditor id={null} onClose={() => undefined} onManage={() => undefined} />
          </BankProvider>
        </SignedIn>
      </AuthProvider>
    </ThemeProvider>,
  );
}

async function stemBox() {
  return (await waitFor(() => {
    const el = document.getElementById("q-stem");
    if (!el) throw new Error("no stem box yet");
    return el;
  })) as HTMLTextAreaElement;
}

const stored = (key: string) => window.localStorage.getItem(key);

describe("unsaved question draft", () => {
  beforeEach(() => window.localStorage.clear());
  afterEach(cleanup);

  it("is kept under the signed-in person's own key", async () => {
    open("ann");
    const box = await stemBox();
    fireEvent.change(box, { target: { value: "Which nerve supplies the diaphragm?" } });
    expect(stored(`${LEGACY}:ann`)).toContain("diaphragm");
    expect(stored(`${LEGACY}:bob`)).toBeNull();
  });

  it("is not shown to the next person on the same device", async () => {
    window.localStorage.setItem(
      `${LEGACY}:ann`,
      JSON.stringify({ ...blankQuestion("true_false"), stem: "Ann's private draft question" }),
    );
    open("bob");
    const box = await stemBox();
    expect(box.value).toBe("");
  });

  it("hands a draft saved by an older version to the first person who opens it, once", async () => {
    window.localStorage.setItem(
      LEGACY,
      JSON.stringify({ ...blankQuestion("true_false"), stem: "Draft from the old version" }),
    );
    open("ann");
    const box = await stemBox();
    expect(box.value).toBe("Draft from the old version");
    expect(stored(LEGACY)).toBeNull();
    expect(stored(`${LEGACY}:ann`)).toContain("old version");
  });
});

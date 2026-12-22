import { useCallback, useEffect, useState } from "react";
import { supabase } from "../../core/supabase.ts";
import { loadAllowance, type PoolAllowance } from "./pool.ts";

const SOURCE_STORE = "learivo.ai.source";
export type AiChoice = "own" | "pool";

/** The student's last choice. Never changed by the app: only by a tap. */
export function readChoice(): AiChoice {
  try {
    return window.localStorage.getItem(SOURCE_STORE) === "pool" ? "pool" : "own";
  } catch {
    return "own";
  }
}
export function saveChoice(c: AiChoice) {
  try {
    window.localStorage.setItem(SOURCE_STORE, c);
  } catch {
    /* ignore */
  }
}

/** The pool allowance, or null while loading, signed out, or when the server cannot be reached. */
export function usePoolAllowance(): { allowance: PoolAllowance | null; refresh: () => void } {
  const [allowance, setAllowance] = useState<PoolAllowance | null>(null);
  const refresh = useCallback(() => {
    void loadAllowance()
      .then(setAllowance)
      .catch(() => setAllowance(null));
  }, []);
  useEffect(refresh, [refresh]);
  return { allowance, refresh };
}

/** Records that the student is 18 or older and has read the notice. Returns an error message or null. */
export async function confirmNotice(): Promise<string | null> {
  const { error } = await supabase.rpc("confirm_ai_notice");
  return error ? "Could not save your confirmation. Try again." : null;
}

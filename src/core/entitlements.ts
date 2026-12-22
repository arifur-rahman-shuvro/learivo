import { useEffect, useState } from "react";
import { supabase } from "./supabase.ts";

/** What the signed-in student's plan grants, from the database function `my_entitlements`. */
export interface Entitlements {
  plan: { code: string; name: string } | null;
  status: string;
  period_end: string | null;
  cancel_at_period_end: boolean;
  source: string | null;
  entitlements: Record<string, number | boolean>;
}

/** True when the plan grants a yes/no feature. Unknown keys and a missing plan are false. */
export function can(e: Entitlements | null, key: string): boolean {
  return !!e && e.entitlements[key] === true;
}

/** A numeric allowance, or 0 when unknown. */
export function limitOf(e: Entitlements | null, key: string): number {
  const v = e?.entitlements[key];
  return typeof v === "number" && Number.isFinite(v) ? v : 0;
}

export async function loadEntitlements(): Promise<Entitlements | null> {
  const { data, error } = await supabase.rpc("my_entitlements");
  if (error || !data || typeof data !== "object") return null;
  return data as Entitlements;
}

/** The plan, or null while loading, signed out, offline, or when the server does not have plans yet. */
export function useEntitlements(): Entitlements | null {
  const [value, setValue] = useState<Entitlements | null>(null);
  useEffect(() => {
    let live = true;
    void loadEntitlements()
      .then((e) => live && setValue(e))
      .catch(() => live && setValue(null));
    return () => {
      live = false;
    };
  }, []);
  return value;
}

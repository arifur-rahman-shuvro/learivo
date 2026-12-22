import { useEffect, useState } from "react";
import { supabase } from "../../core/supabase.ts";

export type AdminRole = "owner" | "admin" | "support";

/** The caller's admin role, or null for everyone else (and while loading or when the server has no admin functions). */
export function useAdminRole(): AdminRole | null {
  const [role, setRole] = useState<AdminRole | null>(null);
  useEffect(() => {
    let live = true;
    void Promise.resolve(supabase.rpc("am_i_admin"))
      .then(({ data, error }) => {
        if (live && !error && (data === "owner" || data === "admin" || data === "support"))
          setRole(data);
      })
      .catch(() => undefined);
    return () => {
      live = false;
    };
  }, []);
  return role;
}

/** What an administrator may do, by role (the database enforces the same rules; this only hides buttons). */
export const can = {
  decide: (r: AdminRole) => r === "owner",
  openPool: (r: AdminRole) => r === "owner",
  editPlan: (r: AdminRole) => r === "owner",
  editTerms: (r: AdminRole) => r === "owner" || r === "admin",
  pilot: (r: AdminRole) => r === "owner" || r === "admin",
  stop: () => true,
};

/** A plain-words message for a database error. */
export function friendly(message: string, code?: string): string {
  if (code === "42501" || /not allowed/i.test(message))
    return "Your role is not allowed to do this.";
  if (code === "23514" || /eligibility_policy/.test(message))
    return "The provider's recorded terms do not allow this. Check commercial use, training and human review.";
  if (code === "22023") return message;
  if (/not signed in/i.test(message)) return "Sign in again.";
  return "That did not work. Try again.";
}

/** Runs one admin function. Returns null on success, or a message to show. */
export async function run(fn: string, args: Record<string, unknown>): Promise<string | null> {
  const { error } = await supabase.rpc(fn, args);
  return error ? friendly(error.message, error.code) : null;
}

export interface AiStatus {
  pool_enabled: boolean;
  emergency_stop: boolean;
  free_only: boolean;
  providers: {
    code: string;
    enabled: boolean;
    eligible: boolean;
    commercial_ok: boolean;
    human_review: boolean;
    trains_on_data: boolean;
    terms_verified_at: string | null;
    terms_url: string | null;
  }[];
  models: {
    provider: string;
    model: string;
    enabled: boolean;
    health: string;
    paused_until: string | null;
    rpm: number | null;
    rpd: number | null;
    tpm: number | null;
    tpd: number | null;
  }[];
  requests_today: number;
  failed_today: number;
}

export interface AuditRow {
  id: number;
  at: string;
  action: string;
  target: string;
  actor_role: string | null;
}

export async function loadStatus(): Promise<AiStatus | null> {
  const { data, error } = await supabase.rpc("admin_ai_status");
  return error || !data ? null : (data as AiStatus);
}
export async function loadAudit(): Promise<AuditRow[]> {
  const { data, error } = await supabase.rpc("admin_audit_recent", { p_limit: 30 });
  return error || !Array.isArray(data) ? [] : (data as AuditRow[]);
}
export async function findStudent(email: string): Promise<string | null> {
  const { data, error } = await supabase.rpc("admin_student_by_email", { p_email: email });
  return error || typeof data !== "string" ? null : data;
}

/** Number fields: blank means "not set" (null); anything else must be a whole number of 0 or more. */
export function wholeOrNull(v: string): number | null | "bad" {
  const t = v.trim();
  if (t === "") return null;
  return /^\d{1,9}$/.test(t) ? Number(t) : "bad";
}

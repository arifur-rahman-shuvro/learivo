import { useCallback, useEffect, useState, type ReactNode } from "react";
import {
  can,
  findStudent,
  loadAudit,
  loadStatus,
  run,
  wholeOrNull,
  type AdminRole,
  type AiStatus,
  type AuditRow,
} from "./adminApi.ts";

const card = "lv-card flex flex-col gap-3 p-4";
const input = "lv-input w-full";
const btn = "lv-btn lv-btn-secondary lv-btn-sm";

function Field({ label, children }: { label: string; children: ReactNode }) {
  return (
    <label className="flex flex-col gap-1 text-sm">
      <span className="font-medium">{label}</span>
      {children}
    </label>
  );
}

/** One risky action: the first tap asks, the second tap does it. */
function Confirm({
  label,
  onConfirm,
  danger,
}: {
  label: string;
  onConfirm: () => void;
  danger?: boolean;
}) {
  const [asking, setAsking] = useState(false);
  return asking ? (
    <span className="flex items-center gap-2">
      <button
        type="button"
        className={`lv-btn lv-btn-sm ${danger ? "lv-btn-danger" : "lv-btn-primary"}`}
        onClick={() => {
          setAsking(false);
          onConfirm();
        }}
      >
        Yes, {label.toLowerCase()}
      </button>
      <button type="button" className={btn} onClick={() => setAsking(false)}>
        Cancel
      </button>
    </span>
  ) : (
    <button type="button" className={btn} onClick={() => setAsking(true)}>
      {label}
    </button>
  );
}

export function AdminPanel({ role }: { role: AdminRole }) {
  const [status, setStatus] = useState<AiStatus | null>(null);
  const [audit, setAudit] = useState<AuditRow[]>([]);
  const [msg, setMsg] = useState<{ ok: boolean; text: string } | null>(null);

  const refresh = useCallback(() => {
    void loadStatus().then(setStatus);
    void loadAudit().then(setAudit);
  }, []);
  useEffect(refresh, [refresh]);

  async function act(fn: string, args: Record<string, unknown>, done: string) {
    const err = await run(fn, args);
    setMsg(err ? { ok: false, text: err } : { ok: true, text: done });
    if (!err) refresh();
  }

  // Provider terms form
  const [prov, setProv] = useState("groq");
  const [commercial, setCommercial] = useState(false);
  const [human, setHuman] = useState(false);
  const [trains, setTrains] = useState(false);
  const [retention, setRetention] = useState("30");
  const [termsUrl, setTermsUrl] = useState("");
  const [note, setNote] = useState("");

  // Model form
  const [mProv, setMProv] = useState("groq");
  const [mName, setMName] = useState("");
  const [tasks, setTasks] = useState<string[]>(["generate", "plan"]);
  const [lim, setLim] = useState({ rpm: "", rpd: "", tpm: "", tpd: "", prio: "10", ctx: "" });
  const [mUrl, setMUrl] = useState("");
  const [mOn, setMOn] = useState(false);

  // Pilot and plan
  const [email, setEmail] = useState("");
  const [perDay, setPerDay] = useState("5");
  const [days, setDays] = useState("14");
  const [freeDaily, setFreeDaily] = useState("0");

  const nums = (k: keyof typeof lim) => wholeOrNull(lim[k]);

  async function saveModel() {
    const v = [nums("rpm"), nums("rpd"), nums("tpm"), nums("tpd"), nums("prio"), nums("ctx")];
    if (v.includes("bad")) return setMsg({ ok: false, text: "Limits must be whole numbers." });
    await act(
      "admin_model_set",
      {
        p_provider: mProv,
        p_model: mName.trim(),
        p_tasks: tasks,
        p_enabled: mOn,
        p_rpm: v[0],
        p_rpd: v[1],
        p_tpm: v[2],
        p_tpd: v[3],
        p_priority: v[4] ?? 100,
        p_price_class: "free",
        p_source_url: mUrl.trim(),
        p_context_tokens: v[5],
      },
      "Model saved.",
    );
  }

  async function grantPilot() {
    const id = await findStudent(email);
    if (!id) return setMsg({ ok: false, text: "No student has that email." });
    await act(
      "admin_pilot_grant",
      { p_user: id, p_daily_requests: Number(perDay), p_days: Number(days) },
      "Pilot allowance saved.",
    );
  }
  async function revokePilot() {
    const id = await findStudent(email);
    if (!id) return setMsg({ ok: false, text: "No student has that email." });
    await act("admin_pilot_revoke", { p_user: id }, "Pilot allowance removed.");
  }

  const provCodes = status?.providers.map((p) => p.code) ?? ["groq"];
  const toggle = (t: string) =>
    setTasks((c) => (c.includes(t) ? c.filter((x) => x !== t) : [...c, t]));

  return (
    <div className="flex flex-col gap-4">
      <p className="m-0 text-sm text-muted">
        Signed in as {role}. Every change here is written to the audit log below. Nothing here can
        read a student's questions, notes or answers.
      </p>
      {msg && (
        <p role="status" className={`m-0 text-sm ${msg.ok ? "" : "text-danger"}`}>
          {msg.text}
        </p>
      )}

      <section className={card} aria-labelledby="adm-status">
        <h2 id="adm-status" className="m-0 text-base font-semibold">
          Learivo AI status
        </h2>
        {!status ? (
          <p className="m-0 text-sm text-muted">Loading, or this server has no admin tools yet.</p>
        ) : (
          <>
            <p className="m-0 text-sm">
              Pool: <b>{status.pool_enabled ? "open" : "closed"}</b>. Emergency stop:{" "}
              <b>{status.emergency_stop ? "ON" : "off"}</b>. Today: {status.requests_today}{" "}
              requests, {status.failed_today} not answered.
            </p>
            <ul className="m-0 flex list-none flex-col gap-1 p-0 text-sm">
              {status.providers.map((p) => (
                <li key={p.code}>
                  <b>{p.code}</b>: {p.eligible ? "eligible" : "not eligible"},{" "}
                  {p.enabled ? "enabled" : "off"}
                  {p.terms_verified_at
                    ? `, terms checked ${p.terms_verified_at}`
                    : ", terms not recorded"}
                </li>
              ))}
              {status.models.map((m) => (
                <li key={`${m.provider}/${m.model}`} className="text-muted">
                  {m.provider}/{m.model}: {m.enabled ? "on" : "off"}, {m.health}
                  {m.paused_until ? ", resting" : ""}
                </li>
              ))}
            </ul>
          </>
        )}
        <div className="flex flex-wrap gap-2">
          {can.stop() && status && (
            <Confirm
              label={status.emergency_stop ? "Release emergency stop" : "Emergency stop"}
              danger={!status.emergency_stop}
              onConfirm={() =>
                void act(
                  "admin_emergency_stop",
                  { p_on: !status.emergency_stop },
                  status.emergency_stop ? "Stop released." : "Everything is stopped.",
                )
              }
            />
          )}
          {can.openPool(role) && status && (
            <Confirm
              label={status.pool_enabled ? "Close the pool" : "Open the pool"}
              onConfirm={() =>
                void act(
                  "admin_pool_set",
                  { p_open: !status.pool_enabled },
                  status.pool_enabled ? "Pool closed." : "Pool opened.",
                )
              }
            />
          )}
          <button type="button" className={btn} onClick={refresh}>
            Refresh
          </button>
        </div>
      </section>

      {can.editTerms(role) && (
        <section className={card} aria-labelledby="adm-terms">
          <h2 id="adm-terms" className="m-0 text-base font-semibold">
            Provider terms
          </h2>
          <p className="m-0 text-sm text-muted">
            Record what the provider's written terms say. Saving removes eligibility until the owner
            decides again.
          </p>
          <Field label="Provider">
            <select className={input} value={prov} onChange={(e) => setProv(e.target.value)}>
              {provCodes.map((c) => (
                <option key={c}>{c}</option>
              ))}
            </select>
          </Field>
          <label className="flex items-center gap-2 text-sm">
            <input
              type="checkbox"
              checked={commercial}
              onChange={(e) => setCommercial(e.target.checked)}
            />
            Commercial use is allowed
          </label>
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={human} onChange={(e) => setHuman(e.target.checked)} />
            People may read the requests
          </label>
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={trains} onChange={(e) => setTrains(e.target.checked)} />
            Requests are used for training
          </label>
          <Field label="Days the provider keeps requests">
            <input
              className={input}
              inputMode="numeric"
              value={retention}
              onChange={(e) => setRetention(e.target.value)}
            />
          </Field>
          <Field label="Link to the terms (https)">
            <input
              className={input}
              value={termsUrl}
              onChange={(e) => setTermsUrl(e.target.value)}
            />
          </Field>
          <Field label="Note (for example: confirmed by email on 22 Dec)">
            <input className={input} value={note} onChange={(e) => setNote(e.target.value)} />
          </Field>
          <div className="flex flex-wrap gap-2">
            <button
              type="button"
              className={btn}
              onClick={() => {
                const r = wholeOrNull(retention);
                if (r === "bad") return setMsg({ ok: false, text: "Days must be a whole number." });
                void act(
                  "admin_provider_terms",
                  {
                    p_code: prov,
                    p_commercial_ok: commercial,
                    p_human_review: human,
                    p_trains_on_data: trains,
                    p_retention_days: r,
                    p_terms_url: termsUrl.trim(),
                    p_note: note,
                  },
                  "Terms saved. The provider is not eligible until the owner decides.",
                );
              }}
            >
              Save terms
            </button>
            {can.decide(role) && (
              <>
                <Confirm
                  label="Make eligible and enable"
                  onConfirm={() =>
                    void act(
                      "admin_provider_decide",
                      { p_code: prov, p_eligible: true, p_enabled: true },
                      "Provider is eligible and enabled.",
                    )
                  }
                />
                <Confirm
                  label="Disable provider"
                  danger
                  onConfirm={() =>
                    void act(
                      "admin_provider_decide",
                      { p_code: prov, p_eligible: false, p_enabled: false },
                      "Provider disabled.",
                    )
                  }
                />
              </>
            )}
          </div>
        </section>
      )}

      {can.editTerms(role) && (
        <section className={card} aria-labelledby="adm-model">
          <h2 id="adm-model" className="m-0 text-base font-semibold">
            Model and limits
          </h2>
          <p className="m-0 text-sm text-muted">
            Copy the limits from the provider's own page. A model needs all four limits and a source
            link before it can be on.
          </p>
          <Field label="Provider">
            <select className={input} value={mProv} onChange={(e) => setMProv(e.target.value)}>
              {provCodes.map((c) => (
                <option key={c}>{c}</option>
              ))}
            </select>
          </Field>
          <Field label="Model name">
            <input className={input} value={mName} onChange={(e) => setMName(e.target.value)} />
          </Field>
          <div className="flex gap-4 text-sm">
            {["generate", "plan"].map((t) => (
              <label key={t} className="flex items-center gap-2">
                <input type="checkbox" checked={tasks.includes(t)} onChange={() => toggle(t)} />
                {t}
              </label>
            ))}
          </div>
          {(
            [
              ["rpm", "Requests per minute"],
              ["rpd", "Requests per day"],
              ["tpm", "Tokens per minute"],
              ["tpd", "Tokens per day"],
              ["prio", "Priority (lower goes first)"],
              ["ctx", "Context size in tokens"],
            ] as const
          ).map(([k, l]) => (
            <Field key={k} label={l}>
              <input
                className={input}
                inputMode="numeric"
                value={lim[k]}
                onChange={(e) => setLim({ ...lim, [k]: e.target.value })}
              />
            </Field>
          ))}
          <Field label="Link to the limits page (https)">
            <input className={input} value={mUrl} onChange={(e) => setMUrl(e.target.value)} />
          </Field>
          <label className="flex items-center gap-2 text-sm">
            <input type="checkbox" checked={mOn} onChange={(e) => setMOn(e.target.checked)} />
            Turn this model on
          </label>
          <div>
            <button type="button" className={btn} onClick={() => void saveModel()}>
              Save model
            </button>
          </div>
        </section>
      )}

      {can.pilot(role) && (
        <section className={card} aria-labelledby="adm-pilot">
          <h2 id="adm-pilot" className="m-0 text-base font-semibold">
            Pilot students
          </h2>
          <Field label="Student email (exact)">
            <input
              className={input}
              type="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
            />
          </Field>
          <Field label="Requests per day (1 to 50)">
            <input
              className={input}
              inputMode="numeric"
              value={perDay}
              onChange={(e) => setPerDay(e.target.value)}
            />
          </Field>
          <Field label="For how many days (1 to 90)">
            <input
              className={input}
              inputMode="numeric"
              value={days}
              onChange={(e) => setDays(e.target.value)}
            />
          </Field>
          <div className="flex flex-wrap gap-2">
            <button type="button" className={btn} onClick={() => void grantPilot()}>
              Give allowance
            </button>
            <button type="button" className={btn} onClick={() => void revokePilot()}>
              Remove allowance
            </button>
          </div>
        </section>
      )}

      {can.editPlan(role) && (
        <section className={card} aria-labelledby="adm-plan">
          <h2 id="adm-plan" className="m-0 text-base font-semibold">
            Free plan allowance
          </h2>
          <p className="m-0 text-sm text-muted">
            Learivo AI requests per day for every student on the free plan. 0 keeps the pool
            pilot-only.
          </p>
          <Field label="Requests per day">
            <input
              className={input}
              inputMode="numeric"
              value={freeDaily}
              onChange={(e) => setFreeDaily(e.target.value)}
            />
          </Field>
          <div>
            <Confirm
              label="Save allowance"
              onConfirm={() => {
                const n = wholeOrNull(freeDaily);
                if (n === "bad" || n === null)
                  return setMsg({ ok: false, text: "Enter a whole number." });
                void act(
                  "admin_plan_allowance",
                  { p_plan: "free", p_key: "ai.pool_daily_requests", p_value: n },
                  "Allowance saved.",
                );
              }}
            />
          </div>
        </section>
      )}

      <section className={card} aria-labelledby="adm-audit">
        <h2 id="adm-audit" className="m-0 text-base font-semibold">
          Recent changes
        </h2>
        {audit.length === 0 ? (
          <p className="m-0 text-sm text-muted">Nothing yet.</p>
        ) : (
          <ul className="m-0 flex list-none flex-col gap-1 p-0 text-sm">
            {audit.map((a) => (
              <li key={a.id}>
                <span className="text-muted">{new Date(a.at).toLocaleString()}</span> {a.action}
                {a.target
                  ? ` (${a.target.length > 24 ? a.target.slice(0, 8) + "…" : a.target})`
                  : ""}
                {a.actor_role ? `, by ${a.actor_role}` : ""}
              </li>
            ))}
          </ul>
        )}
      </section>
    </div>
  );
}

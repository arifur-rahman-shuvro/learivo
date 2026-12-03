// Two devices, one account, the real STAGING project: device A saves a question, device B must see it,
// B edits it, A must see the edit, A deletes it, B must see it gone. The test account is created for
// the run and deleted at the end. Never point this at production (the URL is checked).
import { createClient } from "@supabase/supabase-js";

const STAGING = "jnksqmxftjvxueharyhm";
const url = process.env.SUPABASE_URL ?? `https://${STAGING}.supabase.co`;
const key = process.env.SUPABASE_KEY;
if (!url.includes(STAGING)) throw new Error("Refusing: this is not the staging project.");
if (!key) throw new Error("SUPABASE_KEY (the public publishable key of staging) is not set.");

const device = () =>
  createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
const email = `sync-${Date.now()}-${Math.floor(Math.random() * 1e6)}@mailinator.com`;
const password = `Sync-${Math.random().toString(36).slice(2)}-Aa1!`;
const a = device();
const b = device();
const must = (r, what) => {
  if (r.error) throw new Error(`${what}: ${r.error.message}`);
  return r.data;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
/** Retries a check for a few seconds; a second device may need a moment. */
async function eventually(what, fn) {
  for (let i = 0; i < 10; i++) {
    if (await fn()) return;
    await sleep(500);
  }
  throw new Error(`Device B never saw: ${what}`);
}

let user = null;
try {
  const up = await a.auth.signUp({ email, password });
  must(up, "sign up");
  if (!up.data.session) {
    throw new Error(
      "Sign-up gave no session: staging asks for email confirmation, so a test account cannot be made. Turn confirmation off on staging only.",
    );
  }
  user = up.data.user;
  must(await b.auth.signInWithPassword({ email, password }), "device B sign in");

  const row = must(
    await a
      .from("questions")
      .insert({
        user_id: user.id,
        qtype: "short_answer",
        stem: "Sync check: which organ pumps blood?",
        answer_spec: { accepted: ["heart"] },
      })
      .select("id,version")
      .single(),
    "device A save",
  );
  const stemOnB = async () =>
    (await b.from("questions").select("stem").eq("id", row.id).maybeSingle()).data?.stem;
  await eventually("the new question", async () => (await stemOnB())?.startsWith("Sync check"));

  must(
    await b.from("questions").update({ stem: "Sync check: edited on B" }).eq("id", row.id),
    "device B edit",
  );
  await eventually("A seeing B's edit", async () => {
    const r = await a.from("questions").select("stem").eq("id", row.id).maybeSingle();
    return r.data?.stem === "Sync check: edited on B";
  });

  // A second device must not be able to read another account's data.
  const other = device();
  const out = await other.from("questions").select("id").eq("id", row.id);
  if ((out.data ?? []).length !== 0) throw new Error("A signed-out device could read a question.");

  must(await a.from("questions").delete().eq("id", row.id), "device A delete");
  await eventually("the delete", async () => (await stemOnB()) === undefined);
  console.log("Two-device sync passed on staging: save, edit, delete and privacy all agree.");
} finally {
  if (user) {
    const gone = await a.rpc("delete_my_account");
    if (gone.error)
      console.error(
        `Cleanup failed (delete the test account ${email} on staging): ${gone.error.message}`,
      );
  }
}

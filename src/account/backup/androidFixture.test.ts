import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { checkIntegrity, parseBackup } from "./backupData.ts";
import { isSealed, unseal } from "./seal.ts";

// The Android app reads these same files (mobile/test/fixtures), so they must stay valid for the web.
const read = (n: string) => readFileSync(`mobile/test/fixtures/${n}`, "utf8");

describe("backup files shared with the Android app", () => {
  it("the plain file passes the web's own integrity check and parses", async () => {
    const text = read("backup_v3.json");
    expect((await checkIntegrity(text)).kind).toBe("ok");
    const p = parseBackup(text);
    expect(p.ok).toBe(true);
    if (p.ok) {
      expect(p.backup.attempts).toHaveLength(1);
      expect(p.backup.cards).toHaveLength(1);
      expect(p.backup.dailyGoal).toBe(25);
    }
  });

  it("the protected file opens with its passphrase and holds the same data", async () => {
    const sealed = read("backup_v3_sealed.json");
    expect(isSealed(sealed)).toBe(true);
    const plain = await unseal(sealed, "correct horse battery");
    expect(JSON.parse(plain)).toEqual(JSON.parse(read("backup_v3.json")));
    await expect(unseal(sealed, "wrong passphrase")).rejects.toThrow();
  });
});

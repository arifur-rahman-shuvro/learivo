import { useState, type ReactNode } from "react";
import { Button, Dialog } from "../ui-kit/index.ts";
import { useAuth } from "../auth/AuthProvider.tsx";
import { useClearDeviceData } from "./clearDeviceData.ts";
import { saveTextFile } from "../core/saveFile.ts";
import { useOfflineControls } from "../platform/offline/OfflineProvider.tsx";
import { UnsentChangesError } from "../platform/offline/pack.ts";

/**
 * Signing out, shared by the account menu and the Settings screen. If changes made offline have
 * not reached the account yet, `dialog` asks first. Render `dialog` once wherever this is used.
 */
export function useSignOut(): { signOut: () => void; leaving: boolean; dialog: ReactNode } {
  const { client } = useAuth();
  const clearDevice = useClearDeviceData();
  const offline = useOfflineControls();
  const [unsent, setUnsent] = useState<string[] | null>(null);
  const [exportNote, setExportNote] = useState<string | null>(null);
  const [leaving, setLeaving] = useState(false);

  async function run(discardUnsent = false) {
    setLeaving(true);
    try {
      await clearDevice({ discardUnsent });
    } catch (e) {
      if (!(e instanceof UnsentChangesError)) throw e;
      // Changes made offline have not reached the account. Let the student decide.
      setLeaving(false);
      setExportNote(null);
      setUnsent(e.summaries);
      return;
    }
    await client.signOut();
  }

  async function keepUnsent() {
    const text = await offline?.pack.exportPending();
    if (!text) return;
    saveTextFile(`learivo-unsent-${new Date().toISOString().slice(0, 10)}.json`, text);
    setExportNote("Saved. Import this file later from Add questions to get them back.");
  }

  const dialog = (
    <Dialog
      open={unsent !== null}
      variant="modal"
      title="Changes not sent yet"
      onClose={() => setUnsent(null)}
      footer={
        <>
          <Button variant="secondary" onClick={() => setUnsent(null)}>
            Stay signed in
          </Button>
          <Button
            variant="danger"
            onClick={() => {
              setUnsent(null);
              void run(true);
            }}
          >
            Sign out and discard
          </Button>
        </>
      }
    >
      <div className="flex flex-col gap-3 text-sm">
        <p className="m-0">
          You made {unsent?.length ?? 0} change{unsent?.length === 1 ? "" : "s"} without a
          connection and they have not reached your account. Signing out now would lose them.
          Connect to the internet and stay signed in to send them, or save them as a file first.
        </p>
        <ul className="m-0 pl-5">
          {(unsent ?? []).slice(0, 8).map((u, i) => (
            <li key={i}>{u}</li>
          ))}
        </ul>
        {(unsent?.length ?? 0) > 8 && <p className="m-0 text-muted">and more.</p>}
        <div>
          <Button size="sm" variant="secondary" onClick={() => void keepUnsent()}>
            Save changes as a file
          </Button>
        </div>
        {exportNote && (
          <p role="status" className="m-0 font-medium">
            {exportNote}
          </p>
        )}
      </div>
    </Dialog>
  );

  return { signOut: () => void run(), leaving, dialog };
}

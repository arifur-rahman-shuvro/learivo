import { useState, type ReactNode } from "react";
import { Avatar, ThemeSwitcher } from "../ui-kit/index.ts";
import { BackIcon, ChevronIcon } from "../ui-kit/icons/icons.tsx";
import { useAuth } from "../auth/AuthProvider.tsx";
import { avatarColor, initials } from "../modules/profile/domain/profile.ts";
import { useSharedProfile } from "../modules/profile/ui/ProfileContext.tsx";
import { MemoryProfile } from "../modules/profile/data/memoryProfile.ts";
import { useProfile } from "../modules/profile/ui/useProfile.ts";
import { NotificationsPanel } from "../modules/notifications/ui/NotificationsPanel.tsx";
import { useEntitlements } from "../core/entitlements.ts";
import { usePoolAllowance } from "../modules/ai/usePool.ts";
import { openAiConnection } from "../core/dialogs/ai.ts";
import { openBackup } from "../core/dialogs/backup.ts";
import { openGuide } from "../core/dialogs/guide.ts";
import { autoFlashcardsOn, setAutoFlashcards } from "../core/autoCards.ts";
import { SUPPORT_EMAIL, supportMailto } from "../core/support.ts";
import { useDataRepo } from "../platform/offline/OfflineProvider.tsx";
import { AdminPanel } from "./admin/AdminPanel.tsx";
import { useAdminRole } from "./admin/adminApi.ts";
import { PlanSection } from "./sections/PlanSection.tsx";
import { DetailsSection } from "./sections/DetailsSection.tsx";
import { EmailSection } from "./sections/EmailSection.tsx";
import { PasswordSection } from "./sections/PasswordSection.tsx";
import { DeleteSection } from "./sections/DeleteSection.tsx";
import { useSignOut } from "./useSignOut.tsx";
import DataDialog from "./DataDialog.tsx";

const ROOT = "#/settings";
const PAGES = ["profile", "password", "appearance", "study", "notifications", "admin"] as const;
type Page = (typeof PAGES)[number];

const TITLES: Record<Page, string> = {
  profile: "Profile and email",
  password: "Password and account",
  appearance: "Appearance",
  study: "Revision",
  notifications: "Notifications",
  admin: "Admin",
};

/** Which sub-page the address points to: "#/settings/password" is "password". */
export function pageFromHash(hash: string): Page | null {
  const name = hash.startsWith(`${ROOT}/`) ? hash.slice(ROOT.length + 1) : "";
  return (PAGES as readonly string[]).includes(name) ? (name as Page) : null;
}

function Row({
  title,
  hint,
  onClick,
  href,
  danger,
  external,
}: {
  title: string;
  hint?: string;
  onClick?: () => void;
  href?: string;
  danger?: boolean;
  /** A row that opens a dialog or another app, not another settings page. */
  external?: boolean;
}) {
  const body = (
    <>
      <span className="min-w-0 flex-1">
        <span className={`block font-semibold ${danger ? "text-danger" : ""}`}>{title}</span>
        {hint && <span className="block text-sm text-muted">{hint}</span>}
      </span>
      {!external || href ? <ChevronIcon size={18} className="shrink-0 text-muted" /> : null}
    </>
  );
  const cls =
    "flex w-full items-center gap-3 px-4 py-3 text-left hover:bg-surface-2 focus-visible:bg-surface-2";
  return href ? (
    <a className={cls} href={href}>
      {body}
    </a>
  ) : (
    <button type="button" className={cls} onClick={onClick}>
      {body}
    </button>
  );
}

function Group({ title, children }: { title: string; children: ReactNode }) {
  const id = `g-${title.replace(/\W+/g, "-").toLowerCase()}`;
  return (
    <section aria-labelledby={id} className="flex flex-col gap-2">
      <h2 id={id} className="m-0 px-1 text-sm font-semibold text-muted">
        {title}
      </h2>
      <div className="lv-card divide-y divide-line overflow-hidden p-0">{children}</div>
    </section>
  );
}

function SubPage({ page, onNavigate }: { page: Page; onNavigate: (r: string) => void }) {
  const { user } = useAuth();
  const shared = useSharedProfile();
  const own = useProfile(new MemoryProfile(), { skip: shared !== null });
  const { profile, save } = shared ?? own;
  const [autoCards, setAutoCards] = useState(autoFlashcardsOn);
  const adminRole = useAdminRole();
  const card = "lv-card flex flex-col gap-4 p-4 sm:p-5";
  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center gap-2">
        <button
          type="button"
          className="lv-btn lv-btn-secondary lv-btn-sm"
          onClick={() => onNavigate(ROOT)}
        >
          <BackIcon size={18} />
          Settings
        </button>
      </div>
      <h1 id="module-title" className="m-0 text-2xl font-bold">
        {TITLES[page]}
      </h1>
      {page === "profile" && (
        <>
          <div className={card}>
            <DetailsSection email={user?.email ?? ""} profile={profile} onSave={save} />
          </div>
          <div className={card}>
            <EmailSection />
          </div>
        </>
      )}
      {page === "password" && (
        <>
          <div className={card}>
            <PasswordSection />
          </div>
          <div className={card}>
            <DeleteSection />
          </div>
        </>
      )}
      {page === "appearance" && <ThemeSwitcher variant="gallery" />}
      {page === "study" && (
        <div className={card}>
          <label className="flex items-start gap-3 text-sm">
            <input
              type="checkbox"
              className="mt-1"
              checked={autoCards}
              onChange={(e) => {
                setAutoCards(e.target.checked);
                setAutoFlashcards(e.target.checked);
              }}
            />
            <span>
              Make flashcards from questions I miss or skip
              <span className="block text-muted">
                After a session, each one gets a front-and-back card in Review, Flashcards.
              </span>
            </span>
          </label>
        </div>
      )}
      {page === "admin" && adminRole && <AdminPanel role={adminRole} />}
      {page === "admin" && !adminRole && (
        <p className="m-0 text-muted">This page is for administrators.</p>
      )}
      {page === "notifications" && user && (
        <div className={card}>
          <NotificationsPanel userId={user.id} />
        </div>
      )}
    </div>
  );
}

/**
 * The Settings screen: one list, grouped by what a student is trying to do. Each row opens a
 * short page (or a dialog for the bigger tools). To add a setting, add a row in the right group;
 * to add a page, add its name to PAGES and its content to SubPage.
 */
export default function SettingsScreen({ onNavigate }: { onNavigate: (route: string) => void }) {
  const { user } = useAuth();
  const shared = useSharedProfile();
  const out = useSignOut();
  const hasData = useDataRepo() !== null;
  const [dataOpen, setDataOpen] = useState(false);
  const plan = useEntitlements();
  const adminRole = useAdminRole();
  const { allowance } = usePoolAllowance();
  const page = pageFromHash(window.location.hash);
  if (page) return <SubPage page={page} onNavigate={onNavigate} />;

  const name = shared?.profile.displayName ?? "";
  const label = initials(name);
  const go = (p: Page) => () => onNavigate(`${ROOT}/${p}`);
  return (
    <div className="flex flex-col gap-5">
      <h1 id="module-title" className="m-0 text-2xl font-bold">
        Settings
      </h1>
      <button
        type="button"
        onClick={go("profile")}
        className="lv-card flex items-center gap-4 p-4 text-left"
      >
        <Avatar initials={label} color={avatarColor(shared?.profile.avatar ?? "teal")} size={56} />
        <span className="min-w-0 flex-1">
          <span className="block truncate text-lg font-semibold">{name || "Your account"}</span>
          <span className="block truncate text-sm text-muted">{user?.email}</span>
        </span>
        <ChevronIcon size={18} className="shrink-0 text-muted" />
      </button>

      <Group title="Account">
        <Row
          title="Profile and email"
          hint="Name, avatar and email address"
          onClick={go("profile")}
        />
        <Row
          title="Password and account"
          hint="Change your password, or delete your account"
          onClick={go("password")}
        />
      </Group>

      <PlanSection plan={plan} allowance={allowance} />

      <Group title="Look and feel">
        <Row title="Appearance" hint="Theme, light or dark, effects" onClick={go("appearance")} />
      </Group>

      <Group title="Study">
        <Row title="Revision" hint="Flashcards from missed questions" onClick={go("study")} />
        <Row
          title="Notifications"
          hint="Study time, streak, revision and exam countdown"
          onClick={go("notifications")}
        />
        <Row
          title="AI connection"
          hint="Let Learivo write questions with your AI account"
          external
          onClick={openAiConnection}
        />
      </Group>

      <Group title="Your data">
        <Row
          title="Back up and restore"
          hint="Save everything to one file, or restore from one"
          external
          onClick={openBackup}
        />
        {hasData && (
          <Row
            title="Storage and clearing"
            hint="See what is stored, clear history or questions"
            external
            onClick={() => setDataOpen(true)}
          />
        )}
      </Group>

      {adminRole && (
        <Group title="Administration">
          <Row title="Admin" hint="Learivo AI controls, pilot, audit" onClick={go("admin")} />
        </Group>
      )}

      <Group title="Help">
        <Row
          title="User guide"
          hint="How every part of Learivo works"
          external
          onClick={openGuide}
        />
        <Row title="Report a problem" hint={SUPPORT_EMAIL} href={supportMailto("problem")} />
        <Row title="Send feedback" hint="Ideas and requests" href={supportMailto("feedback")} />
      </Group>

      <p className="m-0 px-1 text-sm text-muted">
        Tip: press Ctrl K (or Cmd K) to search questions and jump to any screen. On a phone, tap
        Search at the top.
      </p>

      <div className="lv-card overflow-hidden p-0">
        <Row
          title={out.leaving ? "Signing out…" : "Sign out"}
          danger
          onClick={out.signOut}
          external
        />
      </div>
      {out.dialog}
      <DataDialog open={dataOpen} onClose={() => setDataOpen(false)} />
    </div>
  );
}

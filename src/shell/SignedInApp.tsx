import { useEffect, useMemo, type ReactNode } from "react";
import { EmptyState, ThemeBackground } from "../ui-kit/index.ts";
import { BottomNav } from "./navigation/BottomNav.tsx";
import type { AuthUser } from "../auth/types.ts";
import { markReturning } from "./returning.ts";
import AccountMenu from "../account/AccountMenu.tsx";
import { ProfileProvider } from "../modules/profile/ui/ProfileContext.tsx";
import AppFrame from "./AppFrame.tsx";
import ModuleHost from "./ModuleHost.tsx";
import { AiGate } from "./Gates.tsx";
import ToastHost from "./chrome/ToastHost.tsx";
import { SupabaseProfile } from "../modules/profile/data/supabaseProfile.ts";
import type { ProfileRepo } from "../modules/profile/data/repo.ts";
import { useFocusMode } from "../core/focus.ts";
import CommandPalette from "./navigation/CommandPalette.tsx";
import { OfflineProvider } from "../platform/offline/OfflineProvider.tsx";
import { moduleForHash, visibleModules } from "./navigation/registry.ts";
import { supabase } from "../core/supabase.ts";
import { SupabaseRepo } from "../modules/question-bank/data/supabaseRepo.ts";
import type { QuestionRepo } from "../modules/question-bank/data/repo.ts";
import { SupabaseData } from "../modules/data/data/supabaseData.ts";
import { SupabaseAttempts } from "../modules/practice/data/supabaseAttempts.ts";
import type { AttemptRepo } from "../modules/practice/data/repo.ts";
import { SupabaseWorkspace } from "../modules/workspace/data/supabaseWorkspace.ts";
import type { WorkspaceRepo } from "../modules/workspace/data/repo.ts";
import { landingFor, parseNotifyHash } from "../modules/notifications/domain/link.ts";
import { markNotificationOpened, markRecentSeen } from "../core/push.ts";
import { sendIntent } from "../core/intents.ts";

const SIGN_IN_ROUTE = "#/sign-in";
const CREATE_ROUTE = "#/create-account";

export interface Repos {
  makeRepo?: (userId: string) => QuestionRepo;
  makeAttempts?: (userId: string) => AttemptRepo;
  makeWorkspace?: (userId: string) => WorkspaceRepo;
  makeProfile?: (userId: string) => ProfileRepo;
  /** Test seam: stands in for the database, so the real offline layer runs on top of it. */
  makeLive?: (userId: string) => {
    bank: QuestionRepo;
    attempts: AttemptRepo;
  };
}

/** Builds the profile store once per student, so the menu does not reload it on every render. */
function useProfileRepo(userId: string | undefined, makeProfile: Repos["makeProfile"]) {
  return useMemo(
    () =>
      userId ? (makeProfile ? makeProfile(userId) : new SupabaseProfile(supabase, userId)) : null,
    [userId, makeProfile],
  );
}

function AccountHost({ repo }: { repo: ProfileRepo }) {
  return <AccountMenu repo={repo} />;
}

/**
 * Everything a signed-in student sees: the frame, the navigation and the screens, with the offline
 * layer on top of the database. Loaded only once someone is signed in, so a visitor on the
 * introduction page does not download any of it.
 */
export default function SignedInApp({
  hash,
  go,
  user,
  makeRepo,
  makeAttempts,
  makeWorkspace,
  makeProfile,
  makeLive,
}: Repos & { hash: string; go: (hash: string) => void; user: AuthUser | null }) {
  const focus = useFocusMode();
  const profileRepo = useProfileRepo(user?.id, makeProfile);
  useEffect(() => {
    markReturning();
    // Leave the sign-in address behind, so the app opens on Home.
    if (hash === SIGN_IN_ROUTE || hash === CREATE_ROUTE) go("");
    // A tapped notification: note it, then open the screen it points to.
    const link = parseNotifyHash(hash);
    if (link) {
      void markNotificationOpened(link.id);
      const to = landingFor(link.go);
      if (to.intent) sendIntent(to.intent);
      go(to.route);
    }
  }, [hash, go]);
  // Opening the app by hand also counts as having seen the latest messages.
  useEffect(() => {
    if (!parseNotifyHash(window.location.hash)) void markRecentSeen();
  }, []);

  const current = moduleForHash(hash);
  const modules = visibleModules();
  const withServices = (node: ReactNode) =>
    user ? (
      <OfflineProvider
        userId={user.id}
        injected={{
          bank: makeRepo?.(user.id),
          attempts: makeAttempts?.(user.id),
        }}
        live={() =>
          makeLive?.(user.id) ?? {
            bank: new SupabaseRepo(supabase, user.id),
            attempts: new SupabaseAttempts(supabase, user.id),
            data: new SupabaseData(supabase, user.id),
            workspace: new SupabaseWorkspace(supabase, user.id),
          }
        }
      >
        {node}
      </OfflineProvider>
    ) : (
      node
    );
  const inner = (
    <>
      <ThemeBackground />
      <a
        href="#main"
        onClick={(e) => {
          // The page address is the screen name here, so move focus instead of changing it.
          e.preventDefault();
          document.getElementById("main")?.focus();
        }}
        className="lv-skip"
      >
        Skip to content
      </a>
      <CommandPalette onNavigate={go} />
      <AiGate />
      <ToastHost />
      <AppFrame
        focus={focus}
        onAdd={() => go("#/questions")}
        nav={
          <BottomNav
            ids={modules.map((m) => m.id)}
            activeId={current.navParent ?? current.id}
            onSelect={(id) => go(modules.find((m) => m.id === id)?.route ?? "#/home")}
          />
        }
        account={profileRepo && <AccountHost repo={profileRepo} />}
      >
        {user ? (
          <ModuleHost
            userId={user.id}
            module={current.id}
            onNavigate={go}
            makeWorkspace={makeWorkspace}
          />
        ) : (
          <div className="lv-card p-5 sm:p-7">
            <h1 id="module-title" className="m-0 text-3xl font-bold">
              {current.label}
            </h1>
            <EmptyState
              title={`${current.label} is being built`}
              description={`This screen arrives in Phase ${current.builtInPhase} of the roadmap.`}
            />
          </div>
        )}
      </AppFrame>
    </>
  );
  return withServices(
    profileRepo ? <ProfileProvider repo={profileRepo}>{inner}</ProfileProvider> : inner,
  );
}

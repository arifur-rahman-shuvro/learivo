import { lazy, Suspense, useEffect, useState } from "react";
import App from "../App.tsx";
import { LogoLoader } from "../ui-kit/brand/Logo.tsx";
import { useAuth } from "../auth/AuthProvider.tsx";
import SetNewPassword from "../auth/SetNewPassword.tsx";
import AuthScreen from "../auth/AuthScreen.tsx";
import { isReturning } from "./returning.ts";
import type { Repos } from "./SignedInApp.tsx";

export type { Repos } from "./SignedInApp.tsx";

const LAB_ROUTE = "#/lab";
const SIGN_IN_ROUTE = "#/sign-in";
const CREATE_ROUTE = "#/create-account";
const ABOUT_ROUTE = "#/about";
/** The page that introduces Learivo is code only visitors who are signed out ever need. */
const Landing = lazy(() => import("../landing/Landing.tsx"));
/** The signed-in app: its own file, fetched only once someone is signed in. */
const SignedInApp = lazy(() => import("./SignedInApp.tsx"));

function useHash(): [string, (hash: string) => void] {
  const [hash, setHash] = useState(() => window.location.hash);
  useEffect(() => {
    const onChange = () => setHash(window.location.hash);
    window.addEventListener("hashchange", onChange);
    return () => window.removeEventListener("hashchange", onChange);
  }, []);
  return [hash, (next) => (window.location.hash = next)];
}

/**
 * App shell: decides what to show (loading, sign in, the app) and connects the services. The
 * layout itself is AppFrame, and the screens are in ModuleHost.
 */
export default function AppShell({
  makeRepo,
  makeAttempts,
  makeWorkspace,
  makeProfile,
  makeLive,
}: Repos = {}) {
  const [hash, go] = useHash();
  const { status, user, recovering, notice } = useAuth();
  if (hash === LAB_ROUTE) return <App />;
  if (status === "loading") {
    return (
      <div className="grid min-h-dvh place-items-center" aria-label="Loading Learivo">
        <LogoLoader size={52} />
      </div>
    );
  }
  if (status === "signed-in" && recovering) return <SetNewPassword />;
  if (status === "signed-out") {
    // Someone who has used Learivo on this device, or whose session just ended, goes straight to sign-in.
    const direct =
      hash === SIGN_IN_ROUTE || hash === CREATE_ROUTE || notice !== null || isReturning();
    if (!direct) {
      return (
        <Suspense
          fallback={
            <div className="grid min-h-dvh place-items-center" aria-label="Loading Learivo">
              <LogoLoader size={52} />
            </div>
          }
        >
          <Landing onSignIn={() => go(SIGN_IN_ROUTE)} onCreate={() => go(CREATE_ROUTE)} />
        </Suspense>
      );
    }
    return (
      <AuthScreen
        key={hash}
        initialMode={hash === CREATE_ROUTE ? "sign-up" : "sign-in"}
        onBack={() => go(ABOUT_ROUTE)}
      />
    );
  }

  return (
    <Suspense
      fallback={
        <div className="grid min-h-dvh place-items-center" aria-label="Loading Learivo">
          <LogoLoader size={52} />
        </div>
      }
    >
      <SignedInApp
        hash={hash}
        go={go}
        user={user}
        makeRepo={makeRepo}
        makeAttempts={makeAttempts}
        makeWorkspace={makeWorkspace}
        makeProfile={makeProfile}
        makeLive={makeLive}
      />
    </Suspense>
  );
}

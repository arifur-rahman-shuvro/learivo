import "./ui-kit/themes/fonts.css";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import "virtual:learivo-theme.css";
import "./styles/index.css";
import AppShell from "./shell/AppShell.tsx";
import { AuthProvider } from "./auth/AuthProvider.tsx";
import { createSupabaseAuth } from "./auth/supabaseClient.ts";
import { ThemeProvider } from "./ui-kit/themes/ThemeProvider.tsx";
import { registerServiceWorker } from "./platform/pwa/pwa.ts";
import { scheduleMonitoring, hasMonitoring } from "./core/monitoring.ts";
import { startVitals } from "./core/vitals.ts";
import { installGlobalErrorHandlers } from "./core/globalErrors.ts";
import { installStaleAppReload } from "./core/staleApp.ts";
import { ErrorBoundary } from "./ui-kit/index.ts";
import { isReturning } from "./shell/returning.ts";
import { trackOrigins } from "./motion/index.ts";

trackOrigins();
// Someone who has signed in on this device is about to need the app itself: start fetching it now,
// alongside the sign-in check, instead of after it.
if (isReturning()) void import("./shell/SignedInApp.tsx");
registerServiceWorker();
scheduleMonitoring();
if (hasMonitoring()) startVitals();
installGlobalErrorHandlers();
installStaleAppReload();
const authClient = createSupabaseAuth();
const root = document.getElementById("root");
if (!root) throw new Error("Missing #root element");

createRoot(root).render(
  <StrictMode>
    <ErrorBoundary page>
      <ThemeProvider>
        <AuthProvider client={authClient}>
          <AppShell />
        </AuthProvider>
      </ThemeProvider>
    </ErrorBoundary>
  </StrictMode>,
);

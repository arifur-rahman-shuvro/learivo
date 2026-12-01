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
import { startMonitoring } from "./core/monitoring.ts";
import { installGlobalErrorHandlers } from "./core/globalErrors.ts";
import { installStaleAppReload } from "./core/staleApp.ts";
import { ErrorBoundary } from "./ui-kit/index.ts";
import { trackOrigins } from "./motion/index.ts";

trackOrigins();
registerServiceWorker();
void startMonitoring();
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

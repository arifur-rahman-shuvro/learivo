// Apply the saved theme before first paint to avoid a flash.
try {
  const theme = localStorage.getItem("learivo.theme");
  const mode = localStorage.getItem("learivo.mode");
  // Only the themes that exist; anything else saved earlier (Glass, Space, AMOLED) opens as Default.
  const known =
    theme === "forest" || theme === "midnight" || theme === "storm" || theme === "snow"
      ? theme
      : "default";
  document.documentElement.setAttribute("data-theme", known);
  // Midnight and the Thunderstorm are dark only.
  const shown = known === "midnight" || known === "storm" ? "dark" : mode;
  if (shown) document.documentElement.setAttribute("data-mode", shown);
} catch {
  // Storage can be blocked (private windows); the default theme is fine then.
}

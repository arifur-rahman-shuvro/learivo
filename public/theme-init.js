// Apply the saved theme before first paint to avoid a flash.
try {
  const theme = localStorage.getItem("learivo.theme");
  const mode = localStorage.getItem("learivo.mode");
  // Only the two themes that exist; anything else saved earlier (Glass, Space, AMOLED) opens as Default.
  document.documentElement.setAttribute("data-theme", theme === "forest" ? "forest" : "default");
  if (mode) document.documentElement.setAttribute("data-mode", mode);
} catch {
  // Storage can be blocked (private windows); the default theme is fine then.
}

import { cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { Badge, Button, Card, EmptyState, Field, ProgressBar, ProgressRing } from "./index.ts";
import { ThemeSwitcher } from "./themes/ThemeSwitcher.tsx";
import { ThemeProvider } from "./themes/ThemeProvider.tsx";
import { reloadSound } from "./themes/sound/soundSettings.ts";

function renderWithTheme(ui: React.ReactNode) {
  return render(<ThemeProvider>{ui}</ThemeProvider>);
}

beforeEach(() => {
  localStorage.clear();
  reloadSound();
  document.documentElement.removeAttribute("data-theme");
  document.documentElement.removeAttribute("data-mode");
  // jsdom has no matchMedia
  window.matchMedia = ((query: string) => ({
    matches: false,
    media: query,
    addEventListener: () => {},
    removeEventListener: () => {},
  })) as unknown as typeof window.matchMedia;
});

afterEach(cleanup);

describe("ThemeProvider and ThemeSwitcher", () => {
  it("applies the default theme and light mode to the document", () => {
    renderWithTheme(<ThemeSwitcher />);
    expect(document.documentElement.getAttribute("data-theme")).toBe("default");
    expect(document.documentElement.getAttribute("data-mode")).toBe("light");
  });

  it("switches theme, applies it to the document and remembers it", () => {
    renderWithTheme(<ThemeSwitcher />);
    fireEvent.click(screen.getByRole("radio", { name: "Forest" }));
    expect(document.documentElement.getAttribute("data-theme")).toBe("forest");
    expect(localStorage.getItem("learivo.theme")).toBe("forest");
  });

  it("restores a saved theme on load", () => {
    localStorage.setItem("learivo.theme", "forest");
    renderWithTheme(<ThemeSwitcher />);
    expect(document.documentElement.getAttribute("data-theme")).toBe("forest");
  });

  it("opens as Default when the saved theme was one that has been removed", () => {
    for (const gone of ["glass", "space", "amoled"]) {
      cleanup();
      localStorage.setItem("learivo.theme", gone);
      renderWithTheme(<ThemeSwitcher />);
      expect(document.documentElement.getAttribute("data-theme")).toBe("default");
    }
  });

  it("ignores an invalid saved theme", () => {
    localStorage.setItem("learivo.theme", "hacked");
    renderWithTheme(<ThemeSwitcher />);
    expect(document.documentElement.getAttribute("data-theme")).toBe("default");
  });

  it("offers exactly five themes", () => {
    renderWithTheme(<ThemeSwitcher />);
    expect(
      screen.getAllByRole("radio", { name: /^(Default|Forest|Midnight|Thunderstorm|Snow)$/ }),
    ).toHaveLength(5);
    expect(screen.queryByRole("radio", { name: /Space|AMOLED|Glass/ })).toBeNull();
    fireEvent.click(screen.getByRole("radio", { name: "Forest" }));
    fireEvent.click(screen.getByRole("radio", { name: "Dark" }));
    expect(document.documentElement.getAttribute("data-mode")).toBe("dark");
    expect(screen.getByRole("radio", { name: "Light" }).hasAttribute("disabled")).toBe(false);
  });

  it("Midnight is dark only and has its own Settings with sky controls", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    fireEvent.click(screen.getByRole("button", { name: "Use Midnight" }));
    expect(document.documentElement.getAttribute("data-theme")).toBe("midnight");
    expect(document.documentElement.getAttribute("data-mode")).toBe("dark");
    fireEvent.click(screen.getByRole("button", { name: "Midnight settings" }));
    expect(screen.getByRole("switch", { name: "Animation" })).toBeTruthy();
    const aurora = screen.getByRole("switch", { name: "Aurora" });
    fireEvent.click(aurora);
    expect(aurora.getAttribute("aria-checked")).toBe("false");
    expect(JSON.parse(localStorage.getItem("learivo.midnight") ?? "{}").aurora).toBe(false);
    const shoot = screen.getByRole("switch", { name: "Shooting stars" });
    fireEvent.click(shoot);
    expect(shoot.getAttribute("aria-checked")).toBe("false");
  });

  it("the Thunderstorm is dark only and has Settings for rain, lightning, glass and sound", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    fireEvent.click(screen.getByRole("button", { name: "Use Thunderstorm" }));
    expect(document.documentElement.getAttribute("data-theme")).toBe("storm");
    expect(document.documentElement.getAttribute("data-mode")).toBe("dark");
    fireEvent.click(screen.getByRole("button", { name: "Thunderstorm settings" }));
    expect(screen.getByRole("switch", { name: "Animation" })).toBeTruthy();
    fireEvent.click(screen.getByRole("radio", { name: "Downpour" }));
    fireEvent.click(screen.getByRole("radio", { name: "Soft" }));
    const saved = JSON.parse(localStorage.getItem("learivo.storm") ?? "{}");
    expect(saved.rain).toBe("downpour");
    const glass = screen.getByRole("switch", { name: "Rain on the glass" });
    fireEvent.click(glass);
    expect(glass.getAttribute("aria-checked")).toBe("false");
    // Sound is off until chosen; switching it on shows the sliders and a test button.
    expect(screen.queryByRole("slider", { name: "Thunder" })).toBeNull();
    fireEvent.click(screen.getByRole("switch", { name: "Sound effects" }));
    expect(screen.getByRole("slider", { name: "Thunder" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Test sound" })).toBeTruthy();
    expect(screen.getByText("Use offline")).toBeTruthy();
  });

  it("Snow has Light and Dark and Settings for snowfall, wind, frost, aurora and sound", () => {
    localStorage.setItem("learivo.mode", "light");
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    fireEvent.click(screen.getByRole("button", { name: "Use Snow" }));
    expect(document.documentElement.getAttribute("data-theme")).toBe("snow");
    expect(document.documentElement.getAttribute("data-mode")).toBe("light");
    fireEvent.click(screen.getByRole("button", { name: "Snow settings" }));
    expect(screen.getByRole("switch", { name: "Animation" })).toBeTruthy();
    fireEvent.click(screen.getByRole("radio", { name: "Heavy" }));
    fireEvent.click(screen.getByRole("radio", { name: "Gusty" }));
    const saved = JSON.parse(localStorage.getItem("learivo.snow") ?? "{}");
    expect(saved).toMatchObject({ density: "heavy", wind: "gusty" });
    const frost = screen.getByRole("switch", { name: "Frost effects" });
    fireEvent.click(frost);
    expect(frost.getAttribute("aria-checked")).toBe("false");
    // The aurora only exists at night.
    expect(screen.queryByRole("radiogroup", { name: "Aurora" })).toBeNull();
    const snowfall = screen.getByRole("switch", { name: "Snowfall" });
    fireEvent.click(snowfall);
    expect(screen.queryByRole("radiogroup", { name: "Density" })).toBeNull();
    // Sound is off until chosen; switching it on shows the sliders and a test button.
    expect(screen.queryByRole("slider", { name: "Hearth" })).toBeNull();
    fireEvent.click(screen.getByRole("switch", { name: "Sound effects" }));
    expect(screen.getByRole("slider", { name: "Hearth" })).toBeTruthy();
    expect(screen.getByRole("button", { name: "Test sound" })).toBeTruthy();
    expect(screen.getByText("Use offline")).toBeTruthy();
  });

  it("Snow shows the aurora choice in Dark mode", () => {
    localStorage.setItem("learivo.mode", "dark");
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    fireEvent.click(screen.getByRole("button", { name: "Use Snow" }));
    fireEvent.click(screen.getByRole("button", { name: "Snow settings" }));
    expect(screen.getByRole("radiogroup", { name: "Aurora" })).toBeTruthy();
    fireEvent.click(screen.getByRole("radio", { name: "Full" }));
    expect(JSON.parse(localStorage.getItem("learivo.snow") ?? "{}").aurora).toBe("full");
  });

  function openForestSettings() {
    fireEvent.click(screen.getByRole("button", { name: "Forest settings" }));
  }

  it("shows a Settings button beside Use Forest that opens the Forest controls", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    expect(screen.getByRole("button", { name: "Use Forest" })).toBeTruthy();
    const settings = screen.getByRole("button", { name: "Forest settings" });
    expect(settings.getAttribute("aria-expanded")).toBe("false");
    expect(screen.queryByRole("switch", { name: "Animation" })).toBeNull();
    fireEvent.click(settings);
    expect(settings.getAttribute("aria-expanded")).toBe("true");
    expect(screen.getByRole("switch", { name: "Animation" })).toBeTruthy();
    expect(screen.getByRole("switch", { name: "Sound effects" })).toBeTruthy();
  });

  it("switches the falling leaves off and on in Forest and remembers it", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    openForestSettings();
    const sw = screen.getByRole("switch", { name: "Falling leaves" });
    expect(sw.getAttribute("aria-checked")).toBe("true");
    expect(document.documentElement.getAttribute("data-leaves")).toBe("on");
    fireEvent.click(sw);
    expect(sw.getAttribute("aria-checked")).toBe("false");
    expect(document.documentElement.getAttribute("data-leaves")).toBe("off");
    expect(localStorage.getItem("learivo.leaves")).toBe("off");
  });

  it("switches the Forest animation on and off and chooses Calm or Full", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    openForestSettings();
    const sw = screen.getByRole("switch", { name: "Animation" });
    expect(sw.getAttribute("aria-checked")).toBe("false");
    expect(document.documentElement.getAttribute("data-motion")).toBe("off");
    expect(screen.queryByRole("radiogroup", { name: "Background motion" })).toBeNull();
    fireEvent.click(sw);
    expect(document.documentElement.getAttribute("data-motion")).toBe("full");
    expect(localStorage.getItem("learivo.motion")).toBe("full");
    const group = screen.getByRole("radiogroup", { name: "Background motion" });
    fireEvent.click(within(group).getByRole("radio", { name: "Calm" }));
    expect(document.documentElement.getAttribute("data-motion")).toBe("subtle");
    fireEvent.click(screen.getByRole("switch", { name: "Animation" }));
    expect(document.documentElement.getAttribute("data-motion")).toBe("off");
  });

  it("switches Forest sound on, shows the volume sliders and remembers them", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    openForestSettings();
    expect(screen.queryByRole("slider", { name: "Volume" })).toBeNull();
    fireEvent.click(screen.getByRole("switch", { name: "Sound effects" }));
    expect(JSON.parse(localStorage.getItem("learivo.sound")!).on).toBe(true);
    const nature = screen.getByRole("slider", { name: "Nature" }) as HTMLInputElement;
    fireEvent.change(nature, { target: { value: "30" } });
    expect(JSON.parse(localStorage.getItem("learivo.sound")!).nature).toBeCloseTo(0.3);
    expect(screen.getByRole("slider", { name: "Wildlife" })).toBeTruthy();
    expect(screen.getByRole("slider", { name: "Buttons" })).toBeTruthy();
    fireEvent.click(screen.getByRole("switch", { name: "Sound effects" }));
    expect(screen.queryByRole("slider", { name: "Volume" })).toBeNull();
  });

  it("has a Test sound button that says when the browser is holding the sound back", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    openForestSettings();
    fireEvent.click(screen.getByRole("switch", { name: "Sound effects" }));
    // No audio device in the test browser, so the sound is not running.
    fireEvent.click(screen.getByRole("button", { name: "Test sound" }));
    expect(screen.getByText(/holding the sound back/)).toBeTruthy();
  });

  it("has no Settings button on themes without extra settings", () => {
    renderWithTheme(<ThemeSwitcher variant="gallery" />);
    expect(screen.getAllByRole("button", { name: "Forest settings" })).toHaveLength(1);
  });

  it("lets a mode choice persist", () => {
    renderWithTheme(<ThemeSwitcher />);
    fireEvent.click(screen.getByRole("radio", { name: "Dark" }));
    expect(document.documentElement.getAttribute("data-mode")).toBe("dark");
    expect(localStorage.getItem("learivo.mode")).toBe("dark");
  });
});

describe("components", () => {
  it("Button fires onClick and is disabled while loading", () => {
    let clicks = 0;
    renderWithTheme(
      <>
        <Button onClick={() => clicks++}>Go</Button>
        <Button loading>Busy</Button>
      </>,
    );
    fireEvent.click(screen.getByRole("button", { name: "Go" }));
    expect(clicks).toBe(1);
    const busy = screen.getByRole("button", { name: /Busy/ });
    expect(busy.hasAttribute("disabled")).toBe(true);
    expect(busy.getAttribute("aria-busy")).toBe("true");
  });

  it("Field links label, hint and error for screen readers", () => {
    renderWithTheme(<Field label="Email" hint="Helpful hint" error="Bad email" />);
    const input = screen.getByLabelText("Email");
    expect(input.getAttribute("aria-invalid")).toBe("true");
    expect(screen.getByRole("alert").textContent).toBe("Bad email");
    expect(input.getAttribute("aria-describedby")).toContain("error");
  });

  it("Progress components clamp values and expose them accessibly", () => {
    renderWithTheme(
      <>
        <ProgressRing value={150} label="Ring" />
        <ProgressBar value={-20} label="Bar" />
      </>,
    );
    expect(screen.getByRole("progressbar", { name: "Ring" }).getAttribute("aria-valuenow")).toBe(
      "100",
    );
    expect(screen.getByRole("progressbar", { name: "Bar" }).getAttribute("aria-valuenow")).toBe(
      "0",
    );
  });

  it("EmptyState renders title, description and action", () => {
    renderWithTheme(
      <EmptyState title="Nothing" description="Add something" action={<Button>Add</Button>} />,
    );
    expect(screen.getByText("Nothing")).toBeTruthy();
    expect(screen.getByRole("button", { name: "Add" })).toBeTruthy();
  });

  it("Card and Badge render children", () => {
    renderWithTheme(
      <Card>
        <Badge tone="success">Correct</Badge>
      </Card>,
    );
    expect(screen.getByText("Correct")).toBeTruthy();
  });
});

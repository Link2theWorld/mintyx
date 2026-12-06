import { act, render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";
import { setMedia } from "../test/matchMedia";
import { THEME_KEY, ThemeProvider, useThemePref } from "./ThemeProvider";
import type { ThemePref } from "./themes";

function Probe() {
  const { pref, resolved, setPref } = useThemePref();
  return (
    <div>
      <output aria-label="pref">{pref}</output>
      <output aria-label="resolved">{resolved}</output>
      {(["system", "day", "night", "midnight", "myntra"] as ThemePref[]).map((p) => (
        <button key={p} onClick={() => setPref(p)}>{p}</button>
      ))}
    </div>
  );
}

const value = (label: string) => screen.getByLabelText(label).textContent;

describe("theme preference", () => {
  it("defaults to following the system", () => {
    render(<ThemeProvider><Probe /></ThemeProvider>);
    expect([value("pref"), value("resolved")]).toEqual(["system", "day"]);
  });

  it("remembers an explicit choice across reloads", async () => {
    const first = render(<ThemeProvider><Probe /></ThemeProvider>);
    await userEvent.click(screen.getByRole("button", { name: "midnight" }));
    expect(localStorage.getItem(THEME_KEY)).toBe("midnight");
    first.unmount();

    render(<ThemeProvider><Probe /></ThemeProvider>);
    expect([value("pref"), value("resolved")]).toEqual(["midnight", "midnight"]);
    expect(document.documentElement.dataset.theme).toBe("midnight");
  });

  it("ignores a corrupt stored value", () => {
    localStorage.setItem(THEME_KEY, "neon");
    render(<ThemeProvider><Probe /></ThemeProvider>);
    expect(value("pref")).toBe("system");
  });

  it("follow-system tracks prefers-color-scheme as it changes", () => {
    setMedia({ dark: true });
    render(<ThemeProvider><Probe /></ThemeProvider>);
    expect(value("resolved")).toBe("night");
    act(() => setMedia({ dark: false }));
    expect(value("resolved")).toBe("day");
    act(() => setMedia({ dark: true }));
    expect(value("resolved")).toBe("night");
  });

  it("Myntra follows the system between its day and night sky, and leaves no sky behind", async () => {
    render(<ThemeProvider><Probe /></ThemeProvider>);
    const root = document.documentElement;
    await userEvent.click(screen.getByRole("button", { name: "myntra" }));
    expect([value("pref"), value("resolved")]).toEqual(["myntra", "myntraDay"]);
    expect(root.style.colorScheme).toBe("light");
    expect(root.style.getPropertyValue("--paper")).toBe("#f8fbfe");
    expect(root.style.getPropertyValue("--sky-image")).toMatch(/^url\("data:image\/svg\+xml,/);

    act(() => setMedia({ dark: true }));
    expect(value("resolved")).toBe("myntraNight");
    expect(root.dataset.theme).toBe("myntraNight");
    expect(root.style.colorScheme).toBe("dark");
    expect(root.style.getPropertyValue("--card")).toBe("#18212ee6");

    await userEvent.click(screen.getByRole("button", { name: "night" }));
    expect(root.style.getPropertyValue("--sky-image")).toBe("");
    expect(root.style.getPropertyValue("--card")).toBe("");
    expect(root.style.getPropertyValue("--paper")).toBe("#1c2638");
  });

  it("an explicit choice ignores the system setting", async () => {
    render(<ThemeProvider><Probe /></ThemeProvider>);
    await userEvent.click(screen.getByRole("button", { name: "day" }));
    act(() => setMedia({ dark: true }));
    expect(value("resolved")).toBe("day");
  });
});

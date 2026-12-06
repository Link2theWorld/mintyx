import { describe, expect, it } from "vitest";
import { contrast, surfaces, worstContrast } from "../test/contrast";
import { isDarkTheme, paletteVariables, palettes, resolveTheme, skies, skyImage, themePrefs, type ThemeName } from "./themes";

const themes = Object.keys(palettes) as ThemeName[];

describe("theme palettes", () => {
  it.each(themes)("%s keeps every text pair readable", (name) => {
    const p = palettes[name];
    const { page, card } = surfaces(name);
    const low: string[] = [];
    const need = (label: string, ratio: number, min: number) => {
      if (ratio < min) low.push(`${label} ${ratio.toFixed(2)} < ${String(min)}`);
    };
    for (const role of ["ink", "inkMuted", "skyDeep", "ok", "warning", "error", "blossom"] as const) {
      need(`${role} on cards`, worstContrast(p[role], card), 4.5);
    }
    // Dashed borders, input outlines and unchecked boxes are not text: 3:1.
    need("line on cards", worstContrast(p.line, card), 3);
    need("ink on the page", worstContrast(p.ink, page), 4.5);
    need("inkMuted on the page", worstContrast(p.inkMuted, page), 4.5);
    // skyDeep on the page is only ever a handwritten heading of 24px and more.
    need("skyDeep on the page", worstContrast(p.skyDeep, page), 3);
    const pairs = [
      ["onInk", "ink"], ["onBlossom", "blossom"], ["blossomDeep", "blossomSoft"], ["blossomDeep", "note"],
      ["ink", "skyPhoto"], ["inkMuted", "skyPhoto"], ["inkMuted", "hairline"], ["ink", "blossomSoft"],
    ] as const;
    for (const [fg, bg] of pairs) need(`${fg} on ${bg}`, contrast(p[fg], p[bg]), 4.5);
    expect(low).toEqual([]);
  });

  it.each(themes)("%s gives plain #rrggbb colours where code adds its own alpha", (name) => {
    const p = palettes[name];
    for (const role of ["sky", "paper", "ink", "note", "skyPhoto", "skyDeep", "line", "blossom"] as const) {
      expect(p[role], role).toMatch(/^#[0-9a-f]{6}$/);
    }
  });
});

describe("theme preference", () => {
  it("resolves Myntra by the system's light or dark, like the client", () => {
    expect(themePrefs).toContain("myntra");
    expect(resolveTheme("myntra", false)).toBe("myntraDay");
    expect(resolveTheme("myntra", true)).toBe("myntraNight");
    expect(resolveTheme("system", true)).toBe("night");
    expect(resolveTheme("midnight", false)).toBe("midnight");
    expect(themes.filter(isDarkTheme)).toEqual(["night", "midnight", "myntraNight"]);
  });
});

describe("Myntra sky", () => {
  it("adds the sky and the see-through card to the Myntra themes only", () => {
    expect(paletteVariables("day")).not.toHaveProperty("--sky-image");
    const vars = paletteVariables("myntraNight");
    expect(vars["--card"]).toBe(skies.myntraNight.card);
    expect(vars["--card-edge"]).toBe(skies.myntraNight.cardEdge);
    expect(vars["--sky-image"]).toBe(skyImage(skies.myntraNight));
  });

  it("draws the gradient, five clouds and, at night, two star grids", () => {
    const dataOf = (url: string) => /^url\("data:image\/svg\+xml,(.*)"\)$/.exec(url)?.[1] ?? "";
    const svgOf = (url: string) => decodeURIComponent(dataOf(url));
    const day = skyImage(skies.myntraDay);
    // Nothing in the data can end the url("...") early or be read as a fragment.
    expect(dataOf(day)).toMatch(/^%3Csvg/);
    expect(dataOf(day)).not.toMatch(/["\s#<>]/);
    const daySvg = svgOf(day);
    for (const stop of skies.myntraDay.gradient) expect(daySvg).toContain(`stop-color="${stop}"`);
    expect(daySvg.match(/<ellipse /g)).toHaveLength(5);
    expect(daySvg).toContain('fill="#ffffff" fill-opacity="0.6"');
    expect(daySvg).not.toContain("<pattern");
    expect(daySvg).toContain('stdDeviation="34"');

    const nightSvg = svgOf(skyImage(skies.myntraNight));
    expect(nightSvg.match(/<pattern /g)).toHaveLength(2);
    expect(nightSvg).toContain('<circle cx="23" cy="23" r="1" fill="#3a4c66"/>');
    expect(nightSvg).toContain('x="-16" y="-8"');
  });
});

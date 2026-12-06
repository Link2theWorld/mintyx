import { palettes, skyOf, type ThemeName } from "../theme/themes";

/** Red, green, blue (0–255) and alpha (0–1). */
export type Rgba = readonly [number, number, number, number];

export function parseHex(color: string): Rgba {
  const m = /^#([0-9a-f]{6})([0-9a-f]{2})?$/i.exec(color);
  if (!m?.[1]) throw new Error(`not a #rrggbb or #rrggbbaa colour: ${color}`);
  const rgb = parseInt(m[1], 16);
  return [(rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255, m[2] ? parseInt(m[2], 16) / 255 : 1];
}

/** A see-through colour laid over an opaque one. */
export function over(top: Rgba | string, under: Rgba | string): Rgba {
  const t = typeof top === "string" ? parseHex(top) : top;
  const u = typeof under === "string" ? parseHex(under) : under;
  const mix = (i: 0 | 1 | 2) => t[i] * t[3] + u[i] * (1 - t[3]);
  return [mix(0), mix(1), mix(2), 1];
}

function luminance(c: Rgba): number {
  const lin = (v: number) => {
    const s = v / 255;
    return s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2]);
}

/** WCAG 2 contrast ratio of two opaque colours. */
export function contrast(a: Rgba | string, b: Rgba | string): number {
  const la = luminance(typeof a === "string" ? parseHex(a) : a);
  const lb = luminance(typeof b === "string" ? parseHex(b) : b);
  return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05);
}

/** The lowest contrast a colour has against any of the backgrounds. */
export function worstContrast(color: string, backgrounds: readonly Rgba[]): number {
  return Math.min(...backgrounds.map((bg) => contrast(color, bg)));
}

/**
 * What text can end up on in a theme. A flat theme has its sky and its paper. Under the Myntra
 * sky, the page is any of its gradient stops, bare or under a cloud, and a card is the
 * see-through card over any of those, or the opaque paper of dialogs and menus.
 */
export function surfaces(name: ThemeName): { page: Rgba[]; card: Rgba[] } {
  const p = palettes[name];
  const sky = skyOf(name);
  if (!sky) return { page: [parseHex(p.sky)], card: [parseHex(p.paper)] };
  const page = sky.gradient.flatMap((stop) => [parseHex(stop), ...sky.clouds.map((cloud) => over(cloud, stop))]);
  return { page, card: [parseHex(p.paper), ...page.map((bg) => over(sky.card, bg))] };
}

import { theme, type ThemeConfig } from "antd";

export type ThemeName = "day" | "night" | "midnight" | "myntraDay" | "myntraNight";
export type ThemePref = "system" | "day" | "night" | "midnight" | "myntra";
export const themePrefs: readonly ThemePref[] = ["system", "day", "night", "midnight", "myntra"];

/**
 * "Follow system" maps light → day and dark → night (midnight is opt-in for OLED). Myntra follows
 * the system as the Myntra client does: its day sky when light, its night sky when dark.
 */
export function resolveTheme(pref: ThemePref, systemDark: boolean): ThemeName {
  switch (pref) {
    case "system":
      return systemDark ? "night" : "day";
    case "myntra":
      return systemDark ? "myntraNight" : "myntraDay";
    default:
      return pref;
  }
}

export function isDarkTheme(name: ThemeName): boolean {
  return name !== "day" && name !== "myntraDay";
}

/**
 * The Flover Diary palette: a sky-blue page with paper, ink, and a little blossom pink.
 * Day is the design system's own values; night and midnight carry the same roles onto dark
 * paper. The Myntra themes map the Myntra client's SkyColors onto the same roles, with `sky` the
 * top of its gradient. Every text pair is at least 4.5:1 except Flover's own skyDeep on sky
 * (4.45:1), which is only used for handwritten headings of 24px and more, where 3:1 is enough;
 * themes.test.ts checks them, on the Myntra themes against every part of the sky and the
 * see-through cards over it.
 */
export interface Palette {
  /** Page background, under the dotted pattern or the Myntra sky. */
  sky: string;
  /** Cards, tables, the sidebar: everything sits on paper. */
  paper: string;
  /** Text and the solid primary button. */
  ink: string;
  inkMuted: string;
  /** Text on ink (the primary button). */
  onInk: string;
  /** The accent, kept for a few places: sticker tags, active nav, switches, usage bars. */
  blossom: string;
  onBlossom: string;
  /** Text on note and blossomSoft. */
  blossomDeep: string;
  blossomSoft: string;
  /** Sticky-note paper. */
  note: string;
  /** Handwritten headings and the blue tape. */
  skyDeep: string;
  /** Photo placeholders and quiet fills. */
  skyPhoto: string;
  /** Decorative only, never text. */
  lilac: string;
  /** Dashed borders and unchecked boxes (3:1 against paper). */
  line: string;
  /** Hairlines between table rows. */
  hairline: string;
  /** The dots of the page pattern. */
  dot: string;
  shadowPaper: string;
  ok: string;
  warning: string;
  error: string;
}

export const palettes: Record<ThemeName, Palette> = {
  day: {
    sky: "#e6eff8", paper: "#ffffff", ink: "#1b2738", inkMuted: "#40516a", onInk: "#ffffff",
    blossom: "#b83a73", onBlossom: "#ffffff", blossomDeep: "#7a2149", blossomSoft: "#f6d3e2", note: "#fbe3ee",
    skyDeep: "#2f6fb5", skyPhoto: "#cfdff0", lilac: "#b9b4e0", line: "#7f95b0", hairline: "#e3ebf5",
    dot: "rgba(127, 149, 176, 0.28)", shadowPaper: "0 6px 14px rgba(27, 39, 56, 0.16)",
    ok: "#1f7a55", warning: "#8f5400", error: "#b42318",
  },
  night: {
    sky: "#121a29", paper: "#1c2638", ink: "#e8eef7", inkMuted: "#aab7ca", onInk: "#121a29",
    blossom: "#f08bb7", onBlossom: "#2a0d1b", blossomDeep: "#ffd3e6", blossomSoft: "#4a2438", note: "#3b2232",
    skyDeep: "#8fbcf0", skyPhoto: "#22324a", lilac: "#8a85c2", line: "#647a99", hairline: "#26334a",
    dot: "rgba(143, 188, 240, 0.14)", shadowPaper: "0 6px 16px rgba(0, 0, 0, 0.45)",
    ok: "#64d6a0", warning: "#f2b866", error: "#f49a8a",
  },
  midnight: {
    sky: "#000000", paper: "#0e131c", ink: "#e6ecf5", inkMuted: "#9eabbf", onInk: "#000000",
    blossom: "#f07fae", onBlossom: "#22091a", blossomDeep: "#ffcbe0", blossomSoft: "#3d1c2e", note: "#2e1a26",
    skyDeep: "#82b3ec", skyPhoto: "#141e2d", lilac: "#7c77b5", line: "#55688a", hairline: "#1a2230",
    dot: "rgba(130, 179, 236, 0.12)", shadowPaper: "0 6px 16px rgba(0, 0, 0, 0.7)",
    ok: "#5ad18f", warning: "#f0b35b", error: "#f08c6b",
  },
  // SkyColors.light; skyDeep, line and hairline are a step darker than Flover's to stay readable
  // on the see-through cards, and ok/warning, which the client has no colours for, are Flover's.
  myntraDay: {
    sky: "#b7cde6", paper: "#f8fbfe", ink: "#1b2738", inkMuted: "#40516a", onInk: "#ffffff",
    blossom: "#b83a73", onBlossom: "#ffffff", blossomDeep: "#7a2149", blossomSoft: "#f6d3e2", note: "#fbe3ee",
    skyDeep: "#2d6aad", skyPhoto: "#cfdff0", lilac: "#b9b4e0", line: "#7088a5", hairline: "#dbe5f1",
    dot: "transparent", shadowPaper: "0 12px 32px rgba(27, 39, 56, 0.16)",
    ok: "#1f7a55", warning: "#8f5400", error: "#c0393b",
  },
  // SkyColors.dark, with its see-through accentSoft laid over paper so text on it can be checked;
  // skyDeep, line, ok and warning, which the client has no colours for, are Flover night's.
  myntraNight: {
    sky: "#0f1622", paper: "#18212e", ink: "#e8eff8", inkMuted: "#c0cddd", onInk: "#0f1622",
    blossom: "#f08bb6", onBlossom: "#2a0d1b", blossomDeep: "#f08bb6", blossomSoft: "#433649", note: "#433649",
    skyDeep: "#8fbcf0", skyPhoto: "#26344a", lilac: "#8a85c2", line: "#647a99", hairline: "#26344a",
    dot: "transparent", shadowPaper: "0 6px 16px rgba(0, 0, 0, 0.45)",
    ok: "#64d6a0", warning: "#f2b866", error: "#ffb4ab",
  },
};

/** The Myntra client's sky (SkyColors in its lib/widgets/sky.dart). Colours are #rrggbb or #rrggbbaa. */
export interface Sky {
  /** Top to bottom, at 0, 30%, 62% and 100% of the window's height. */
  gradient: readonly [string, string, string, string];
  /** The soft, blurred ovals drifting across it. */
  clouds: readonly [string, string, string];
  /** Night only: a fine grid of dots and a sparser one of larger dots. */
  stars: readonly string[];
  /** The see-through card, its hairline edge and its shadow. */
  card: string;
  cardEdge: string;
  cardShadow: string;
}

export type SkyTheme = "myntraDay" | "myntraNight";

export const skies: Record<SkyTheme, Sky> = {
  myntraDay: {
    gradient: ["#b7cde6", "#cfdff0", "#e6eff8", "#f3e9f0"],
    clouds: ["#ffffff99", "#f8fbfe80", "#fbe3ee8c"],
    stars: [],
    card: "#f8fbfebf", cardEdge: "#ffffff99", cardShadow: "0 12px 32px #1b273814",
  },
  myntraNight: {
    gradient: ["#0f1622", "#111927", "#141d2b", "#1a1a28"],
    clouds: ["#26344a33", "#3a4c662e", "#5b335033"],
    stars: ["#3a4c66", "#5b3350"],
    card: "#18212ee6", cardEdge: "#26344a", cardShadow: "none",
  },
};

export function skyOf(name: ThemeName): Sky | null {
  return name === "myntraDay" || name === "myntraNight" ? skies[name] : null;
}

/** Where the client paints each cloud, as fractions of the window: centre, radii, and which colour. */
const cloudOvals = [
  { cx: 0.225, cy: 0.15, rx: 0.375, ry: 0.07, tone: 0 },
  { cx: 0.8, cy: 0.285, rx: 0.35, ry: 0.065, tone: 1 },
  { cx: 0.325, cy: 0.5, rx: 0.425, ry: 0.08, tone: 0 },
  { cx: 0.7, cy: 0.73, rx: 0.4, ry: 0.09, tone: 2 },
  { cx: 0.25, cy: 0.9, rx: 0.45, ry: 0.08, tone: 1 },
] as const;

/** Star grids as the client lays them out: spacing, offset of the first dot, dot radius (px). */
const starGrids = [
  { step: 46, x: 0, y: 0, r: 1 },
  { step: 78, x: 23, y: 31, r: 1.4 },
] as const;

const pct = (f: number) => `${String(Math.round(f * 1000) / 10)}%`;

/** SVG wants the alpha of #rrggbbaa as its own attribute. */
function svgFill(color: string): string {
  const alpha = color.length === 9 ? parseInt(color.slice(7), 16) / 255 : 1;
  const opacity = alpha < 1 ? ` fill-opacity="${String(Math.round(alpha * 1000) / 1000)}"` : "";
  return `fill="${color.slice(0, 7)}"${opacity}`;
}

/**
 * The sky as one still image for a CSS background: the gradient, the clouds blurred as the
 * client blurs them (σ 34px) and the stars, laid out against the size it is drawn at. The
 * browser rasterises it once per size, so nothing is recomputed while the page scrolls.
 */
export function skyImage(sky: Sky): string {
  const stops = [0, 0.3, 0.62, 1].map((at, i) => `<stop offset="${String(at)}" stop-color="${sky.gradient[i] ?? ""}"/>`).join("");
  const clouds = cloudOvals
    .map((c) => `<ellipse cx="${pct(c.cx)}" cy="${pct(c.cy)}" rx="${pct(c.rx)}" ry="${pct(c.ry)}" ${svgFill(sky.clouds[c.tone])}/>`)
    .join("");
  const grids = sky.stars.map((color, i) => {
    const g = starGrids[i];
    if (!g) return { pattern: "", rect: "" };
    const half = g.step / 2;
    return {
      pattern: `<pattern id="s${String(i)}" patternUnits="userSpaceOnUse" width="${String(g.step)}" height="${String(g.step)}" x="${String(g.x - half)}" y="${String(g.y - half)}"><circle cx="${String(half)}" cy="${String(half)}" r="${String(g.r)}" ${svgFill(color)}/></pattern>`,
      rect: `<rect width="100%" height="100%" fill="url(#s${String(i)})"/>`,
    };
  });
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg"><defs>` +
    `<linearGradient id="g" x1="0" y1="0" x2="0" y2="1">${stops}</linearGradient>` +
    `<filter id="b" filterUnits="userSpaceOnUse" x="0" y="0" width="100%" height="100%"><feGaussianBlur stdDeviation="34"/></filter>` +
    grids.map((g) => g.pattern).join("") +
    `</defs><rect width="100%" height="100%" fill="url(#g)"/><g filter="url(#b)">${clouds}</g>` +
    grids.map((g) => g.rect).join("") +
    `</svg>`;
  return `url("data:image/svg+xml,${encodeURIComponent(svg)}")`;
}

/** Body text uses the reader's own system fonts; only headings and numbers are bundled. */
const sans =
  '-apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans GB", "Microsoft YaHei", "Noto Sans CJK SC", "Noto Sans SC", "Segoe UI", system-ui, sans-serif';

export function themeConfig(name: ThemeName): ThemeConfig {
  const p = palettes[name];
  const dark = isDarkTheme(name);
  // A table is drawn on a card; under the Myntra sky it lets the see-through card show.
  const tableBg = skyOf(name) ? { colorBgContainer: "transparent" } : {};
  return {
    algorithm: dark ? theme.darkAlgorithm : theme.defaultAlgorithm,
    token: {
      fontFamily: sans,
      fontFamilyCode: '"SF Mono", Menlo, Consolas, "Liberation Mono", monospace',
      fontSize: 14,
      borderRadius: 6,
      borderRadiusLG: 6,
      borderRadiusSM: 4,
      controlHeight: 36,
      lineWidth: 1,
      wireframe: false,
      boxShadow: "none",
      boxShadowSecondary: p.shadowPaper,
      motionDurationMid: "0.18s",
      colorPrimary: p.ink,
      colorInfo: p.skyDeep,
      colorSuccess: p.ok,
      colorWarning: p.warning,
      colorError: p.error,
      colorLink: p.skyDeep,
      colorLinkHover: p.blossom,
      colorBgLayout: p.sky,
      colorBgContainer: p.paper,
      colorBgElevated: p.paper,
      colorBorder: p.line,
      colorBorderSecondary: p.hairline,
      colorText: p.ink,
      colorTextSecondary: p.inkMuted,
      colorTextTertiary: p.inkMuted,
      colorTextQuaternary: p.line,
      colorFillSecondary: p.skyPhoto,
      colorFillTertiary: p.hairline,
      colorFillQuaternary: p.hairline,
    },
    components: {
      Button: {
        borderRadius: 30, borderRadiusLG: 30, borderRadiusSM: 30,
        primaryColor: p.onInk, primaryShadow: "none", defaultShadow: "none", dangerShadow: "none",
        defaultBg: "transparent", defaultBorderColor: p.line,
      },
      Layout: { siderBg: "transparent", headerBg: "transparent", bodyBg: "transparent" },
      Menu: {
        itemBg: "transparent", activeBarBorderWidth: 0, itemBorderRadius: 30,
        itemSelectedBg: p.blossomSoft, itemSelectedColor: p.blossomDeep, itemHoverBg: p.hairline, itemColor: p.inkMuted,
      },
      Card: { headerFontSize: 24, headerBg: "transparent", colorBorderSecondary: "transparent" },
      Table: {
        headerBg: "transparent", headerColor: p.skyDeep, headerSplitColor: "transparent",
        borderColor: p.hairline, rowHoverBg: p.hairline, ...tableBg,
      },
      Switch: { colorPrimary: p.blossom, colorPrimaryHover: p.blossom },
      Progress: { defaultColor: p.blossom, remainingColor: p.hairline },
      Tag: { borderRadiusSM: 30, defaultBg: p.skyPhoto, defaultColor: p.ink },
      Segmented: { itemSelectedBg: p.blossomSoft, itemSelectedColor: p.blossomDeep, trackBg: p.hairline },
      Input: { borderRadius: 8 },
      InputNumber: { borderRadius: 8 },
      Select: { borderRadius: 8 },
      DatePicker: { borderRadius: 8 },
      Drawer: { colorBgElevated: p.paper },
      Modal: { contentBg: p.paper, headerBg: p.paper },
      Statistic: { contentFontSize: 44 },
      Badge: { colorSuccess: p.ok },
    },
  };
}

export function themeBackground(name: ThemeName): string {
  return palettes[name].sky;
}

/**
 * The palette as CSS custom properties: --sky, --paper, --ink-muted, ... A Myntra theme adds
 * --sky-image, --card, --card-edge and --card-shadow, which app.css uses for it alone.
 */
export function paletteVariables(name: ThemeName): Record<string, string> {
  const vars: Record<string, string> = {};
  for (const [k, v] of Object.entries(palettes[name]) as [string, string][]) {
    vars["--" + k.replace(/[A-Z]/g, (c) => "-" + c.toLowerCase())] = v;
  }
  const sky = skyOf(name);
  if (sky) {
    vars["--sky-image"] = skyImage(sky);
    vars["--card"] = sky.card;
    vars["--card-edge"] = sky.cardEdge;
    vars["--card-shadow"] = sky.cardShadow;
  }
  return vars;
}

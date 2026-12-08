import type { HostHealth, HostLevel } from "../api/schemas";
import type { Translate } from "../i18n/translate";
import type { MessageKey } from "../i18n/zh";
import { formatBytes } from "./format";

export type HostKind = "disk" | "memory" | "load";

/** One line of the overview's server card. */
export interface HostRow {
  key: string;
  label: string;
  /** null when the server could not take the reading. */
  value: string | null;
  level: HostLevel;
  /** What to do about it, while the level is not ok. */
  advice: MessageKey | null;
}

/** The level the server gave an item, ok when it raised no issue about it. */
export function itemLevel(h: HostHealth, kind: HostKind, target?: string): HostLevel {
  const issue = h.issues.find((i) => i.kind === kind && (target === undefined || i.target === target));
  return issue?.level ?? "ok";
}

const advice: Record<HostKind, MessageKey> = {
  disk: "host.advice.disk",
  memory: "host.advice.memory",
  load: "host.advice.load",
};

export function adviceKey(kind: HostKind, level: HostLevel): MessageKey | null {
  return level === "ok" ? null : advice[kind];
}

/** "3 天 4 小时": the two largest units, down to minutes. */
export function uptimeText(seconds: number, t: Translate): string {
  const minutes = Math.floor(seconds / 60);
  const days = Math.floor(minutes / 1440);
  const hours = Math.floor((minutes % 1440) / 60);
  if (days > 0) return `${t("host.days", { n: days })} ${t("host.hours", { n: hours })}`;
  if (hours > 0) return `${t("host.hours", { n: hours })} ${t("host.minutes", { n: minutes % 60 })}`;
  return t("host.minutes", { n: minutes });
}

/** part's share of whole, rounded down so it never reads better than it is: "4%", or "0.4%" below one per cent. */
export function freePercent(part: number, whole: number): string {
  if (whole <= 0) return "0%";
  const p = (part * 100) / whole;
  return p < 1 ? `${String(Math.floor(p * 10) / 10)}%` : `${String(Math.floor(p))}%`;
}

function loadValue(h: HostHealth, t: Translate): string | null {
  if (h.load?.length !== 3) return null;
  const [one, five, fifteen] = h.load.map((v) => v.toFixed(2));
  const numbers = { one: one ?? "", five: five ?? "", fifteen: fifteen ?? "" };
  return h.cpus ? t("host.loadValue", { ...numbers, cpus: h.cpus }) : `${numbers.one} / ${numbers.five} / ${numbers.fifteen}`;
}

function memoryValue(h: HostHealth, t: Translate): string | null {
  if (h.memTotal === undefined || h.memAvailable === undefined) return null;
  const memory = t("host.memoryValue", {
    available: formatBytes(h.memAvailable), percent: freePercent(h.memAvailable, h.memTotal), total: formatBytes(h.memTotal),
  });
  if (h.swapTotal === undefined) return memory;
  const swap = h.swapTotal === 0
    ? t("host.noSwap")
    : t("host.swap", { free: formatBytes(h.swapFree ?? 0), total: formatBytes(h.swapTotal) });
  return `${memory} · ${swap}`;
}

/** The card's lines: uptime, load, memory, then each disk. */
export function hostRows(h: HostHealth, t: Translate): HostRow[] {
  const loadLevel = itemLevel(h, "load");
  const memoryLevel = itemLevel(h, "memory");
  const rows: HostRow[] = [
    {
      key: "uptime", label: t("host.uptime"), level: "ok", advice: null,
      value: h.uptimeSec === undefined ? null : uptimeText(h.uptimeSec, t),
    },
    { key: "load", label: t("host.load"), value: loadValue(h, t), level: loadLevel, advice: adviceKey("load", loadLevel) },
    { key: "memory", label: t("host.memory"), value: memoryValue(h, t), level: memoryLevel, advice: adviceKey("memory", memoryLevel) },
  ];
  const disks = h.disks ?? [];
  if (disks.length === 0) rows.push({ key: "disk", label: t("host.disks"), value: null, level: "ok", advice: null });
  for (const d of disks) {
    const level = itemLevel(h, "disk", d.mount);
    rows.push({
      key: `disk:${d.mount}`,
      label: t("host.disk", { mount: d.mount }),
      value: t("host.diskValue", { free: formatBytes(d.free), percent: freePercent(d.free, d.total), total: formatBytes(d.total) }),
      level,
      advice: adviceKey("disk", level),
    });
  }
  return rows;
}

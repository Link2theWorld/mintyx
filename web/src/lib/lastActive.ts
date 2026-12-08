import dayjs from "dayjs";
import "dayjs/locale/en";
import "dayjs/locale/zh-cn";
import relativeTime from "dayjs/plugin/relativeTime";
import { makeTranslate, type Lang } from "../i18n/translate";

dayjs.extend(relativeTime);

/** Closer than this reads as just now: traffic is collected every 30 s, so the time is no finer. */
const JUST_NOW_MS = 60_000;

/** iso in milliseconds; null for a visitor never active, or a time that does not parse. */
function activeMs(iso: string | null | undefined): number | null {
  if (!iso) return null;
  const ms = Date.parse(iso);
  return Number.isNaN(ms) ? null : ms;
}

/**
 * How long before now the visitor was last active, in lang whatever dayjs's global locale is:
 * never for null or absent; just now under a minute, or ahead of this browser's clock; otherwise
 * "3 分钟前" / "3 minutes ago". A time that does not parse is shown as it came.
 */
export function lastActiveLabel(iso: string | null | undefined, now: Date, lang: Lang): string {
  const t = makeTranslate(lang);
  if (!iso) return t("clients.lastActive.never");
  const at = activeMs(iso);
  if (at === null) return iso;
  if (now.getTime() - at < JUST_NOW_MS) return t("clients.lastActive.justNow");
  return dayjs(at).locale(lang === "zh" ? "zh-cn" : "en").from(now);
}

/**
 * Compares two visitors' last activity, earlier first, for a table sorted in order. Visitors never
 * active (or whose time does not parse) go last either way: the table flips the result to sort
 * descending, so they get the opposite sign then.
 */
export function compareLastActive(a: string | null | undefined, b: string | null | undefined, order?: "ascend" | "descend" | null): number {
  const x = activeMs(a);
  const y = activeMs(b);
  if (x !== null && y !== null) return x - y;
  if (x === y) return 0;
  const last = order === "descend" ? -1 : 1;
  return x === null ? last : -last;
}

import dayjs from "dayjs";
import { describe, expect, it } from "vitest";
import { compareLastActive, lastActiveLabel } from "./lastActive";

const now = new Date("2026-12-08T12:00:00Z");
const MIN = 60_000;
const HOUR = 60 * MIN;
const DAY = 24 * HOUR;
const ago = (ms: number) => new Date(now.getTime() - ms).toISOString();

describe("lastActiveLabel", () => {
  it.each([
    [null, "从未", "never"],
    [undefined, "从未", "never"],
    [ago(0), "刚才", "just now"],
    [ago(59_000), "刚才", "just now"],
    // The browser's clock may be behind the panel's.
    [ago(-5 * MIN), "刚才", "just now"],
    [ago(MIN), "1 分钟前", "a minute ago"],
    [ago(3 * MIN), "3 分钟前", "3 minutes ago"],
    [ago(5 * HOUR), "5 小时前", "5 hours ago"],
    [ago(5 * DAY), "5 天前", "5 days ago"],
    [ago(60 * DAY), "2 个月前", "2 months ago"],
  ])("%s → %s / %s", (iso, zh, en) => {
    expect(lastActiveLabel(iso, now, "zh")).toBe(zh);
    expect(lastActiveLabel(iso, now, "en")).toBe(en);
  });

  it("speaks the language it is given, not dayjs's global locale", () => {
    // The provider switches dayjs's locale only after the render that changed the language.
    const global = dayjs.locale();
    dayjs.locale("zh-cn");
    try {
      expect(lastActiveLabel(ago(3 * MIN), now, "en")).toBe("3 minutes ago");
    } finally {
      dayjs.locale(global);
    }
    expect(lastActiveLabel(ago(3 * MIN), now, "zh")).toBe("3 分钟前");
  });

  it("shows a time it cannot read as it came", () => {
    expect(lastActiveLabel("soon", now, "en")).toBe("soon");
  });
});

describe("compareLastActive", () => {
  const rows = [ago(5 * MIN), null, ago(DAY), undefined, "soon", ago(0)].map((at) => ({ at }));
  // Like the table: rows, with the result flipped to sort descending.
  const sorted = (order: "ascend" | "descend") =>
    [...rows].sort((a, b) => (order === "descend" ? -1 : 1) * compareLastActive(a.at, b.at, order)).map((r) => r.at);

  it("keeps visitors never active last, whichever way it sorts", () => {
    expect(sorted("descend")).toEqual([ago(0), ago(5 * MIN), ago(DAY), null, undefined, "soon"]);
    expect(sorted("ascend")).toEqual([ago(DAY), ago(5 * MIN), ago(0), null, undefined, "soon"]);
  });

  it("compares times, not strings", () => {
    // The panel leaves trailing zeros off the fraction, so the strings differ in width.
    expect(compareLastActive("2026-12-08T03:04:30Z", "2026-12-08T03:04:30.5Z", "ascend")).toBeLessThan(0);
  });
});

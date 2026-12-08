import { describe, expect, it } from "vitest";
import { hostHealthSchema, type HostHealth } from "../api/schemas";
import { makeTranslate } from "../i18n/translate";
import { adviceKey, freePercent, hostRows, itemLevel, uptimeText } from "./hostHealth";

const zh = makeTranslate("zh");
const en = makeTranslate("en");
const GiB = 1024 ** 3;
const MiB = 1024 ** 2;

const health = (over: Partial<HostHealth> = {}): HostHealth => ({
  uptimeSec: 93_784, load: [0.2, 0.15, 0.1], cpus: 2,
  memTotal: 2 * GiB, memAvailable: GiB, swapTotal: 0, swapFree: 0,
  disks: [{ mount: "/", total: 20 * GiB, free: 12 * GiB }],
  level: "ok", issues: [], ...over,
});

describe("hostHealthSchema", () => {
  it("accepts a report with readings missing, as from a container that hides /proc/meminfo", () => {
    const parsed = hostHealthSchema.parse({ cpus: 2, level: "ok", issues: [] });
    expect(parsed.memTotal).toBeUndefined();
    expect(parsed.disks).toBeUndefined();
    expect(hostHealthSchema.parse({}).issues).toEqual([]);
  });
});

describe("itemLevel", () => {
  const h = health({
    issues: [{ kind: "disk", level: "danger", target: "/" }, { kind: "load", level: "warn" }],
  });
  it("reads each item's level from the issues", () => {
    expect(itemLevel(h, "disk", "/")).toBe("danger");
    expect(itemLevel(h, "disk", "/srv")).toBe("ok");
    expect(itemLevel(h, "load")).toBe("warn");
    expect(itemLevel(h, "memory")).toBe("ok");
  });
  it("gives advice whenever an item is not ok", () => {
    expect(adviceKey("disk", "danger")).toBe("host.advice.disk");
    expect(adviceKey("load", "warn")).toBe("host.advice.load");
    expect(adviceKey("memory", "ok")).toBeNull();
  });
});

describe("uptimeText", () => {
  it.each([
    [59, "0 分钟", "0 min"],
    [3_599, "59 分钟", "59 min"],
    [3_600 * 5 + 60 * 7, "5 小时 7 分钟", "5 h 7 min"],
    [93_784, "1 天 2 小时", "1 d 2 h"],
    [86_400 * 400, "400 天 0 小时", "400 d 0 h"],
  ])("%i seconds", (seconds, wantZh, wantEn) => {
    expect(uptimeText(seconds, zh)).toBe(wantZh);
    expect(uptimeText(seconds, en)).toBe(wantEn);
  });
});

describe("freePercent", () => {
  it.each([
    [4, 100, "4%"],
    [4.99, 100, "4%"],
    [0.41, 100, "0.4%"],
    [0, 100, "0%"],
    [5, 0, "0%"],
    [100, 100, "100%"],
  ])("%f of %f", (part, whole, want) => {
    expect(freePercent(part, whole)).toBe(want);
  });
});

describe("hostRows", () => {
  it("writes each reading out", () => {
    expect(hostRows(health(), zh).map((r) => [r.label, r.value])).toEqual([
      ["开机时长", "1 天 2 小时"],
      ["负载（1、5、15 分钟）", "0.20 / 0.15 / 0.10，共 2 核"],
      ["内存", "可用 1 GB（50%），共 2 GB · 没有交换分区"],
      ["磁盘 /", "剩 12 GB（60%），共 20 GB"],
    ]);
    const swap = hostRows(health({ swapTotal: GiB, swapFree: 768 * MiB }), en)[2];
    expect(swap?.value).toBe("1 GB available (50%) of 2 GB · swap 768 MB free of 1 GB");
  });

  it("marks what the server judged, with what to do", () => {
    const rows = hostRows(health({
      disks: [{ mount: "/", total: 20 * GiB, free: 800 * MiB }, { mount: "/srv", total: 100 * GiB, free: 60 * GiB }],
      memAvailable: 200 * MiB,
      issues: [{ kind: "disk", level: "danger", target: "/" }, { kind: "memory", level: "warn" }],
    }), en);
    expect(rows.map((r) => [r.key, r.level, r.advice])).toEqual([
      ["uptime", "ok", null],
      ["load", "ok", null],
      ["memory", "warn", "host.advice.memory"],
      ["disk:/", "danger", "host.advice.disk"],
      ["disk:/srv", "ok", null],
    ]);
    expect(rows[3]?.value).toBe("800 MB free (3%) of 20 GB");
  });

  it("leaves a reading the server could not take empty instead of failing", () => {
    const rows = hostRows(hostHealthSchema.parse({ cpus: 2, level: "ok", issues: [] }), en);
    expect(rows.map((r) => [r.label, r.value])).toEqual([
      ["Uptime", null],
      ["Load (1, 5, 15 min)", null],
      ["Memory", null],
      ["Disks", null],
    ]);
    // Without MemAvailable, as on old kernels, memory is not judged, so it is not shown either.
    expect(hostRows(health({ memAvailable: undefined }), en)[2]?.value).toBeNull();
    // Without the CPU count the averages still show.
    expect(hostRows(health({ cpus: undefined }), en)[1]?.value).toBe("0.20 / 0.15 / 0.10");
  });
});

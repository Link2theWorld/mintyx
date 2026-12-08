import { screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import type { HostHealth } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { HostHealthCard } from "./HostHealthCard";

const GiB = 1024 ** 3;
const MiB = 1024 ** 2;

const health = (over: Partial<HostHealth> = {}): HostHealth => ({
  uptimeSec: 93_784, load: [0.2, 0.15, 0.1], cpus: 2,
  memTotal: 2 * GiB, memAvailable: GiB, swapTotal: 0, swapFree: 0,
  disks: [{ mount: "/", total: 20 * GiB, free: 12 * GiB }],
  level: "ok", issues: [], ...over,
});

function renderCard(body: unknown) {
  localStorage.setItem(LANG_KEY, "en");
  fakeApi({ "GET /api/host/health": { body } });
  renderWithProviders(<HostHealthCard />);
}

/** The Typography.Text a value is written in: antd marks warning and danger with these classes. */
const textOf = (text: string) => screen.getByText(text).closest(".ant-typography");

describe("HostHealthCard", () => {
  it("shows the numbers alone while everything is fine", async () => {
    renderCard(health());
    expect(await screen.findByText("1 d 2 h")).toBeInTheDocument();
    expect(screen.getByText("0.20 / 0.15 / 0.10 on 2 CPUs")).toBeInTheDocument();
    expect(screen.getByText("1 GB available (50%) of 2 GB · no swap")).toBeInTheDocument();
    expect(screen.getByText("Disk /")).toBeInTheDocument();
    const disk = textOf("12 GB free (60%) of 20 GB");
    expect(disk).not.toHaveClass("ant-typography-warning");
    expect(disk).not.toHaveClass("ant-typography-danger");
    expect(screen.queryByText(/journalctl/)).toBeNull();
    expect(screen.queryByText(/htop/)).toBeNull();
  });

  it("marks a warning in yellow with what to do", async () => {
    renderCard(health({
      load: [6, 5.5, 4.5], memAvailable: 200 * MiB,
      level: "warn", issues: [{ kind: "memory", level: "warn" }, { kind: "load", level: "warn" }],
    }));
    expect(await screen.findByText("6.00 / 5.50 / 4.50 on 2 CPUs")).toHaveClass("ant-typography-warning");
    expect(textOf("200 MB available (9%) of 2 GB · no swap")).toHaveClass("ant-typography-warning");
    expect(screen.getByText(/to see which process uses the CPU/)).toBeInTheDocument();
    expect(screen.getByText(/to see which process uses the memory; if it keeps running short, add swap/)).toBeInTheDocument();
    expect(screen.queryByText(/journalctl/)).toBeNull();
  });

  it("marks a disk running out in red with how to free space", async () => {
    renderCard(health({
      disks: [{ mount: "/", total: 20 * GiB, free: 800 * MiB }, { mount: "/srv/data", total: 100 * GiB, free: 60 * GiB }],
      level: "danger", issues: [{ kind: "disk", level: "danger", target: "/" }],
    }));
    expect(await screen.findByText("800 MB free (3%) of 20 GB")).toHaveClass("ant-typography-danger");
    expect(screen.getByText(/journalctl --vacuum-size=200M trims the system logs and apt-get clean/)).toBeInTheDocument();
    // The other disk is fine and says so plainly.
    expect(screen.getByText("Disk /srv/data")).toBeInTheDocument();
    expect(textOf("60 GB free (60%) of 100 GB")).not.toHaveClass("ant-typography-danger");
    expect(screen.getAllByText(/journalctl/)).toHaveLength(1);
  });

  it("says a reading is unavailable rather than failing when the server could not take it", async () => {
    renderCard({ uptimeSec: 3_600, cpus: 2, level: "ok", issues: [] });
    expect(await screen.findByText("1 h 0 min")).toBeInTheDocument();
    expect(screen.getAllByText("Unavailable")).toHaveLength(3); // load, memory and disks
    expect(screen.getByText("Memory")).toBeInTheDocument();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  it("shows why a host alert email failed", async () => {
    renderCard(health({ alertError: "dial tcp 192.0.2.25:587: connection refused" }));
    expect(await screen.findByText(/A host alert email couldn't be sent .*connection refused/)).toBeInTheDocument();
  });
});

import { act, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";
import { api } from "../api/client";
import type { Engine, Line, LineDraft, LineSaved, Region } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { renderWithProviders } from "../test/render";
import { LinesPage, REGION_KEY } from "./LinesPage";

const siteFor = (region?: Region) => (region ? `www.${region}.example` : "www.campus.example");

function draftFor(region?: Region): LineDraft {
  const site = siteFor(region);
  return {
    protocol: "vless-reality", name: "REALITY 443", port: 443, enabled: true, host: "",
    reality: { publicKey: "", shortId: "ab12", serverName: site, target: `${site}:443` },
  };
}

/** The cover sites are tags in a select, not the text of an input. */
const coverSites = () => screen.getByLabelText("Cover website").closest(".ant-select");

async function openNewLine() {
  localStorage.setItem(LANG_KEY, "en");
  vi.spyOn(api, "lines").mockResolvedValue([]);
  const lineDraft = vi.spyOn(api, "lineDraft").mockImplementation((_protocol, region) => Promise.resolve(draftFor(region)));
  renderWithProviders(<LinesPage />);
  await userEvent.click(await screen.findByRole("button", { name: /New line/ }));
  await screen.findByLabelText("Cover website");
  return lineDraft;
}

describe("new line server region", () => {
  it("re-requests the draft for the picked region, keeping what was typed", async () => {
    const lineDraft = await openNewLine();
    expect(lineDraft.mock.calls).toEqual([["vless-reality", undefined]]);
    expect(coverSites()).toHaveTextContent("www.campus.example");

    const name = screen.getByLabelText("Name");
    await userEvent.clear(name);
    await userEvent.type(name, "My Tokyo box");
    await userEvent.click(screen.getByRole("combobox", { name: "Server region" }));
    await userEvent.click(await screen.findByText("Japan"));

    await waitFor(() => expect(coverSites()).toHaveTextContent("www.jp.example"));
    expect(screen.getByLabelText("Forward target")).toHaveValue("www.jp.example:443");
    expect(lineDraft.mock.calls[1]).toEqual(["vless-reality", "jp"]);
    // A form remounted for the new draft would have reset the name to the draft's.
    expect(screen.getByLabelText("Name")).toHaveValue("My Tokyo box");
    expect(localStorage.getItem(REGION_KEY)).toBe("jp");
  });

  it.each([
    ["a remembered region", "kr", "kr"],
    ["a stored value that is no longer a region", "mars", undefined],
  ])("starts from %s", async (_name, stored, want) => {
    localStorage.setItem(REGION_KEY, stored);
    const lineDraft = await openNewLine();
    expect(lineDraft.mock.calls).toEqual([["vless-reality", want]]);
    expect(coverSites()).toHaveTextContent(siteFor(want as Region | undefined));
  });
});

describe("line editor saves", () => {
  it.each([false, true])("keeps a newer editor open when an older save finishes (newer save pending: %s)", async (saveBeta) => {
    localStorage.setItem(LANG_KEY, "en");
    const line = (id: number, name: string): Line => ({
      id, name, protocol: "hysteria2", port: 8443 + id, enabled: true, host: "", createdAt: "", exitId: null,
      hysteria2: { domain: "hy.example.com", certFile: "/c", keyFile: "/k", obfsPassword: "" },
    });
    vi.spyOn(api, "lines").mockResolvedValue([line(1, "Alpha"), line(2, "Beta")]);
    let finishAlpha!: (saved: LineSaved) => void;
    let finishBeta!: (saved: LineSaved) => void;
    const alpha = new Promise<LineSaved>((resolve) => { finishAlpha = resolve; });
    const beta = new Promise<LineSaved>((resolve) => { finishBeta = resolve; });
    const update = vi.spyOn(api, "updateLine").mockImplementation((id) => id === 1 ? alpha : beta);
    renderWithProviders(<LinesPage />);

    await userEvent.click(await screen.findByRole("button", { name: "Edit Alpha" }));
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(update).toHaveBeenCalledWith(1, expect.objectContaining({ name: "Alpha" }));
    await userEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await userEvent.click(screen.getByRole("button", { name: "Edit Beta" }));
    await userEvent.type(screen.getByLabelText("Name"), " draft");
    if (saveBeta) {
      await userEvent.click(screen.getByRole("button", { name: "Save" }));
      expect(update).toHaveBeenCalledWith(2, expect.objectContaining({ name: "Beta draft" }));
    }

    await act(async () => { finishAlpha({}); await alpha; });
    expect(await screen.findByText("Saved")).toBeInTheDocument();
    expect(screen.getByLabelText("Name")).toHaveValue("Beta draft");
    if (saveBeta) {
      expect(screen.getByRole("button", { name: /loading.*Save/ })).toBeInTheDocument();
      await act(async () => { finishBeta({}); await beta; });
      expect(screen.queryByLabelText("Name")).not.toBeInTheDocument();
    }
  });

  it("closes an editor reopened on the same line while it saved, which holds the old values", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const alpha: Line = {
      id: 1, name: "Alpha", protocol: "hysteria2", port: 8444, enabled: true, host: "", createdAt: "", exitId: null,
      hysteria2: { domain: "hy.example.com", certFile: "/c", keyFile: "/k", obfsPassword: "" },
    };
    vi.spyOn(api, "lines").mockResolvedValue([alpha]);
    let finish!: (saved: LineSaved) => void;
    const saving = new Promise<LineSaved>((resolve) => { finish = resolve; });
    const update = vi.spyOn(api, "updateLine").mockReturnValue(saving);
    renderWithProviders(<LinesPage />);

    await userEvent.click(await screen.findByRole("button", { name: "Edit Alpha" }));
    await userEvent.clear(screen.getByLabelText("Name"));
    await userEvent.type(screen.getByLabelText("Name"), "Renamed");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(update).toHaveBeenCalledWith(1, expect.objectContaining({ name: "Renamed" }));
    await userEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await userEvent.click(screen.getByRole("button", { name: "Edit Alpha" }));
    expect(screen.getByLabelText("Name")).toHaveValue("Alpha");

    await act(async () => { finish({}); await saving; });
    expect(await screen.findByText("Saved")).toBeInTheDocument();
    await waitFor(() => expect(screen.queryByLabelText("Name")).not.toBeInTheDocument());
    expect(update).toHaveBeenCalledTimes(1);
  });
});

describe("lines the firewall may not let in", () => {
  const line = (id: number, name: string, extra: Partial<Line>): Line => ({
    id, name, protocol: "hysteria2", port: 8443, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z", exitId: null,
    hysteria2: { domain: "hy.example.com", certFile: "/c", keyFile: "/k", obfsPassword: "" }, ...extra,
  } as Line);

  it("asks to open the port by hand when the panel knows no firewall", async () => {
    localStorage.setItem(LANG_KEY, "en");
    vi.spyOn(api, "lines").mockResolvedValue([
      line(1, "hy2", { firewall: "unknown" }),
      line(2, "off", { firewall: "unknown", enabled: false, port: 9443 }),
    ]);
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText("Open 8443/udp yourself")).toBeInTheDocument();
    expect(screen.getByRole("alert")).toHaveTextContent("found no firewall it knows");
    expect(screen.getByRole("alert")).toHaveTextContent("open these yourself: 8443/udp.");
    // A disabled line listens on nothing yet.
    expect(screen.queryByText("Open 9443/udp yourself")).not.toBeInTheDocument();
  });

  it("names the ports ufw or firewalld does not let in", async () => {
    localStorage.setItem(LANG_KEY, "en");
    vi.spyOn(api, "lines").mockResolvedValue([
      line(1, "hy2", { firewall: "closed" }),
      {
        id: 2, name: "reality", protocol: "vless-reality", port: 443, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z",
        exitId: null, firewall: "open", reality: { publicKey: "pk", shortId: "ab", serverName: "a.example", target: "a.example:443" },
      },
    ]);
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText("Open 8443/udp yourself")).toBeInTheDocument();
    expect(screen.getByRole("alert")).toHaveTextContent("does not let these ports in: 8443/udp");
    expect(screen.queryByText("Open 443/tcp yourself")).not.toBeInTheDocument();
  });
});

describe("a Naive line behind a REALITY line", () => {
  const lines = (frontOn: boolean): Line[] => [
    {
      id: 1, name: "front", protocol: "vless-reality", port: 443, enabled: frontOn, host: "", createdAt: "2026-01-01T00:00:00Z",
      exitId: null, firewall: "open",
      reality: { publicKey: "pk", shortId: "ab", serverName: "n.example.com", target: "127.0.0.1:18443", targetLineId: 2 },
    },
    {
      id: 2, name: "naive", protocol: "naive", port: 18443, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z", exitId: null,
      naive: { domain: "n.example.com", certFile: "/c", keyFile: "/k", cover: "", frontLineId: 1 },
    },
  ];

  it("says which port it is reached on, and that it listens on this server only", async () => {
    localStorage.setItem(LANG_KEY, "en");
    vi.spyOn(api, "lines").mockResolvedValue(lines(true));
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText("Reached through REALITY line “front” on port 443")).toBeInTheDocument();
    expect(screen.getByText("127.0.0.1:18443")).toBeInTheDocument();
    expect(screen.queryByText(/yourself/)).not.toBeInTheDocument();
  });

  it("warns when that REALITY line is off", async () => {
    localStorage.setItem(LANG_KEY, "en");
    vi.spyOn(api, "lines").mockResolvedValue(lines(false));
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText("REALITY line “front” is off, so this line can't be reached")).toBeInTheDocument();
  });
});

describe("forward lines", () => {
  it("show where they forward to, and the port on their own network", async () => {
    localStorage.setItem(LANG_KEY, "en");
    vi.spyOn(api, "lines").mockResolvedValue([
      {
        id: 3, name: "office", protocol: "forward", port: 13389, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z",
        exitId: null, firewall: "unknown", forward: { host: "2001:db8::20", port: 3389, network: "udp", sources: ["203.0.113.0/24", "198.51.100.7"] },
      },
    ]);
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText("→ [2001:db8::20]:3389/udp")).toBeInTheDocument();
    expect(screen.getByText("2 sources only")).toBeInTheDocument();
    expect(screen.getByText("Open 13389/udp yourself")).toBeInTheDocument();
  });
});

describe("a Naive cover site behind a CDN", () => {
  it("is reported after the save", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const naive: Line = {
      id: 4, name: "naive", protocol: "naive", port: 8443, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z",
      exitId: null, firewall: "open", naive: { domain: "n.example.com", certFile: "/c", keyFile: "/k", cover: "https://www.cf.example" },
    };
    vi.spyOn(api, "lines").mockResolvedValue([naive]);
    const update = vi.spyOn(api, "updateLine").mockResolvedValue({ coverCdn: "Cloudflare" });
    renderWithProviders(<LinesPage />);
    await userEvent.click(await screen.findByRole("button", { name: "Edit naive" }));
    await userEvent.click(await screen.findByRole("button", { name: "Save" }));
    await waitFor(() => expect(update).toHaveBeenCalled());
    expect(await screen.findByText(/The cover site is behind Cloudflare/)).toBeInTheDocument();
  });
});

describe("a REALITY line that handed probes to a website on this server", () => {
  it("offers that website as the cover of the Naive line it now hands them to", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const reality: Line = {
      id: 1, name: "front", protocol: "vless-reality", port: 443, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z",
      exitId: null, firewall: "open",
      reality: { publicKey: "pk", shortId: "ab", serverName: "n.example.com", target: "127.0.0.1:9443" },
    };
    const naive: Line = {
      id: 2, name: "naive", protocol: "naive", port: 18443, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z",
      exitId: null, firewall: "open", naive: { domain: "n.example.com", certFile: "/c", keyFile: "/k", cover: "" },
    };
    vi.spyOn(api, "lines").mockResolvedValue([reality, naive]);
    const update = vi.spyOn(api, "updateLine").mockResolvedValue({});
    renderWithProviders(<LinesPage />);
    await userEvent.click(await screen.findByRole("button", { name: "Edit front" }));
    await userEvent.click(await screen.findByRole("combobox", { name: "Pass unrecognised connections to" }));
    await userEvent.click(await screen.findByText("Naive line “naive” on this server (n.example.com)"));
    expect(screen.getByText("The current target 127.0.0.1:9443 will be gone from port 443. Make it the cover website of the Naive line “naive”?")).toBeInTheDocument();

    await userEvent.click(screen.getByRole("button", { name: "Use as cover website" }));
    await waitFor(() => expect(update).toHaveBeenCalledWith(2, {
      protocol: "naive", name: "naive", port: 18443, enabled: true, host: "",
      naive: { domain: "n.example.com", certFile: "/c", keyFile: "/k", cover: "https://127.0.0.1:9443" },
    }));
    expect(await screen.findByText("https://127.0.0.1:9443 is now the cover website of “naive”")).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Use as cover website" })).not.toBeInTheDocument();
    // The REALITY line itself is saved only with the form.
    expect(update).toHaveBeenCalledTimes(1);
  });
});

describe("lines whose certificate the panel keeps", () => {
  it("show when it expires, or why renewing it failed", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const naive: Line = {
      id: 1, name: "Naive", protocol: "naive", port: 8443, enabled: true, host: "", createdAt: "", exitId: null,
      naive: { domain: "n.example.com", certFile: "/c", keyFile: "/k", cover: "", autoCert: true, certExpiresAt: "2027-03-01T12:00:00Z" },
    };
    const hy2: Line = {
      id: 2, name: "UDP", protocol: "hysteria2", port: 443, enabled: true, host: "", createdAt: "", exitId: null,
      hysteria2: { domain: "n.example.com", certFile: "/c", keyFile: "/k", obfsPassword: "", autoCert: true, certProblem: "port 80 is closed" },
    };
    vi.spyOn(api, "lines").mockResolvedValue([naive, hy2]);
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText(/Certificate renews itself/)).toHaveTextContent("Certificate renews itself · expires 2027-03-01");
    expect(screen.getByText("Certificate renewal failed: port 80 is closed")).toBeInTheDocument();
  });
});

describe("a line that shows websites visitors' real latency", () => {
  const line = (matchRtt: boolean): Line => ({
    id: 1, name: "landing", protocol: "shadowsocks", port: 23456, enabled: true, host: "", createdAt: "", exitId: null, firewall: "open",
    shadowsocks: { method: "2022-blake3-aes-128-gcm", matchRtt },
  });
  const engine = (rtt: Partial<NonNullable<Engine["rtt"]>>): Engine => ({
    running: true, pid: 1, startedAt: null, lastExit: "", restarts: 0, version: "26.11.9", binaryFound: true, naive: null,
    rtt: { xray: true, caddy: false, wanted: true, interfaces: ["eth0"], problem: "", detail: "", connections: 0, ...rtt },
  });

  it.each([
    ["an official Xray", { xray: false }, "The Xray on this server cannot do this yet"],
    ["an old kernel", { problem: "unsupported" as const }, "this takes Linux 6.1 or later"],
    ["IPv6 through a tunnel", { problem: "interface" as const }, "such as a tunnel for IPv6"],
    ["a traffic shaper", { problem: "conflict" as const }, "such as a traffic shaper, is in the way"],
    ["a container", { problem: "refused" as const }, "The kernel would not take it"],
  ])("says why it does not with %s", async (_name, rtt, why) => {
    localStorage.setItem(LANG_KEY, "en");
    vi.spyOn(api, "lines").mockResolvedValue([line(true)]);
    vi.spyOn(api, "engine").mockResolvedValue(engine(rtt));
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText(new RegExp(`has no effect, or not for every website.*${why}`))).toBeInTheDocument();
  });

  it("has nothing to say while it works, and asks nothing for a line without it", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const lines = vi.spyOn(api, "lines").mockResolvedValue([line(true)]);
    const asked = vi.spyOn(api, "engine").mockResolvedValue(engine({}));
    const page = renderWithProviders(<LinesPage />);
    await waitFor(() => expect(asked).toHaveBeenCalled());
    expect(await screen.findByText("landing")).toBeInTheDocument();
    expect(screen.queryByRole("alert")).toBeNull();
    page.unmount();

    asked.mockClear();
    lines.mockResolvedValue([line(false)]);
    renderWithProviders(<LinesPage />);
    expect(await screen.findByText("landing")).toBeInTheDocument();
    expect(asked).not.toHaveBeenCalled();
  });
});

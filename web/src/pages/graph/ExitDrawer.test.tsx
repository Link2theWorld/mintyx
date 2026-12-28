import { cleanup, fireEvent, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";
import { noSockopt, type Exit } from "../../api/schemas";
import { LANG_KEY } from "../../i18n/I18nProvider";
import { fakeApi } from "../../test/fakeApi";
import { renderWithProviders } from "../../test/render";
import { ExitDrawer } from "./ExitDrawer";
import { exitValues, parseReserved, splitList, tcpTunable, toExitInput } from "./exitForm";

const pub = "bmB2L3dCR1ZyU3dzRlE2VmpNeDhVWmJtTlpRV3NTb0Q=";
const priv = "+//7//v/+//7//v/+//7//v/+//7//v/+//7//v/+/8=";

const base = { network: "", security: "none", serverName: "", flow: "", method: "", auth: false, obfs: false, pinned: false, plaintext: false };

const warp: Exit = {
  id: 4, name: "WARP", region: "", nextId: null, createdAt: "2026-01-01T00:00:00Z",
  summary: {
    ...base, protocol: "wireguard", host: "162.159.192.1", port: 2408, udp: true,
    wireguard: { addresses: ["172.16.0.2/32"], peerPublicKey: pub, preSharedKey: true, reserved: [1, 2, 3], mtu: 1280, keepAlive: 0, endpointName: "engage.example" },
  },
  sockopt: noSockopt,
};

const ss: Exit = {
  id: 5, name: "Osaka", region: "jp", nextId: null, createdAt: "2026-01-01T00:00:00Z",
  summary: { ...base, protocol: "shadowsocks", host: "203.0.113.9", port: 8388, method: "2022-blake3-aes-128-gcm", udp: false },
  sockopt: { tcpFastOpen: false, keepAliveIdle: 30, keepAliveInterval: 0, congestion: "bbr", sendRtt: false },
};

const created = (body: unknown) => ({ status: 201, body: { ...warp, id: 9, ...(body as object) } });

function renderDrawer(exit: Exit | null, routes: Parameters<typeof fakeApi>[0] = {}) {
  localStorage.setItem(LANG_KEY, "en");
  const calls = fakeApi({ "GET /api/exits": { body: { exits: [] } }, "GET /api/lines": { body: { lines: [] } }, ...routes });
  renderWithProviders(<ExitDrawer open exit={exit} onClose={() => undefined} />);
  return calls;
}

describe("exit form values", () => {
  it("reads WARP's reserved bytes in every form people paste them", () => {
    expect(parseReserved("")).toEqual([]);
    expect(parseReserved(" 12, 34,56 ")).toEqual([12, 34, 56]);
    expect(parseReserved("[0, 255, 7]")).toEqual([0, 255, 7]);
    expect(parseReserved("DAeA")).toEqual([12, 7, 128]);
    expect(parseReserved("1,2")).toBeNull();
    expect(parseReserved("1,2,256")).toBeNull();
    expect(splitList("172.16.0.2/32\n 2606:4700::1/128, ")).toEqual(["172.16.0.2/32", "2606:4700::1/128"]);
  });

  it("sends WireGuard settings only when they changed, and keeps the stored keys", () => {
    const v = exitValues(warp);
    expect(v.wgEndpoint).toBe("engage.example:2408");
    expect(toExitInput({ ...v, name: "WARP 2" }, "wireguard", warp, () => false)).toEqual({ name: "WARP 2", region: "" });
    const edited = toExitInput({ ...v, wgMtu: null }, "wireguard", warp, () => true);
    expect(edited.wireguard).toEqual({ privateKey: "", addresses: ["172.16.0.2/32"], peerPublicKey: pub, endpoint: "engage.example:2408", reserved: [1, 2, 3], mtu: 0, keepAlive: 0 });
    expect(toExitInput({ ...v, wgRemovePsk: true }, "wireguard", warp, () => true).wireguard?.preSharedKey).toBe("");
    // Turning it into another kind sends that kind whole.
    expect(toExitInput({ ...v, frInterface: "warp0" }, "freedom", warp, () => false).freedom).toEqual({ interface: "warp0", sendThrough: "", domainStrategy: "" });
    expect(toExitInput(v, "link", warp, () => false)).toEqual({ name: "WARP", region: "" });
  });

  it("sends TCP options only when they changed, and only where they apply", () => {
    const v = exitValues(ss);
    expect([v.soFastOpen, v.soKeepAliveIdle, v.soKeepAliveInterval, v.soCongestion]).toEqual([false, 30, null, "bbr"]);
    expect(toExitInput(v, "link", ss, () => false)).toEqual({ name: "Osaka", region: "jp" });
    const changed = toExitInput({ ...v, soCongestion: "" }, "link", ss, (f) => f.includes("soCongestion"));
    expect(changed).toEqual({ name: "Osaka", region: "jp", sockopt: { tcpFastOpen: false, keepAliveIdle: 30, keepAliveInterval: 0, congestion: "", sendRtt: false } });
    // The switch goes along only where the exit has a place for what it sends.
    expect(toExitInput({ ...v, soSendRtt: true }, "link", ss, () => true, true, true).sockopt?.sendRtt).toBe(true);
    expect(toExitInput({ ...v, soSendRtt: true }, "link", ss, () => true, true, false).sockopt?.sendRtt).toBe(false);
    expect(toExitInput(v, "link", ss, () => true, false).sockopt).toBeUndefined();
    expect(toExitInput(exitValues(warp), "wireguard", warp, () => true).sockopt).toBeUndefined();
    expect(tcpTunable("link", ss.summary)).toBe(true);
    expect(tcpTunable("link", { ...ss.summary, protocol: "hysteria2", udp: true })).toBe(false);
    expect(tcpTunable("link", undefined)).toBe(true);
    expect(tcpTunable("wireguard", undefined)).toBe(false);
    expect(tcpTunable("freedom", { ...ss.summary, udp: true })).toBe(true);
  });
});

describe("ExitDrawer", () => {
  it("shows the Shadowsocks cipher as the exit's encryption", () => {
    renderDrawer(ss);
    const encryption = screen.getByRole("row", { name: /^Encryption/ });
    expect(within(encryption).getByText(ss.summary.method, { exact: true })).toBeInTheDocument();
  });

  it("brackets an IPv6 address before the SOCKS5 port", () => {
    renderDrawer({
      ...ss,
      summary: { ...base, protocol: "socks", host: "2001:db8::1", port: 1080, plaintext: true, udp: false },
    });
    expect(screen.getByText("[2001:db8::1]:1080")).toBeInTheDocument();
  });

  it("adds a WireGuard exit filled in by hand", async () => {
    const calls = renderDrawer(null, { "POST /api/exits": (c) => created(c.body) });
    await userEvent.click(screen.getByText("WireGuard"));
    await userEvent.type(screen.getByLabelText("Server (Endpoint)"), "162.159.192.1:2408");
    await userEvent.type(screen.getByLabelText("Server public key (PublicKey)"), pub);
    await userEvent.type(screen.getByLabelText("Private key (PrivateKey)"), priv);
    await userEvent.type(screen.getByLabelText("Interface addresses (Address)"), "172.16.0.2/32");
    await userEvent.type(screen.getByLabelText("Reserved"), "1,2");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText(/Three numbers from 0 to 255/)).toBeInTheDocument();
    await userEvent.type(screen.getByLabelText("Reserved"), ",3");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(calls.find((c) => c.method === "POST")?.body).toEqual({
      name: "", region: "",
      wireguard: { privateKey: priv, preSharedKey: "", addresses: ["172.16.0.2/32"], peerPublicKey: pub, endpoint: "162.159.192.1:2408", reserved: [1, 2, 3], mtu: 0, keepAlive: 0 },
    }));
  });

  it("adds an exit through one of this server's interfaces", async () => {
    const calls = renderDrawer(null, { "POST /api/exits": (c) => created(c.body) });
    await userEvent.click(screen.getByText("This server"));
    await userEvent.type(screen.getByLabelText("Interface"), "warp0");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(calls.find((c) => c.method === "POST")?.body).toEqual({
      name: "", region: "", freedom: { interface: "warp0", sendThrough: "", domainStrategy: "" },
    }));
  });

  it("puts the server's complaint on the field it is about", async () => {
    renderDrawer(null, {
      "POST /api/exits": { status: 400, body: { error: { code: "invalid", message: "could not resolve gone.example from this server", field: "wireguard.endpoint" } } },
    });
    await userEvent.click(screen.getByText("WireGuard"));
    await userEvent.type(screen.getByLabelText("Server (Endpoint)"), "gone.example:2408");
    await userEvent.type(screen.getByLabelText("Server public key (PublicKey)"), pub);
    await userEvent.type(screen.getByLabelText("Private key (PrivateKey)"), priv);
    await userEvent.type(screen.getByLabelText("Interface addresses (Address)"), "172.16.0.2/32");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText("could not resolve gone.example from this server")).toBeInTheDocument();
  });

  it("shows a WireGuard exit without its keys and renames it without rebuilding it", async () => {
    const calls = renderDrawer(warp, { "PUT /api/exits/4": (c) => ({ body: { ...warp, ...(c.body as object) } }) });
    expect(screen.getByText("engage.example:2408 → 162.159.192.1")).toBeInTheDocument();
    expect(screen.getByLabelText("Private key (PrivateKey)")).toHaveValue("");
    expect(screen.getByText("Empty keeps the current private key.")).toBeInTheDocument();
    expect(screen.getByRole("checkbox", { name: "Remove the pre-shared key" })).not.toBeChecked();
    const name = screen.getByLabelText("Name");
    await userEvent.clear(name);
    await userEvent.type(name, "WARP JP");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(calls.find((c) => c.method === "PUT")?.body).toEqual({ name: "WARP JP", region: "" }));
    // WireGuard runs over UDP: no TCP options to offer.
    expect(screen.queryByText("TCP tuning (optional)")).not.toBeInTheDocument();
  });

  it("shows an exit's TCP options open and saves a change to them alone", async () => {
    const calls = renderDrawer(ss, { "PUT /api/exits/5": (c) => ({ body: { ...ss, ...(c.body as object) } }) });
    expect(screen.getByText("TCP tuning (optional)")).toBeInTheDocument();
    expect(screen.getByLabelText("Keepalive idle (seconds)")).toHaveValue("30");
    await userEvent.click(screen.getByRole("switch", { name: "TCP Fast Open" }));
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(calls.find((c) => c.method === "PUT")?.body).toEqual({
      name: "Osaka", region: "jp", sockopt: { tcpFastOpen: true, keepAliveIdle: 30, keepAliveInterval: 0, congestion: "bbr", sendRtt: false },
    }));
  });

  const engine = (xray: boolean, caddy: boolean) => ({ "GET /api/engine": { body: {
    running: true, pid: 1, startedAt: null, lastExit: "", restarts: 0, version: "26.11.9", binaryFound: true,
    naive: { running: true, pid: 2, startedAt: null, lastExit: "", restarts: 0, version: "2.11.7", binaryFound: true },
    rtt: { xray, caddy, wanted: false, interfaces: [], problem: "", detail: "", connections: 0 },
  } } });
  const tellIt = () => screen.queryByRole("switch", { name: "Tell it how far away visitors are" });

  it("has a Shadowsocks 2022 exit told how far away visitors are", async () => {
    const calls = renderDrawer(ss, { ...engine(true, true), "PUT /api/exits/5": (c) => ({ body: { ...ss, ...(c.body as object) } }) });
    const tell = screen.getByRole("switch", { name: "Tell it how far away visitors are" });
    await userEvent.click(tell);
    await waitFor(() => expect(calls.some((c) => c.path === "/api/engine")).toBe(true));
    expect(screen.queryByText(/on this server cannot do this yet/)).toBeNull();
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(calls.find((c) => c.method === "PUT")?.body).toEqual({
      name: "Osaka", region: "jp", sockopt: { ...ss.sockopt, sendRtt: true },
    }));
  });

  it("reads a link saved before its preview came, to know what the switch means for it", async () => {
    const other: Exit["summary"] = { ...ss.summary, protocol: "vless", method: "" };
    const routes = {
      ...engine(true, true),
      "POST /api/exits/parse": (c: { body: unknown }) => ({ body: { name: "", summary: (c.body as { link: string }).link.startsWith("ss:") ? ss.summary : other } }),
      "POST /api/exits": (c: { body: unknown }) => created(c.body),
      "PUT /api/exits/5": (c: { body: unknown }) => ({ body: { ...ss, ...(c.body as object) } }),
    };
    const type = (link: string) => fireEvent.change(screen.getByRole("textbox", { name: "Share link" }), { target: { value: link } });
    const added = renderDrawer(null, routes);
    type("ss://a@203.0.113.9:8388");
    await userEvent.click(await screen.findByRole("switch", { name: "Tell it how far away visitors are" }));
    type("ss://a@203.0.113.9:8389");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(added.find((c) => c.path === "/api/exits" && c.method === "POST")?.body).toMatchObject({ link: "ss://a@203.0.113.9:8389", sockopt: { sendRtt: true } }));
    cleanup();

    const changed = renderDrawer({ ...ss, sockopt: { ...ss.sockopt, sendRtt: true } }, routes);
    await userEvent.click(screen.getByRole("switch", { name: "TCP Fast Open" }));
    type("vless://a@203.0.113.9:443");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(changed.find((c) => c.method === "PUT")?.body).toMatchObject({ link: "vless://a@203.0.113.9:443", sockopt: { tcpFastOpen: true, sendRtt: false } }));
  });

  it.each([
    ["Xray", false, true, /The Xray on this server cannot do this yet/],
    ["Caddy", true, false, /The Caddy on this server cannot do this yet/],
  ])("says so when this server's %s cannot", async (_name, xray, caddy, says) => {
    renderDrawer({ ...ss, sockopt: { ...ss.sockopt, sendRtt: true } }, engine(xray, caddy));
    expect(await screen.findByText(says)).toBeInTheDocument();
  });

  it("does not offer it for other exits", () => {
    renderDrawer({ ...ss, summary: { ...ss.summary, method: "aes-128-gcm" } });
    expect(tellIt()).toBeNull();
  });
});

import { afterEach, describe, expect, it, vi } from "vitest";
import { ApiError, api, errorFromResponse, setUnauthorizedHandler } from "./client";
import { lineNetworks, visitorLines } from "./schemas";

type Call = { url: string; init: RequestInit };

function stubFetch(status: number, body: unknown): Call[] {
  const calls: Call[] = [];
  vi.stubGlobal("fetch", (url: string, init: RequestInit) => {
    calls.push({ url, init });
    const text = body === undefined ? null : JSON.stringify(body);
    return Promise.resolve(new Response(status === 204 ? null : text, { status, headers: { "Content-Type": "application/json" } }));
  });
  return calls;
}

function header(call: Call | undefined, name: string): string | undefined {
  const h = call?.init.headers as Record<string, string> | undefined;
  return h?.[name];
}

afterEach(() => setUnauthorizedHandler(() => undefined));

describe("X-Mintyx header", () => {
  it("is sent on POST, PUT and DELETE", async () => {
    const calls = stubFetch(204, undefined);
    await api.disableClient(3);
    await api.saveSettings({ publicHost: "h", subscriptionBaseUrl: "", timeZone: "Asia/Seoul", serverRegion: "" });
    await api.deleteLine(7);
    expect(calls.map((c) => [c.init.method, c.url, header(c, "X-Mintyx")])).toEqual([
      ["POST", "/api/clients/3/disable", "1"],
      ["PUT", "/api/settings", "1"],
      ["DELETE", "/api/lines/7", "1"],
    ]);
  });

  it("is not sent on GET", async () => {
    const calls = stubFetch(200, { publicHost: "h", subscriptionBaseUrl: "", timeZone: "Asia/Seoul", serverRegion: "" });
    await api.settings();
    expect(calls[0]?.init.method).toBe("GET");
    expect(header(calls[0], "X-Mintyx")).toBeUndefined();
  });
});

describe("token request", () => {
  const made = { id: 1, name: "n", scope: "write", pairing: false, createdAt: "2026-01-01T00:00:00Z", lastUsedAt: null, token: "mtx_x" };

  it("asks for a pairing token only when told to", async () => {
    const calls = stubFetch(201, made);
    await api.createToken("backup", "read", "pw");
    await api.createToken("Myntra 2", "write", "pw");
    await api.createToken("Myntra", "write", "pw", true);
    // A token that can be traded for login keys is never made by default. The panel would make
    // one of a read-write token named like Myntra's if "pairing" were left out, so it never is.
    expect(calls.map((c) => c.init.body)).toEqual([
      '{"name":"backup","scope":"read","pairing":false,"password":"pw"}',
      '{"name":"Myntra 2","scope":"write","pairing":false,"password":"pw"}',
      '{"name":"Myntra","scope":"write","pairing":true,"password":"pw"}',
    ]);
  });
});

describe("line draft request", () => {
  const draft = {
    protocol: "vless-reality", name: "REALITY 443", port: 443, enabled: true, host: "",
    reality: { publicKey: "", shortId: "ab12", serverName: "", target: "" },
  };

  it("names the region only when one was picked", async () => {
    const calls = stubFetch(200, draft);
    await api.lineDraft("vless-reality");
    await api.lineDraft("vless-reality", "jp");
    // The server reads an absent region as "not sure"; an empty or null one must not be sent in its place.
    expect(calls.map((c) => c.init.body)).toEqual(['{"protocol":"vless-reality"}', '{"protocol":"vless-reality","region":"jp"}']);
  });
});

describe("engine status", () => {
  const xray = { running: true, pid: 7, startedAt: null, lastExit: "", restarts: 0, version: "26.1.1", binaryFound: true };

  it("reads Caddy's part, and its absence from an older server as no Caddy", async () => {
    const caddy = { running: false, pid: 0, startedAt: null, lastExit: "", restarts: 0, version: "2.11.7", binaryFound: true };
    stubFetch(200, { ...xray, naive: caddy });
    expect((await api.engine()).naive).toEqual(caddy);
    stubFetch(200, xray);
    expect((await api.engine()).naive).toBeNull();
  });
});

describe("naive lines", () => {
  it("parse with their own block", async () => {
    const line = {
      id: 3, createdAt: "2026-12-01T00:00:00Z", exitId: null, protocol: "naive", name: "N", port: 8443, enabled: true, host: "",
      naive: { domain: "n.example.com", certFile: "/c", keyFile: "/k", cover: "https://www.example.com" },
    };
    stubFetch(200, { lines: [line] });
    expect(await api.lines()).toEqual([line]);
  });
});

describe("forward lines", () => {
  const forward = {
    id: 4, createdAt: "2026-12-01T00:00:00Z", exitId: null, protocol: "forward", name: "F", port: 13389, enabled: false, host: "",
    forward: { host: "192.0.2.20", port: 3389, network: "udp", sources: [] },
  };
  const naive = {
    id: 3, createdAt: "2026-12-01T00:00:00Z", exitId: null, protocol: "naive", name: "N", port: 8443, enabled: true, host: "",
    naive: { domain: "n.example.com", certFile: "/c", keyFile: "/k", cover: "" },
  };

  it("parse with their own block, and are left out of the lines visitors use", async () => {
    stubFetch(200, { lines: [naive, forward] });
    const lines = await api.lines();
    expect(lines).toEqual([naive, forward]);
    expect(visitorLines(lines).map((l) => l.id)).toEqual([3]);
    expect(lines.map(lineNetworks)).toEqual([["tcp"], ["udp"]]);
  });
});

describe("error envelope", () => {
  it("becomes an ApiError carrying code, field and message", async () => {
    stubFetch(409, { error: { code: "conflict", message: "port 443 is in use", field: "port" } });
    const err = await api.createLine({
      protocol: "hysteria2", name: "x", port: 443, enabled: true, host: "",
      hysteria2: { domain: "d", certFile: "c", keyFile: "k", obfsPassword: "" },
    }).catch((e: unknown) => e);
    expect(err).toBeInstanceOf(ApiError);
    const e = err as ApiError;
    expect([e.status, e.code, e.field, e.message]).toEqual([409, "conflict", "port", "port 443 is in use"]);
  });

  it("falls back to a status-derived code when the body is not an envelope", () => {
    const e = errorFromResponse(502, "<html>Bad gateway</html>");
    expect([e.code, e.field]).toEqual(["engine", undefined]);
  });

  it("maps an unknown server code by status rather than trusting it", () => {
    const e = errorFromResponse(400, { error: { code: "weird", message: "m", field: "name" } });
    expect([e.code, e.field, e.message]).toEqual(["invalid", "name", "m"]);
  });

  it("rejects a 200 whose body does not match the schema", async () => {
    stubFetch(200, { needsSetup: "yes" });
    const err = await api.session().catch((e: unknown) => e);
    expect((err as ApiError).code).toBe("bad_response");
  });
});

describe("401 handling", () => {
  it("calls the unauthorized handler for an expired session", async () => {
    const onUnauthorized = vi.fn();
    setUnauthorizedHandler(onUnauthorized);
    stubFetch(401, { error: { code: "unauthorized", message: "login required" } });
    await expect(api.clients()).rejects.toMatchObject({ code: "unauthorized" });
    expect(onUnauthorized).toHaveBeenCalledTimes(1);
  });

  it("does not redirect when the login itself fails", async () => {
    const onUnauthorized = vi.fn();
    setUnauthorizedHandler(onUnauthorized);
    stubFetch(401, { error: { code: "unauthorized", message: "bad credentials" } });
    await expect(api.login("a", "b")).rejects.toMatchObject({ code: "unauthorized" });
    expect(onUnauthorized).not.toHaveBeenCalled();
  });
});

describe("login", () => {
  it("resolves to null when the password alone signs in", async () => {
    stubFetch(204, undefined);
    await expect(api.login("a", "b")).resolves.toBeNull();
  });

  it("hands back the challenge when a two-step code is due", async () => {
    stubFetch(200, { totpRequired: true, challenge: "c1" });
    await expect(api.login("a", "b")).resolves.toEqual({ totpRequired: true, challenge: "c1" });
  });

  it("does not redirect when the two-step code is wrong", async () => {
    const onUnauthorized = vi.fn();
    setUnauthorizedHandler(onUnauthorized);
    const calls = stubFetch(401, { error: { code: "unauthorized", message: "wrong code", field: "code" } });
    await expect(api.loginTotp("c1", "123456")).rejects.toMatchObject({ code: "unauthorized", field: "code" });
    expect(onUnauthorized).not.toHaveBeenCalled();
    expect(JSON.parse(calls[0]?.init.body as string)).toEqual({ challenge: "c1", code: "123456" });
  });
});

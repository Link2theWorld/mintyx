import { describe, expect, it } from "vitest";
import { connectionCode, isLoopbackHost, panelUrl, serverName, uniqueTokenName } from "./myntra";

const fp = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08";

describe("connectionCode", () => {
  it("percent-encodes every value, a space as %20", () => {
    const code = connectionCode({ url: "https://panel.example:8443/mintyx", token: "mtx_a-b_c", name: "东京 VPS & co", fingerprint: null });
    expect(code).toBe("myntra://panel?url=https%3A%2F%2Fpanel.example%3A8443%2Fmintyx&token=mtx_a-b_c&name=%E4%B8%9C%E4%BA%AC%20VPS%20%26%20co");
    const params = new URL(code).searchParams;
    expect([params.get("url"), params.get("token"), params.get("name"), params.get("fp")]).toEqual([
      "https://panel.example:8443/mintyx", "mtx_a-b_c", "东京 VPS & co", null,
    ]);
  });

  it("adds fp only when the panel serves TLS itself", () => {
    const code = connectionCode({ url: "https://203.0.113.5:2053", token: "mtx_x", name: "203.0.113.5", fingerprint: fp });
    expect(code).toBe(`myntra://panel?url=https%3A%2F%2F203.0.113.5%3A2053&token=mtx_x&name=203.0.113.5&fp=${fp}`);
    expect(connectionCode({ url: "http://127.0.0.1:8088", token: "mtx_x", name: "n", fingerprint: null })).not.toContain("fp=");
  });
});

describe("panelUrl", () => {
  it("keeps the path the app is served under, without the trailing slash", () => {
    expect(panelUrl("https://panel.example", "/")).toBe("https://panel.example");
    expect(panelUrl("https://panel.example:8443", "/mintyx/")).toBe("https://panel.example:8443/mintyx");
    expect(panelUrl("http://[::1]:8088", "/a/b//")).toBe("http://[::1]:8088/a/b");
  });
});

describe("serverName", () => {
  it("prefers the address clients connect to, then the host in the address bar", () => {
    expect(serverName(" vps.example ", "127.0.0.1")).toBe("vps.example");
    expect(serverName("", "panel.example")).toBe("panel.example");
  });
});

describe("uniqueTokenName", () => {
  it("numbers the name when it is taken", () => {
    expect(uniqueTokenName("Myntra", ["deploy"])).toBe("Myntra");
    expect(uniqueTokenName("Myntra", ["Myntra"])).toBe("Myntra 2");
    expect(uniqueTokenName("Myntra", ["Myntra", "Myntra 2", "Myntra 4"])).toBe("Myntra 3");
  });
});

describe("isLoopbackHost", () => {
  it("tells this machine's own addresses from the server's", () => {
    expect(["localhost", "127.0.0.1", "127.8.0.2", "[::1]", "panel.localhost"].filter(isLoopbackHost)).toHaveLength(5);
    expect(["panel.example", "203.0.113.5", "[2001:db8::1]", "localhost.example"].filter(isLoopbackHost)).toEqual([]);
  });
});

import { focusManager } from "@tanstack/react-query";
import { act, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";
import type { ApiToken, Settings } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { ApiTokensCard } from "./ApiTokensCard";
import { MyntraClientCard } from "./MyntraClientCard";

const fp = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08";
const settings: Settings = { publicHost: "vps.example", subscriptionBaseUrl: "", timeZone: "Asia/Seoul", serverRegion: "" };
const token = (id: number, name: string, pairing = true): ApiToken =>
  ({ id, name, scope: "write", pairing, createdAt: "2026-01-01T00:00:00Z", lastUsedAt: null });
const card = async () => (await screen.findByText("Myntra client")).closest(".ant-card") as HTMLElement;
/** Makes a connection code with the password it takes. */
async function makeCode(password = "the password") {
  const myntra = await card();
  await userEvent.type(within(myntra).getByLabelText("Current password"), password);
  await userEvent.click(within(myntra).getByRole("button", { name: "Make connection code" }));
}

function setup(tokens: ApiToken[], tls: { status?: number; body: unknown }, takenMeanwhile: string[] = [], failRefresh = false) {
  localStorage.setItem(LANG_KEY, "en");
  let created = false;
  const calls = fakeApi({
    "GET /api/tokens": () => failRefresh && created
      ? { status: 500, body: { error: { code: "internal", message: "refresh failed" } } }
      : { body: tokens },
    "GET /api/settings": { body: settings },
    "GET /api/tls": tls,
    "POST /api/tokens": (call) => {
      const b = call.body as { name: string; scope: "write"; pairing?: boolean; password: string };
      if (b.password !== "the password") return { status: 400, body: { error: { code: "invalid", message: "password is wrong", field: "password" } } };
      // Another tab takes the name between the list and this request.
      if (takenMeanwhile.includes(b.name) && !tokens.some((t) => t.name === b.name)) {
        tokens.push(token(50 + tokens.length, b.name));
        return { status: 409, body: { error: { code: "conflict", message: "taken", field: "name" } } };
      }
      const made = token(100, b.name, b.pairing === true);
      tokens.push(made);
      created = true;
      return { status: 201, body: { ...made, token: "mtx_shown once" } };
    },
  });
  renderWithProviders(<MyntraClientCard />);
  return calls;
}

const posted = (calls: ReturnType<typeof fakeApi>) => calls.filter((c) => c.method === "POST").map((c) => c.body);

describe("MyntraClientCard", () => {
  it("makes a write pairing token under a free name and shows the code carrying it", async () => {
    const calls = setup([token(1, "Myntra")], { body: { fingerprint: fp } });
    await makeCode();

    // jsdom serves the page from http://localhost:3000, the app at the root.
    expect(await screen.findByLabelText("Connection code")).toHaveValue(
      `myntra://panel?url=http%3A%2F%2Flocalhost%3A3000&token=mtx_shown%20once&name=vps.example&fp=${fp}`,
    );
    // A pairing token: Myntra trades it for login keys, which no other token may be.
    expect(posted(calls)).toEqual([{ name: "Myntra 2", scope: "write", pairing: true, password: "the password" }]);
    expect(screen.getByText("Connection code made (token “Myntra 2”)")).toBeInTheDocument();
    // A re-encrypting proxy without forwarding headers cannot be told apart; the admin is told what breaks.
    expect(screen.getByText(/The code pins the panel's own certificate/)).toBeInTheDocument();
    // Opened at localhost, the code works only through this computer's tunnel.
    expect(screen.getByText(/You opened the panel at a local address \(localhost\)/)).toBeInTheDocument();
  });

  it("leaves fp out without the panel's own TLS, and takes the next name when one goes meanwhile", async () => {
    const calls = setup([], { body: { fingerprint: null } }, ["Myntra"]);
    await makeCode();
    const code = await screen.findByLabelText("Connection code");
    expect(code).toHaveValue("myntra://panel?url=http%3A%2F%2Flocalhost%3A3000&token=mtx_shown%20once&name=vps.example");
    expect(posted(calls)).toEqual([{ name: "Myntra", scope: "write", pairing: true, password: "the password" }, { name: "Myntra 2", scope: "write", pairing: true, password: "the password" }]);
    expect(screen.queryByText(/pins the panel's own certificate/)).not.toBeInTheDocument();
  });

  it("takes the current password, and says when it is wrong", async () => {
    const calls = setup([], { body: { fingerprint: null } });
    const myntra = await card();
    await userEvent.click(within(myntra).getByRole("button", { name: "Make connection code" }));
    expect(await within(myntra).findByText("Please fill this in")).toBeInTheDocument();
    expect(posted(calls)).toEqual([]);
    await makeCode("a guess");
    expect(await within(myntra).findByText("The current password is wrong")).toBeInTheDocument();
    expect(screen.queryByLabelText("Connection code")).not.toBeInTheDocument();
  });

  it("makes no token when the panel's certificate cannot be read", async () => {
    const tokens: ApiToken[] = [];
    const calls = setup(tokens, { status: 500, body: { error: { code: "internal", message: "boom" } } });
    await makeCode();
    await waitFor(() => expect(calls.some((c) => c.path === "/api/tls")).toBe(true));
    expect(await screen.findByText("The panel hit an internal error")).toBeInTheDocument();
    expect(posted(calls)).toEqual([]);
    expect(screen.queryByLabelText("Connection code")).not.toBeInTheDocument();
  });

  it("shows the one-time code even if refreshing the token list fails", async () => {
    const calls = setup([], { body: { fingerprint: null } }, [], true);
    await waitFor(() => expect(calls.filter((c) => c.path === "/api/tokens" && c.method === "GET")).toHaveLength(1));
    await makeCode();
    await waitFor(() => expect(calls.slice(calls.findIndex((c) => c.method === "POST") + 1)
      .some((c) => c.path === "/api/tokens" && c.method === "GET")).toBe(true));
    expect(posted(calls)).toEqual([{ name: "Myntra", scope: "write", pairing: true, password: "the password" }]);
    expect(await screen.findByLabelText("Connection code")).toHaveValue(
      "myntra://panel?url=http%3A%2F%2Flocalhost%3A3000&token=mtx_shown%20once&name=vps.example",
    );
  });

  it("drops the code once its token is revoked", async () => {
    const tokens: ApiToken[] = [];
    setup(tokens, { body: { fingerprint: null } });
    await makeCode();
    expect(await screen.findByLabelText("Connection code")).toBeInTheDocument();

    tokens.length = 0;
    act(() => {
      focusManager.setFocused(false);
      focusManager.setFocused(true);
    });
    await waitFor(() => expect(screen.queryByLabelText("Connection code")).not.toBeInTheDocument());
    focusManager.setFocused(undefined);
  });

  it("leaves a token list that never loaded alone, so the tokens card does not show the new token as the only one", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const tokens = [token(1, "Laptop", false)];
    let gets = 0;
    const calls = fakeApi({
      // The page's list fails to load and to refresh; only the read making the token gets through.
      "GET /api/tokens": () => (++gets === 2 ? { body: tokens } : { status: 400, body: { error: { code: "invalid", message: "unreadable" } } }),
      "GET /api/settings": { body: settings },
      "GET /api/tls": { body: { fingerprint: null } },
      "POST /api/tokens": (call) => {
        const made = token(100, (call.body as { name: string }).name);
        tokens.push(made);
        return { status: 201, body: { ...made, token: "mtx_shown once" } };
      },
    });
    renderWithProviders(<><ApiTokensCard /><MyntraClientCard /></>);
    await waitFor(() => expect(gets).toBe(1));
    await makeCode();
    expect(await screen.findByLabelText("Connection code")).toBeInTheDocument();
    await waitFor(() => expect(gets).toBe(3));
    expect(posted(calls)).toEqual([{ name: "Myntra", scope: "write", pairing: true, password: "the password" }]);
    expect(screen.queryByRole("button", { name: "Revoke Myntra" })).not.toBeInTheDocument();
    expect(screen.getByLabelText("Connection code")).toBeInTheDocument();
  });
});

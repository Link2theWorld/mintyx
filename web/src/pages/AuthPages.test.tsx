import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { MemoryRouter, Route, Routes } from "react-router";
import { describe, expect, it } from "vitest";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { LoginPage, SetupPage } from "./AuthPages";

const unauthorized = (field: string) => ({ status: 401, body: { error: { code: "unauthorized", message: "no", field } } });
const failure = (status: number, code: string, field: string) => ({ status, body: { error: { code, message: "no", field } } });

function renderLogin(routes: Parameters<typeof fakeApi>[0]) {
  localStorage.setItem(LANG_KEY, "en");
  const calls = fakeApi({ "GET /api/session": { body: { needsSetup: false, username: null } }, ...routes });
  renderWithProviders(
    <MemoryRouter initialEntries={["/login"]}>
      <Routes>
        <Route path="/login" element={<LoginPage />} />
        <Route path="/" element={<p>home</p>} />
      </Routes>
    </MemoryRouter>,
  );
  return calls;
}

async function enterPassword() {
  await userEvent.type(screen.getByLabelText("Username"), "admin");
  await userEvent.type(screen.getByLabelText("Password"), "correct horse battery");
  await userEvent.click(screen.getByRole("button", { name: "Sign in" }));
}

describe("LoginPage", () => {
  it("signs in with the password alone when two-step sign-in is off", async () => {
    renderLogin({ "POST /api/login": { status: 204 } });
    await enterPassword();
    expect(await screen.findByText("home")).toBeInTheDocument();
  });

  it("asks for the code after the password and signs in with it", async () => {
    const calls = renderLogin({
      "POST /api/login": { body: { totpRequired: true, challenge: "ch1" } },
      "POST /api/login/totp": (call) => ((call.body as { code: string }).code === "123456" ? { status: 204 } : unauthorized("code")),
    });
    await enterPassword();
    expect(await screen.findByRole("heading", { name: "Two-step sign-in" })).toBeInTheDocument();
    const code = screen.getByLabelText("Code");
    await userEvent.type(code, "12345");
    await userEvent.click(screen.getByRole("button", { name: "Sign in" }));
    expect(await screen.findByText("The code is 6 digits")).toBeInTheDocument();
    await userEvent.type(code, "0");
    await userEvent.click(screen.getByRole("button", { name: "Sign in" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("Wrong code");
    await userEvent.clear(code);
    await userEvent.type(code, "123 456");
    await userEvent.click(screen.getByRole("button", { name: "Sign in" }));
    expect(await screen.findByText("home")).toBeInTheDocument();
    expect(calls.filter((c) => c.path === "/api/login/totp").map((c) => c.body)).toEqual([
      { challenge: "ch1", code: "123450" },
      { challenge: "ch1", code: "123456" },
    ]);
  });

  it("goes back to the password once the sign-in has expired", async () => {
    renderLogin({
      "POST /api/login": { body: { totpRequired: true, challenge: "ch1" } },
      "POST /api/login/totp": unauthorized("challenge"),
    });
    await enterPassword();
    await userEvent.type(await screen.findByLabelText("Code"), "123456");
    await userEvent.click(screen.getByRole("button", { name: "Sign in" }));
    await waitFor(() => expect(screen.getByLabelText("Password")).toBeInTheDocument());
    expect(screen.getByRole("alert")).toHaveTextContent("enter the password again");
  });

  it("says so when the panel does not answer to the address the page was opened at", async () => {
    renderLogin({ "POST /api/login": failure(403, "forbidden", "host") });
    await enterPassword();
    expect(await screen.findByRole("alert")).toHaveTextContent("doesn't answer to this address");
  });
});

function renderSetup(routes: Parameters<typeof fakeApi>[0]) {
  localStorage.setItem(LANG_KEY, "en");
  const calls = fakeApi({ "GET /api/session": { body: { needsSetup: true, username: null } }, ...routes });
  renderWithProviders(
    <MemoryRouter initialEntries={["/setup"]}>
      <Routes>
        <Route path="/setup" element={<SetupPage />} />
        <Route path="/" element={<p>home</p>} />
      </Routes>
    </MemoryRouter>,
  );
  return calls;
}

async function setUp(setupKey: string) {
  await userEvent.type(screen.getByLabelText("Setup key"), setupKey);
  await userEvent.type(screen.getByLabelText("Username"), "admin");
  await userEvent.type(screen.getByLabelText("Password"), "correct horse battery");
  await userEvent.type(screen.getByLabelText("Repeat password"), "correct horse battery");
  await userEvent.click(screen.getByRole("button", { name: "Create and continue" }));
}

describe("SetupPage", () => {
  it("sends the setup key from the server along with the new admin", async () => {
    const calls = renderSetup({ "POST /api/setup": { status: 204 } });
    await setUp(" ABCDEFGHIJKLM NOPQRSTUVWXYZ ");
    expect(await screen.findByText("home")).toBeInTheDocument();
    expect(calls.filter((c) => c.path === "/api/setup").map((c) => c.body)).toEqual([
      { username: "admin", password: "correct horse battery", setupKey: "ABCDEFGHIJKLMNOPQRSTUVWXYZ" },
    ]);
  });

  it("says when the setup key is wrong", async () => {
    renderSetup({ "POST /api/setup": failure(400, "invalid", "setupKey") });
    await setUp("WRONGWRONGWRONGWRONGWRONG2");
    expect(await screen.findByRole("alert")).toHaveTextContent("setup key is wrong");
  });
});

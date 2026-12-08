import { screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";
import type { ApiToken } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { ApiTokensCard } from "./ApiTokensCard";

describe("ApiTokensCard", () => {
  it("makes a token, shows it once, and revokes it", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const tokens: ApiToken[] = [{ id: 1, name: "monitor", scope: "read", pairing: false, createdAt: "2026-01-01T00:00:00Z", lastUsedAt: null }];
    const calls = fakeApi({
      "GET /api/tokens": () => ({ body: tokens }),
      "POST /api/tokens": (call) => {
        const b = call.body as { name: string; scope: "read" | "write"; password: string };
        if (b.password !== "the password") return { status: 400, body: { error: { code: "invalid", message: "password is wrong", field: "password" } } };
        if (tokens.some((t) => t.name === b.name)) return { status: 409, body: { error: { code: "conflict", message: "taken", field: "name" } } };
        const tok: ApiToken = { id: 2, name: b.name, scope: b.scope, pairing: false, createdAt: "2026-01-02T00:00:00Z", lastUsedAt: null };
        tokens.push(tok);
        return { status: 201, body: { ...tok, token: "mtx_secret-shown-once" } };
      },
      "DELETE /api/tokens/2": () => {
        tokens.pop();
        return { status: 204 };
      },
    });
    renderWithProviders(<ApiTokensCard />);
    expect(await screen.findByText("monitor")).toBeInTheDocument();
    expect(screen.getByText("Read only", { selector: ".ant-tag" })).toBeInTheDocument();

    const name = screen.getByLabelText("Name");
    const password = screen.getByLabelText("Current password");
    await userEvent.type(name, "monitor");
    // Making a token takes the password.
    await userEvent.click(screen.getByRole("button", { name: "Make token" }));
    expect(await screen.findByText("Please fill this in")).toBeInTheDocument();
    await userEvent.type(password, "a guess");
    await userEvent.click(screen.getByRole("button", { name: "Make token" }));
    expect(await screen.findByText("The current password is wrong")).toBeInTheDocument();
    await userEvent.clear(password);
    await userEvent.type(password, "the password");
    await userEvent.click(screen.getByRole("button", { name: "Make token" }));
    expect(await screen.findByText("Another token has this name")).toBeInTheDocument();

    await userEvent.clear(name);
    await userEvent.type(name, "deploy");
    await userEvent.click(screen.getByRole("radio", { name: "Read and write" }));
    await userEvent.click(screen.getByRole("button", { name: "Make token" }));
    expect(await screen.findByText("mtx_secret-shown-once")).toBeInTheDocument();
    // Not pairing tokens: those are for the Myntra card alone. Said outright, since the panel takes
    // a read-write token named like Myntra's, sent without "pairing", for one.
    expect(calls.filter((c) => c.method === "POST").map((c) => c.body)).toStrictEqual([
      { name: "monitor", scope: "read", pairing: false, password: "a guess" },
      { name: "monitor", scope: "read", pairing: false, password: "the password" },
      { name: "deploy", scope: "write", pairing: false, password: "the password" },
    ]);
    // The password is not kept once the token is made.
    expect(screen.getByLabelText("Current password")).toHaveValue("");
    expect(await screen.findByText("Read and write", { selector: ".ant-tag" })).toBeInTheDocument();

    await userEvent.click(screen.getByRole("button", { name: "Revoke deploy" }));
    const confirm = await screen.findByRole("tooltip");
    await userEvent.click(within(confirm).getByRole("button", { name: "Revoke" }));
    await waitFor(() => expect(screen.queryByText("deploy")).not.toBeInTheDocument());
    // The token shown once goes with it.
    expect(screen.queryByText("mtx_secret-shown-once")).not.toBeInTheDocument();
  });
});

import { screen } from "@testing-library/react";
import { MemoryRouter } from "react-router";
import { describe, expect, it } from "vitest";
import type { AuditEntry } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { AuditPage } from "./AuditPage";

const entry = (over: Partial<AuditEntry>): AuditEntry => ({
  id: 1, at: "2026-12-01T10:00:00Z", action: "client.create", target: "phone", detail: "", remoteIp: "203.0.113.7",
  actor: "", count: 1, lastAt: "2026-12-01T10:00:00Z", ...over,
});

describe("AuditPage", () => {
  it("names who acted, and how many times in a row", async () => {
    localStorage.setItem(LANG_KEY, "en");
    fakeApi({
      "GET /api/audit?limit=50": {
        body: {
          entries: [
            entry({ id: 4, action: "login.fail", target: "admin", count: 30, lastAt: "2026-12-01T10:29:00Z" }),
            entry({ id: 3, action: "token.create", target: "mine", actor: "key:lost phone" }),
            entry({ id: 2, action: "client.update", actor: "token:deploy" }),
            entry({ id: 1, action: "client.create" }),
          ],
        },
      },
    });
    renderWithProviders(<MemoryRouter><AuditPage /></MemoryRouter>);
    expect(await screen.findByText("Login key: lost phone")).toBeInTheDocument();
    expect(screen.getByText("Token: deploy")).toBeInTheDocument();
    expect(screen.getByText("×30")).toHaveAttribute("title", expect.stringMatching(/^30 times in a row, the last at /) as string);
    // Once is not marked.
    expect(screen.queryByText("×1")).not.toBeInTheDocument();
  });
});

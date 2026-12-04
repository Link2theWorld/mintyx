import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";
import type { Connection } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { ConnectionSettingsCard } from "./ConnectionSettingsCard";

const connection = (c: Partial<Connection> = {}): Connection => ({ connIdle: 0, handshake: 0, defaultConnIdle: 180, defaultHandshake: 4, ...c });

function renderCard(routes: Parameters<typeof fakeApi>[0], start = connection()) {
  localStorage.setItem(LANG_KEY, "en");
  const calls = fakeApi({ "GET /api/settings/connection": { body: start }, ...routes });
  renderWithProviders(<ConnectionSettingsCard />);
  return calls;
}

describe("ConnectionSettingsCard", () => {
  it("leaves the defaults empty and sends 0 for them", async () => {
    const calls = renderCard({
      "PUT /api/settings/connection": (call) => ({ body: { ...(call.body as object), defaultConnIdle: 180, defaultHandshake: 4 } }),
    });
    const idle = await screen.findByLabelText("Close idle connections after (seconds)");
    expect(idle).toHaveValue("");
    expect(idle).toHaveAttribute("placeholder", "180");
    expect(screen.getByText(/Empty uses the default of 180 seconds/)).toBeInTheDocument();
    await userEvent.type(idle, "600");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(calls.find((c) => c.method === "PUT")?.body).toEqual({ connIdle: 600, handshake: 0 }));
  });

  it("shows stored values and puts the server's complaint under its field", async () => {
    renderCard({
      "PUT /api/settings/connection": { status: 400, body: { error: { code: "invalid", message: "handshake must be 0 for the default, or 1 to 60 seconds", field: "handshake" } } },
    }, connection({ connIdle: 600, handshake: 8 }));
    expect(await screen.findByLabelText("Close idle connections after (seconds)")).toHaveValue("600");
    expect(screen.getByLabelText("Handshake time limit (seconds)")).toHaveValue("8");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(await screen.findByText("handshake must be 0 for the default, or 1 to 60 seconds")).toBeInTheDocument();
  });
});

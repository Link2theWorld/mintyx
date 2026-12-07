import { act, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it, vi } from "vitest";
import { api } from "../api/client";
import type { Client } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { renderWithProviders } from "../test/render";
import { ClientsPage } from "./ClientsPage";

it.each([
  { reopenSame: false, title: "keeps a new visitor draft when an earlier visitor edit finishes saving" },
  { reopenSame: true, title: "closes an editor reopened with the same visitor's stale values" },
])("$title", async ({ reopenSame }) => {
  localStorage.setItem(LANG_KEY, "en");
  const visitor: Client = {
    id: 1, name: "Alpha", disabled: "", quotaBytes: 0, expiresAt: null, usedUp: 0, usedDown: 0,
    createdAt: "2026-11-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: null,
  };
  vi.spyOn(api, "clients").mockResolvedValue([visitor]);
  vi.spyOn(api, "exits").mockResolvedValue([]);
  vi.spyOn(api, "lines").mockResolvedValue([]);
  let finish!: () => void;
  const pending = new Promise<void>((resolve) => { finish = resolve; });
  const update = vi.spyOn(api, "updateClient").mockReturnValue(pending);
  renderWithProviders(<ClientsPage />);

  const edit = async (name: string) => {
    await userEvent.click(await screen.findByRole("button", { name: `More actions ${name}` }));
    await userEvent.click(await screen.findByRole("menuitem", { name: /\bEdit\b/i }));
  };
  await edit("Alpha");
  await userEvent.type(screen.getByLabelText("Name"), " saved");
  await userEvent.click(screen.getByRole("button", { name: "Save" }));
  await waitFor(() => expect(update).toHaveBeenCalledWith(1, expect.objectContaining({ name: "Alpha saved" })));
  await userEvent.click(screen.getByRole("button", { name: "Cancel" }));
  if (reopenSame) {
    await edit("Alpha");
    expect(screen.getByLabelText("Name")).toHaveValue("Alpha");
  } else {
    await userEvent.click(screen.getByRole("button", { name: /New visitor/ }));
    await userEvent.type(screen.getByLabelText("Name"), "Beta draft");
    expect(screen.getByLabelText("Name")).toHaveValue("Beta draft");
  }

  await act(async () => { finish(); await pending; });
  expect(await screen.findByText("Saved")).toBeInTheDocument();
  if (reopenSame) {
    expect(screen.queryByLabelText("Name")).not.toBeInTheDocument();
  } else {
    expect(screen.getByLabelText("Name")).toHaveValue("Beta draft");
  }
});

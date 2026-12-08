import { act, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it, vi } from "vitest";
import { api } from "../api/client";
import type { Client } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { formatDateTime } from "../lib/format";
import { setMedia } from "../test/matchMedia";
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

const MIN = 60_000;

/** Visitors last active at various times before now, one never; Charlie's time is the oldest. */
function activeVisitors(): Client[] {
  const ago = (ms: number) => new Date(Date.now() - ms).toISOString();
  const visitor = (id: number, name: string, lastActiveAt: string | null): Client => ({
    id, name, disabled: "", quotaBytes: 0, expiresAt: null, usedUp: 0, usedDown: 0,
    createdAt: "2026-11-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: null, lastActiveAt,
  });
  return [
    visitor(1, "Alpha", ago(3 * MIN)),
    visitor(2, "Bravo", null),
    visitor(3, "Charlie", ago(5 * 24 * 60 * MIN)),
    visitor(4, "Delta", ago(10_000)),
  ];
}

function renderVisitors(visitors: Client[]) {
  localStorage.setItem(LANG_KEY, "en");
  vi.spyOn(api, "clients").mockResolvedValue(visitors);
  vi.spyOn(api, "exits").mockResolvedValue([]);
  vi.spyOn(api, "lines").mockResolvedValue([]);
  renderWithProviders(<ClientsPage />);
}

const rowOf = (name: string) => {
  const tr = screen.getByText(name).closest("tr");
  if (!tr) throw new Error(`no row for ${name}`);
  return within(tr);
};

const names = () => screen.getAllByText(/^(Alpha|Bravo|Charlie|Delta)$/).map((e) => e.textContent);

it("shows how long ago each visitor was last active, the exact time on hover", async () => {
  const visitors = activeVisitors();
  renderVisitors(visitors);
  await screen.findByText("Alpha");

  const alpha = rowOf("Alpha").getByText("3 minutes ago");
  expect(alpha).toHaveAttribute("title", formatDateTime(visitors[0]?.lastActiveAt ?? ""));
  expect(rowOf("Bravo").getByText("never")).not.toHaveAttribute("title");
  expect(rowOf("Charlie").getByText("5 days ago")).toBeInTheDocument();
  expect(rowOf("Delta").getByText("just now")).toBeInTheDocument();
});

it("sorts by last activity, most recent first, with visitors never active last either way", async () => {
  renderVisitors(activeVisitors());
  await screen.findByText("Alpha");
  expect(names()).toEqual(["Alpha", "Bravo", "Charlie", "Delta"]);

  const header = screen.getByRole("columnheader", { name: /Last active/ });
  await userEvent.click(within(header).getByText("Last active"));
  expect(header).toHaveAttribute("aria-sort", "descending");
  expect(names()).toEqual(["Delta", "Alpha", "Charlie", "Bravo"]);

  await userEvent.click(within(header).getByText("Last active"));
  expect(header).toHaveAttribute("aria-sort", "ascending");
  expect(names()).toEqual(["Charlie", "Alpha", "Delta", "Bravo"]);
});

it("tells each visitor's last activity on the phone's cards too", async () => {
  setMedia({ mobile: true });
  renderVisitors(activeVisitors());
  expect(await screen.findByText("Last active: 3 minutes ago")).toBeInTheDocument();
  expect(screen.getByText("Last active: never")).toBeInTheDocument();
  expect(screen.getByText("Last active: just now")).toBeInTheDocument();
});

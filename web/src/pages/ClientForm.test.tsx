import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import dayjs from "dayjs";
import { describe, expect, it, vi } from "vitest";
import { ApiError } from "../api/client";
import { noSockopt, type Client, type Exit, type Line } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { renderWithProviders } from "../test/render";
import { ClientForm, toClientInput } from "./ClientForm";

describe("ClientForm preserves existing limits", () => {
  it.each([1_000_000, 1_500_000_000])("does not change a %d-byte quota or exact expiry when renaming", async (quotaBytes) => {
    localStorage.setItem(LANG_KEY, "en");
    const client: Client = {
      id: 1, name: "Phone", disabled: "expired", quotaBytes,
      expiresAt: "2026-01-01T12:34:56.123456789Z", usedUp: 0, usedDown: 0,
      createdAt: "2025-01-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: null,
    };
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={client} onSubmit={onSubmit} onCancel={() => undefined} />);
    expect(screen.getByRole<HTMLInputElement>("spinbutton").value.length).toBeLessThanOrEqual(7);
    await userEvent.click(screen.getByRole("spinbutton"));
    await userEvent.clear(screen.getByLabelText("Name"));
    await userEvent.type(screen.getByLabelText("Name"), "Tablet");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({ name: "Tablet", quotaBytes, expiresAt: client.expiresAt, quotaResetDay: 0, exitId: null, lineIds: null }));
  });

  it("converts new limits and handles unlimited clients", () => {
    expect(toClientInput({ name: " Phone ", quotaGb: 2, expires: dayjs("2027-06-01"), resetDay: 15, exitId: 3, lineScope: "some", lineIds: [4, 6] })).toEqual({
      name: "Phone", quotaBytes: 2 * 1024 ** 3, expiresAt: dayjs("2027-06-01").endOf("day").toISOString(), quotaResetDay: 15, exitId: 3, lineIds: [4, 6],
    });
    expect(toClientInput({ name: "Phone", quotaGb: null, expires: null, resetDay: 0, exitId: 0, lineScope: "all", lineIds: [4] })).toEqual({
      name: "Phone", quotaBytes: 0, expiresAt: null, quotaResetDay: 0, exitId: null, lineIds: null,
    });
  });

  it("does not turn a positive fractional quota into unlimited", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={null} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.type(screen.getByLabelText("Name"), "Phone");
    await userEvent.clear(screen.getByRole("spinbutton"));
    await userEvent.type(screen.getByRole("spinbutton"), "0.0000000001");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ quotaBytes: 1 })));
  });

  it("allows removing existing limits", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    const client: Client = {
      id: 1, name: "Phone", disabled: "", quotaBytes: 1024 ** 3,
      expiresAt: "2027-01-01T12:34:56Z", usedUp: 0, usedDown: 0,
      createdAt: "2025-01-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: null,
    };
    renderWithProviders(<ClientForm client={client} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.clear(screen.getByRole("spinbutton"));
    await userEvent.type(screen.getByRole("spinbutton"), "0");
    await userEvent.click(screen.getByRole("button", { name: "Never" }));
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({ name: "Phone", quotaBytes: 0, expiresAt: null, quotaResetDay: 0, exitId: null, lineIds: null }));
  });

  it("keeps server validation errors on their form field", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(400, "invalid", "invalid quota", "quotaBytes")));
    renderWithProviders(<ClientForm client={null} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.type(screen.getByLabelText("Name"), "Phone");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(screen.getByRole("spinbutton")).toHaveAttribute("aria-invalid", "true"));
  });
});

describe("ClientForm monthly reset", () => {
  it("sends the chosen reset day and keeps an existing one when renaming", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    const client: Client = {
      id: 1, name: "Phone", disabled: "", quotaBytes: 1024 ** 3, expiresAt: null, usedUp: 0, usedDown: 0,
      createdAt: "2025-01-01T00:00:00Z", quotaResetDay: 15, nextResetAt: "2026-12-14T15:00:00Z", exitId: null,
    };
    renderWithProviders(<ClientForm client={client} onSubmit={onSubmit} onCancel={() => undefined} />);
    expect(screen.getByText("Day 15 of each month")).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ quotaResetDay: 15 })));

    await userEvent.click(screen.getByLabelText("Monthly data reset"));
    await userEvent.click(await screen.findByTitle("Never"));
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenLastCalledWith(expect.objectContaining({ quotaResetDay: 0 })));
  });
});

describe("ClientForm exit", () => {
  const exit = (id: number, name: string): Exit => ({
    id, name, region: "", nextId: null, createdAt: "2026-01-01T00:00:00Z",
    summary: { protocol: "shadowsocks", host: "203.0.113.9", port: 8388, network: "", security: "none", serverName: "", flow: "", method: "", auth: false, obfs: false, pinned: false, plaintext: false, udp: false },
    sockopt: noSockopt,
  });
  const client: Client = {
    id: 1, name: "Phone", disabled: "", quotaBytes: 0, expiresAt: null, usedUp: 0, usedDown: 0,
    createdAt: "2025-01-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: 7,
  };

  it("sends the chosen exit and can hand the visitor back to the line", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={null} exits={[exit(7, "Osaka"), exit(8, "Seoul")]} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.type(screen.getByLabelText("Name"), "Phone");
    await userEvent.click(screen.getByLabelText("Exit"));
    await userEvent.click(await screen.findByTitle("Seoul"));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ exitId: 8 })));

    await userEvent.click(screen.getByLabelText("Exit"));
    await userEvent.click(await screen.findByTitle("Same as the line (default)"));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenLastCalledWith(expect.objectContaining({ exitId: null })));
  });

  it("keeps an exit set earlier while the exits are still loading", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={client} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ exitId: 7 })));
  });

  it("hides the choice when there are no exits", () => {
    localStorage.setItem(LANG_KEY, "en");
    renderWithProviders(<ClientForm client={null} onSubmit={() => Promise.resolve()} onCancel={() => undefined} />);
    expect(screen.getByLabelText("Exit")).not.toBeVisible();
  });
});

describe("ClientForm credentials", () => {
  const moved: Client = {
    id: 2, name: "Moved", disabled: "", quotaBytes: 0, expiresAt: null, usedUp: 0, usedDown: 0,
    createdAt: "2025-01-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: null, hasHy2Secret: true,
  };

  it("sends credentials only when given, and removal as an empty password", () => {
    const v = { name: "a", quotaGb: null, expires: null, resetDay: 0, exitId: 0, lineScope: "all" as const, lineIds: [] };
    expect(toClientInput({ ...v, secret: " ", hy2Secret: "" })).not.toHaveProperty("secret");
    expect(toClientInput({ ...v, secret: " B831381D-6324-4D53-AD4F-8CDA48B30811 ", hy2Secret: "hy pass" })).toMatchObject({
      secret: "b831381d-6324-4d53-ad4f-8cda48b30811", hy2Secret: "hy pass",
    });
    expect(toClientInput({ ...v, hy2Secret: "typed", removeHy2: true }).hy2Secret).toBe("");
    expect(toClientInput({ ...v, hy2Secret: "" })).not.toHaveProperty("hy2Secret");
  });

  it("creates a visitor with the UUID and Hysteria2 password it had before", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={null} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.type(screen.getByLabelText("Name"), "Moved");
    await userEvent.click(screen.getByText(/UUID and Hysteria2 password/));
    await userEvent.type(screen.getByLabelText("UUID"), "not-a-uuid");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText(/Enter a UUID/)).toBeInTheDocument();
    await userEvent.clear(screen.getByLabelText("UUID"));
    await userEvent.type(screen.getByLabelText("UUID"), "b831381d-6324-4d53-ad4f-8cda48b30811");
    await userEvent.type(screen.getByLabelText("Hysteria2 password"), "old-hy2");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({
      name: "Moved", secret: "b831381d-6324-4d53-ad4f-8cda48b30811", hy2Secret: "old-hy2",
    })));
  });

  it("keeps a visitor's own Hysteria2 password unless it is removed", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={moved} onSubmit={onSubmit} onCancel={() => undefined} />);
    expect(screen.getByText("Set separately; left empty, it stays.")).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({ name: "Moved", quotaBytes: 0, expiresAt: null, quotaResetDay: 0, exitId: null, lineIds: null }));
    await userEvent.click(screen.getByRole("checkbox", { name: "Remove it and use the UUID" }));
    expect(screen.getByLabelText("Hysteria2 password")).toBeDisabled();
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenLastCalledWith(expect.objectContaining({ hy2Secret: "" })));
  });

  it("puts a taken password back on its field", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(409, "conflict", "another visitor already uses this as its Hysteria2 password", "hy2Secret")));
    renderWithProviders(<ClientForm client={moved} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.type(screen.getByLabelText("Hysteria2 password"), "taken");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(await screen.findByText(/Another visitor already uses this Hysteria2 password/)).toBeInTheDocument();
  });
});

describe("ClientForm lines", () => {
  const line = (id: number, name: string): Line => ({
    id, name, protocol: "hysteria2", port: 443, enabled: true, host: "", createdAt: "2026-01-01T00:00:00Z", exitId: null,
    hysteria2: { domain: "hy.example.com", certFile: "/c", keyFile: "/k", obfsPassword: "" },
  });
  const lines = [line(4, "Public"), line(6, "Customer")];
  const kept: Client = {
    id: 3, name: "VIP", disabled: "", quotaBytes: 0, expiresAt: null, usedUp: 0, usedDown: 0,
    createdAt: "2025-01-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: null, lineIds: [6],
  };

  it("keeps a new visitor to the chosen lines", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={null} lines={lines} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.type(screen.getByLabelText("Name"), "VIP");
    await userEvent.click(screen.getByRole("radio", { name: "Only the lines I choose" }));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText("Pick at least one line")).toBeInTheDocument();
    await userEvent.click(screen.getByLabelText("Lines", { selector: "input" }));
    await userEvent.click(await screen.findByTitle("Customer"));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ name: "VIP", lineIds: [6] })));
  });

  it("puts a kept visitor back on every line", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={kept} lines={lines} onSubmit={onSubmit} onCancel={() => undefined} />);
    expect(screen.getByRole("radio", { name: "Only the lines I choose" })).toBeChecked();
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ lineIds: [6] })));
    await userEvent.click(screen.getByRole("radio", { name: "Every line (new ones too)" }));
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenLastCalledWith(expect.objectContaining({ lineIds: null })));
  });

  it("does not widen a visitor whose lines were all deleted", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<ClientForm client={{ ...kept, lineIds: [] }} lines={lines} onSubmit={onSubmit} onCancel={() => undefined} />);
    expect(screen.getByText(/The lines it had were all deleted/)).toBeInTheDocument();
    await userEvent.clear(screen.getByLabelText("Name"));
    await userEvent.type(screen.getByLabelText("Name"), "Renamed");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ name: "Renamed", lineIds: [] })));
  });
});

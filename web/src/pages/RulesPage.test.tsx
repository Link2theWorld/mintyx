import { useQueryClient, type QueryClient } from "@tanstack/react-query";
import { act, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it, vi } from "vitest";
import { api } from "../api/client";
import { keys } from "../api/queries";
import { noSockopt, type Exit, type Rule, type RuleInput, type Rules } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { RuleForm, hasNoCondition, listLines, ruleValues, toRuleInput } from "./RuleForm";
import { RulesPage, moveId } from "./RulesPage";

const exit = (id: number, name: string): Exit => ({
  id, name, region: "", nextId: null, createdAt: "2026-01-01T00:00:00Z",
  summary: { protocol: "shadowsocks", host: "203.0.113.9", port: 8388, network: "", security: "none", serverName: "", flow: "", method: "", auth: false, obfs: false, pinned: false, plaintext: false, udp: false },
  sockopt: noSockopt,
});

const rule = (over: Partial<Rule>): Rule => ({
  id: 1, name: "", enabled: true, clientIds: null, lineIds: null, domains: [], ips: [], network: "", protocols: [], sources: [],
  action: "block", exitId: null, createdAt: "2026-01-01T00:00:00Z", ...over,
});

const visitor = { disabled: "" as const, quotaBytes: 0, expiresAt: null, usedUp: 0, usedDown: 0, createdAt: "2026-01-01T00:00:00Z", quotaResetDay: 0, nextResetAt: null, exitId: null };

function renderPage(start: Rules, routes: Parameters<typeof fakeApi>[0] = {}, ui = <RulesPage />) {
  localStorage.setItem(LANG_KEY, "en");
  const calls = fakeApi({
    "GET /api/rules": { body: start },
    "GET /api/clients": { body: { clients: [{ id: 3, name: "Phone", ...visitor }] } },
    "GET /api/lines": { body: { lines: [] } },
    "GET /api/exits": { body: { exits: [exit(7, "Osaka"), exit(8, "Seoul")] } },
    ...routes,
  });
  renderWithProviders(ui);
  return calls;
}

describe("moveId", () => {
  it("moves one entry and leaves the rest in order", () => {
    expect(moveId([1, 2, 3, 4], 0, 2)).toEqual([2, 3, 1, 4]);
    expect(moveId([1, 2, 3, 4], 3, 0)).toEqual([4, 1, 2, 3]);
    expect(moveId([1, 2, 3], 1, 9)).toEqual([1, 3, 2]);
  });
});

describe("RulesPage", () => {
  const start: Rules = {
    rules: [
      rule({ id: 1, name: "AI", domains: ["geosite:openai", "domain:claude.ai"], action: "exit", exitId: 7 }),
      rule({ id: 2, clientIds: [3], network: "udp" }),
      rule({ id: 4, clientIds: [], ips: ["geoip:telegram"], action: "direct" }),
    ],
    fallbackExitId: null,
  };

  it("says who and what goes where, in order", async () => {
    renderPage(start);
    const rows = within(await screen.findByRole("list", { name: "Routing rules" })).getAllByRole("listitem");
    expect(rows).toHaveLength(3);
    expect(rows[0]).toHaveTextContent("Every visitor");
    expect(rows[0]).toHaveTextContent("geosite:openai domain:claude.ai");
    expect(within(rows[0] as HTMLElement).getByText("Exit Osaka")).toBeInTheDocument();
    expect(rows[1]).toHaveTextContent("Phone");
    expect(rows[1]).toHaveTextContent("UDP");
    expect(within(rows[1] as HTMLElement).getByText("Block")).toBeInTheDocument();
    expect(rows[2]).toHaveTextContent("Its visitors were all deleted");
  });

  it("moves a rule with the arrows and saves the new order", async () => {
    const calls = renderPage(start, {
      "PUT /api/rules/order": (call) => {
        const ids = (call.body as { ids: number[] }).ids;
        return { body: { ...start, rules: ids.map((id) => start.rules.find((r) => r.id === id)) } };
      },
    });
    await userEvent.click(await screen.findByRole("button", { name: "Move down 1" }));
    await waitFor(() => expect(calls.find((c) => c.method === "PUT")?.body).toEqual({ ids: [2, 1, 4] }));
    const rows = within(screen.getByRole("list", { name: "Routing rules" })).getAllByRole("listitem");
    expect(rows[1]).toHaveTextContent("Exit Osaka");
    expect(screen.getByRole("button", { name: "Move up 1" })).toBeDisabled();
  });

  it("sets the fallback exit", async () => {
    const calls = renderPage(start, {
      "PUT /api/rules/fallback": (call) => ({ body: { ...start, fallbackExitId: (call.body as { exitId: number | null }).exitId } }),
    });
    await userEvent.click(await screen.findByLabelText("Everything else goes"));
    await userEvent.click(await screen.findByTitle("Exit Seoul"));
    await waitFor(() => expect(calls.find((c) => c.path === "/api/rules/fallback")?.body).toEqual({ exitId: 8 }));
  });

  it("saves one reorder at a time and coalesces pending moves into the latest order", async () => {
    let cache: QueryClient | undefined;
    function Page() {
      cache = useQueryClient();
      return <RulesPage />;
    }
    renderPage(start, {}, <Page />);
    const saved = (ids: number[]): Rules => ({
      ...start,
      rules: ids.flatMap((id) => start.rules.find((r) => r.id === id) ?? []),
    });
    let serverOrder = start.rules.map((r) => r.id);
    let releaseFirst!: () => void;
    const first = new Promise<void>((resolve) => { releaseFirst = resolve; });
    const persist = (ids: number[]) => {
      serverOrder = ids;
      return saved(ids);
    };
    const order = vi.spyOn(api, "orderRules")
      .mockImplementationOnce(async (ids) => { await first; return persist(ids); })
      .mockImplementation((ids) => Promise.resolve(persist(ids)));

    const list = await screen.findByRole("list", { name: "Routing rules" });
    const aiPosition = () => within(list).getAllByRole("listitem")
      .findIndex((row) => within(row).queryByText("AI")) + 1;
    await userEvent.click(within(list).getByRole("button", { name: "Move down 1" }));
    await waitFor(() => expect(aiPosition()).toBe(2));
    await userEvent.click(within(list).getByRole("button", { name: "Move down 2" }));
    await waitFor(() => expect(aiPosition()).toBe(3));
    await userEvent.click(within(list).getByRole("button", { name: "Move down 1" }));
    expect(aiPosition()).toBe(3);
    expect(cache?.getQueryData<Rules>(keys.rules)?.rules.map((r) => r.id)).toEqual([4, 2, 1]);
    expect(order.mock.calls).toEqual([[[2, 1, 4]]]);
    expect(serverOrder).toEqual([1, 2, 4]);
    await act(async () => {
      releaseFirst();
      await first;
    });
    expect(order.mock.calls).toEqual([[[2, 1, 4]], [[4, 2, 1]]]);
    expect(serverOrder).toEqual([4, 2, 1]);
    expect(cache?.getQueryData<Rules>(keys.rules)?.rules.map((r) => r.id)).toEqual(serverOrder);
    expect(aiPosition()).toBe(3);
  });

  it("switches a rule off with the whole rule sent back", async () => {
    const calls = renderPage(start, { "PUT /api/rules/1": (call) => ({ body: { ...start.rules[0], ...(call.body as object) } }) });
    await userEvent.click(await screen.findByRole("switch", { name: "On AI" }));
    await waitFor(() => expect(calls.find((c) => c.path === "/api/rules/1")?.body).toEqual({
      name: "AI", enabled: false, clientIds: null, lineIds: null, domains: ["geosite:openai", "domain:claude.ai"], ips: [],
      network: "", protocols: [], sources: [], action: "exit", exitId: 7,
    }));
  });

  it.each([
    { reopenSame: false, title: "keeps another rule's draft when the prior rule's save resolves" },
    { reopenSame: true, title: "closes an editor reopened with the same rule's stale values" },
  ])("$title", async ({ reopenSame }) => {
    const alpha = rule({ id: 1, name: "Alpha", domains: ["domain:example.com"] });
    renderPage({ rules: [alpha, rule({ id: 2, name: "Beta" })], fallbackExitId: null });
    let finish!: (v: Rule) => void;
    const pending = new Promise<Rule>((resolve) => { finish = resolve; });
    const update = vi.spyOn(api, "updateRule").mockReturnValue(pending);

    await userEvent.click(await screen.findByRole("button", { name: "Edit 1" }));
    await userEvent.type(screen.getByLabelText("Name"), " saved");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(update).toHaveBeenCalledWith(1, expect.objectContaining({ name: "Alpha saved" })));
    await userEvent.click(screen.getByRole("button", { name: "Cancel" }));
    await userEvent.click(screen.getByRole("button", { name: reopenSame ? "Edit 1" : "Edit 2" }));
    if (reopenSame) {
      expect(screen.getByLabelText("Name")).toHaveValue("Alpha");
    } else {
      await userEvent.type(screen.getByLabelText("Name"), " draft");
      expect(screen.getByLabelText("Name")).toHaveValue("Beta draft");
    }

    await act(async () => { finish({ ...alpha, name: "Alpha saved" }); await pending; });
    expect(await screen.findByText("Saved")).toBeInTheDocument();
    if (reopenSame) {
      expect(screen.queryByLabelText("Name")).not.toBeInTheDocument();
    } else {
      expect(screen.getByLabelText("Name")).toHaveValue("Beta draft");
    }
  });
});

describe("RuleForm", () => {
  it("turns the form into the API's rule", () => {
    const v = { ...ruleValues(null), domains: " geosite:openai \n\nregexp:^a{1,3}\\.example\\.com$", clientScope: "some" as const, clientIds: [3], action: "block" as const, exitId: 7 };
    const input = toRuleInput(v);
    expect(input).toEqual({
      name: "", enabled: true, clientIds: [3], lineIds: null, domains: ["geosite:openai", "regexp:^a{1,3}\\.example\\.com$"], ips: [],
      network: "", protocols: [], sources: [], action: "block", exitId: null,
    });
    expect(hasNoCondition(input)).toBe(false);
    expect(hasNoCondition(toRuleInput(ruleValues(null)))).toBe(true);
    expect(listLines(" a \n\n b ")).toEqual(["a", "b"]);
  });

  it("shows a rule whose visitors are gone as chosen, so saving cannot widen it to everyone", () => {
    expect(ruleValues(rule({ clientIds: [] })).clientScope).toBe("some");
    expect(ruleValues(rule({ clientIds: null })).clientScope).toBe("all");
  });

  function renderForm(onSubmit: (r: RuleInput) => Promise<void>, r: Rule | null = null) {
    localStorage.setItem(LANG_KEY, "en");
    renderWithProviders(
      <RuleForm rule={r} clients={[{ id: 3, name: "Phone", ...visitor }]} lines={[]} exits={[exit(7, "Osaka")]} onSubmit={onSubmit} onCancel={() => undefined} />,
    );
  }

  it("asks for a condition before sending anything", async () => {
    const onSubmit = vi.fn(() => Promise.resolve());
    renderForm(onSubmit);
    await userEvent.click(screen.getByRole("radio", { name: "Block" }));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText(/Set at least one condition/)).toBeInTheDocument();
    expect(onSubmit).not.toHaveBeenCalled();
  });

  it("edits a rule without widening its empty scopes", async () => {
    const onSubmit = vi.fn(() => Promise.resolve());
    renderForm(onSubmit, rule({ clientIds: [], lineIds: [] }));
    await userEvent.type(screen.getByLabelText("Name"), "Renamed");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ name: "Renamed", clientIds: [], lineIds: [] })));
  });

  it("sends a rule through the chosen exit", async () => {
    const onSubmit = vi.fn(() => Promise.resolve());
    renderForm(onSubmit);
    await userEvent.type(screen.getByLabelText("Destination domains"), "chatgpt.com");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText("Pick an exit")).toBeInTheDocument();
    await userEvent.click(screen.getByLabelText("Choose an exit"));
    await userEvent.click(await screen.findByTitle("Osaka"));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ domains: ["chatgpt.com"], action: "exit", exitId: 7 })));
  });

  it("keeps a server error on its field", async () => {
    const { ApiError } = await import("../api/client");
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(400, "invalid", "\"regexp:(\": missing closing )", "domains")));
    renderForm(onSubmit, rule({ domains: ["regexp:("] }));
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(await screen.findByText("\"regexp:(\": missing closing )")).toBeInTheDocument();
  });
});

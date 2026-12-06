import { act, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import type { ReactFlow } from "@xyflow/react";
import type { ComponentProps } from "react";
import { expect, it, vi } from "vitest";
import { noSockopt } from "../../api/schemas";
import { LANG_KEY } from "../../i18n/I18nProvider";
import { fakeApi } from "../../test/fakeApi";
import { renderWithProviders } from "../../test/render";
import RouteGraphPage from "./RouteGraphPage";

vi.mock("@xyflow/react", async (importOriginal) => ({
  ...await importOriginal<typeof import("@xyflow/react")>(),
  ReactFlow: ({ onConnect }: ComponentProps<typeof ReactFlow>) => (
    <>
      {[1, 2].map((id) => (
        <button key={id} onClick={() => onConnect?.({ source: `line-${String(id)}`, target: "exit-10", sourceHandle: null, targetHandle: null })}>
          Wire line {id}
        </button>
      ))}
    </>
  ),
}));

it("keeps a new line edit pending when an earlier save finishes", async () => {
  localStorage.setItem(LANG_KEY, "en");
  sessionStorage.removeItem("mintyx.graph.edits");
  const line = (id: number, exitId: number | null) => ({
    id, name: `L${String(id)}`, protocol: "vless-reality", port: 440 + id, enabled: true, host: "", createdAt: "", exitId,
    reality: { publicKey: "", shortId: "", serverName: "", target: "" },
  });
  const exit = {
    id: 10, name: "E10", region: "", nextId: null, createdAt: "",
    summary: { protocol: "shadowsocks", host: "h.example", port: 1080, network: "", security: "none",
      serverName: "", flow: "", method: "", auth: false, obfs: false, pinned: false, plaintext: false, udp: false },
    sockopt: noSockopt,
  };
  const savedRoutes: { id: number; exitId: number | null }[] = [];
  const calls = fakeApi({
    "GET /api/lines": () => ({ body: { lines: [1, 2].map((id) => line(id, savedRoutes.find((r) => r.id === id)?.exitId ?? null)) } }),
    "GET /api/exits": { body: { exits: [exit] } },
    "GET /api/clients": { body: { clients: [] } },
    "GET /api/graph/layout": { body: { positions: {} } },
    "GET /api/exits/latency": { body: { refreshing: false, exits: [] } },
    "PUT /api/routing": (call) => {
      const { lines } = call.body as { lines: typeof savedRoutes };
      savedRoutes.push(...lines);
      return { body: { lines: savedRoutes, exits: [] } };
    },
  });
  const fetch = globalThis.fetch;
  let release!: () => void;
  const gate = new Promise<void>((resolve) => { release = resolve; });
  vi.stubGlobal("fetch", (url: string, init: RequestInit = {}) =>
    url === "/api/routing" ? gate.then(() => fetch(url, init)) : fetch(url, init),
  );
  renderWithProviders(<RouteGraphPage />);
  await userEvent.click(await screen.findByRole("button", { name: "Wire line 1" }));
  await userEvent.click(screen.getByRole("button", { name: "Apply changes (1)" }));
  expect(savedRoutes).toEqual([]);
  await userEvent.click(screen.getByRole("button", { name: "Wire line 2" }));
  expect(screen.getByText("Apply changes (2)")).toBeInTheDocument();
  // What is being applied cannot be discarded halfway.
  expect(screen.getByRole("button", { name: /Discard/ })).toBeDisabled();
  await act(async () => { release(); await gate; });
  expect(await screen.findByText("Applied; Xray restarted with the new routes")).toBeInTheDocument();
  expect(savedRoutes).toEqual([{ id: 1, exitId: 10 }]);
  await userEvent.click(await screen.findByText("Apply changes (1)"));
  expect(calls.filter((c) => c.path === "/api/routing").map((c) => c.body)).toEqual([
    { lines: [{ id: 1, exitId: 10 }], exits: [] },
    { lines: [{ id: 2, exitId: 10 }], exits: [] },
  ]);
});

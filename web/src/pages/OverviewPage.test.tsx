import { screen, waitFor } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { OverviewPage } from "./OverviewPage";

const label = "Show websites visitors' real latency";

function renderWith(rtt: object) {
  localStorage.setItem(LANG_KEY, "en");
  fakeApi({ "GET /api/engine": { body: {
    running: true, pid: 1, startedAt: null, lastExit: "", restarts: 0, version: "26.11.9", binaryFound: true, naive: null,
    rtt: { xray: true, caddy: false, wanted: true, interfaces: ["eth0"], problem: "", detail: "", connections: 1284, ...rtt },
  } } });
  renderWithProviders(<OverviewPage />);
}

describe("OverviewPage on showing websites visitors' real latency", () => {
  it("says it works, where, and for how many connections", async () => {
    renderWith({});
    expect(await screen.findByText(label)).toBeInTheDocument();
    expect(screen.getByText("Working")).toBeInTheDocument();
    expect(screen.getByText("eth0").parentElement).toHaveTextContent("eth0 · 1284 connections matched so far");
  });

  it("says what is wrong, in the system's words too", async () => {
    renderWith({ interfaces: [], problem: "refused", detail: "operation not permitted" });
    expect(await screen.findByText(/The kernel would not take it/)).toBeInTheDocument();
    expect(screen.getByText("operation not permitted")).toBeInTheDocument();
    expect(screen.queryByText("Working")).toBeNull();
  });

  it("leaves it out while no line asks for it", async () => {
    renderWith({ wanted: false, interfaces: [] });
    await waitFor(() => expect(screen.getByText("26.11.9")).toBeInTheDocument());
    expect(screen.queryByText(label)).toBeNull();
  });
});

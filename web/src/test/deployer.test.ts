import { readFileSync } from "node:fs";
import { expect, it, vi } from "vitest";

it("resumes polling after a transient error while deployment is running", async () => {
  const page = readFileSync("../internal/deploy/localui/page.html", "utf8");
  const doc = new DOMParser().parseFromString(page, "text/html");
  const script = doc.querySelector("script")?.textContent;
  if (!script) throw new Error("The deployer page has no script");
  document.body.replaceChildren(...doc.body.childNodes);
  sessionStorage.setItem("mintyx.token", "test-token");
  const state = {
    payload: ["amd64"],
    regions: [],
    connection: { host: "server.example", user: "root", port: 22 },
    deploy: { running: true, steps: [{ id: "service", status: "done" }] },
  };
  const fetch = vi.fn()
    .mockResolvedValueOnce(Response.json(state))
    .mockRejectedValueOnce(new TypeError("Connection interrupted"))
    .mockResolvedValueOnce(Response.json({ ...state, deploy: { ...state.deploy, running: false } }));
  vi.stubGlobal("fetch", fetch);
  vi.useFakeTimers();
  try {
    window.eval(script);
    await vi.advanceTimersByTimeAsync(0);
    expect(document.getElementById("deployBtn")).toBeDisabled();
    await vi.advanceTimersByTimeAsync(800);
    expect(fetch).toHaveBeenCalledTimes(2);
    await vi.advanceTimersByTimeAsync(800);
    expect(fetch).toHaveBeenCalledTimes(3);
    expect(document.getElementById("resultView")).not.toHaveAttribute("hidden");
    await vi.advanceTimersByTimeAsync(800);
    expect(fetch).toHaveBeenCalledTimes(3);
  } finally {
    vi.useRealTimers();
    sessionStorage.removeItem("mintyx.token");
    document.body.replaceChildren();
  }
});

it("shows the panel tools after re-pair only finishes without a service step", async () => {
  const page = readFileSync("../internal/deploy/localui/page.html", "utf8");
  const doc = new DOMParser().parseFromString(page, "text/html");
  const script = doc.querySelector("script")?.textContent;
  if (!script) throw new Error("The deployer page has no script");
  document.body.replaceChildren(...doc.body.childNodes);
  sessionStorage.setItem("mintyx.token", "test-token");
  vi.stubGlobal("fetch", vi.fn().mockResolvedValue(Response.json({
    payload: ["amd64"],
    regions: [],
    connection: { host: "server.example", user: "root", port: 22, deployed: true, sshdPasswords: "on" },
    deploy: {
      running: false,
      steps: [{ id: "myntra", status: "done" }],
      result: { alreadyDeployed: true, myntra: { ok: true, visitorSkipped: true } },
    },
  })));
  vi.useFakeTimers();
  try {
    window.eval(script);
    await vi.advanceTimersByTimeAsync(0);
    expect(document.getElementById("resultView")).toBeVisible();
    expect(document.getElementById("openPanel")).toBeVisible();
    expect(document.getElementById("resetBtn")).toBeVisible();
    expect(document.getElementById("keyBtn")).toBeVisible();
  } finally {
    vi.useRealTimers();
    sessionStorage.removeItem("mintyx.token");
    document.body.replaceChildren();
  }
});

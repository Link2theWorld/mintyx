import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { describe, expect, it } from "vitest";
import type { TrafficPolicy } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { fakeApi } from "../test/fakeApi";
import { renderWithProviders } from "../test/render";
import { TrafficSettingsCard, dnsLines } from "./TrafficSettingsCard";

const defaults = ["https+local://1.1.1.1/dns-query", "https+local://8.8.8.8/dns-query"];
const policy = (p: Partial<TrafficPolicy> = {}): TrafficPolicy => ({
  blockChina: true, blockBitTorrent: true, blockIPv6: true, ipv4Only: true,
  dnsServers: defaults, defaultDnsServers: defaults, ...p,
});

function renderCard(routes: Parameters<typeof fakeApi>[0], start = policy()) {
  localStorage.setItem(LANG_KEY, "en");
  const calls = fakeApi({ "GET /api/settings/traffic": { body: start }, ...routes });
  renderWithProviders(<TrafficSettingsCard />);
  return calls;
}

describe("dnsLines", () => {
  it("keeps one server per non-blank line", () => {
    expect(dnsLines(" 1.1.1.1 \n\n tcp://8.8.8.8:53\n")).toEqual(["1.1.1.1", "tcp://8.8.8.8:53"]);
  });
});

describe("TrafficSettingsCard", () => {
  it("shows the stored policy and saves the switches with the DNS servers one per line", async () => {
    const calls = renderCard({
      "PUT /api/settings/traffic": (call) => ({ body: { ...(call.body as object), defaultDnsServers: defaults } }),
    });
    const china = await screen.findByRole("switch", { name: "Block traffic to mainland China" });
    expect(china).toBeChecked();
    expect(screen.getByRole("switch", { name: "Reach out over IPv4 only" })).toBeChecked();
    const dns = screen.getByLabelText("DNS servers");
    expect(dns).toHaveValue(defaults.join("\n"));

    await userEvent.click(china);
    await userEvent.clear(dns);
    await userEvent.type(dns, "9.9.9.9{enter}{enter}tcp://1.1.1.1:53");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(calls.some((c) => c.method === "PUT")).toBe(true));
    expect(calls.find((c) => c.method === "PUT")?.body).toEqual({
      blockChina: false, blockBitTorrent: true, blockIPv6: true, ipv4Only: true, dnsServers: ["9.9.9.9", "tcp://1.1.1.1:53"],
    });
  });

  it("hides the DNS servers while IPv4 only is off and can put the defaults back", async () => {
    renderCard({}, policy({ ipv4Only: false, dnsServers: ["9.9.9.9"] }));
    const ipv4 = await screen.findByRole("switch", { name: "Reach out over IPv4 only" });
    expect(screen.queryByRole("button", { name: "Use the defaults" })).not.toBeInTheDocument();
    await userEvent.click(ipv4);
    await userEvent.click(await screen.findByRole("button", { name: "Use the defaults" }));
    expect(screen.getByLabelText("DNS servers")).toHaveValue(defaults.join("\n"));
  });

  it("places a DNS server error under the DNS field", async () => {
    renderCard({
      "PUT /api/settings/traffic": { status: 400, body: { error: { code: "invalid", message: "a DNS server is listed twice", field: "dnsServers" } } },
    });
    await screen.findByLabelText("DNS servers");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    const item = screen.getByLabelText("DNS servers").closest(".ant-form-item");
    await waitFor(() => expect(item).toHaveTextContent("a DNS server is listed twice"));
  });

  it("shows and lets the user fix an invalid DNS draft when IPv4 only is off", async () => {
    const error = "a DNS server is listed twice";
    const calls = renderCard({
      "PUT /api/settings/traffic": (call) => {
        const saved = call.body as TrafficPolicy;
        if (new Set(saved.dnsServers).size !== saved.dnsServers.length) {
          return { status: 400, body: { error: { code: "invalid", message: error, field: "dnsServers" } } };
        }
        return { body: { ...saved, defaultDnsServers: defaults } };
      },
    });
    const ipv4 = await screen.findByRole("switch", { name: "Reach out over IPv4 only" });
    const dns = screen.getByLabelText("DNS servers");
    await userEvent.clear(dns);
    await userEvent.type(dns, "9.9.9.9{enter}9.9.9.9");
    await userEvent.click(ipv4);
    expect(dns).not.toBeVisible();
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await screen.findByText(error);
    expect(dns).toBeVisible();
    await waitFor(() => expect(screen.getByText(error)).toBeVisible());
    expect(ipv4).not.toBeChecked();

    await userEvent.clear(dns);
    await userEvent.type(dns, "9.9.9.9");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await screen.findByText("Saved");
    expect(dns).not.toBeVisible();
    expect(calls.filter((c) => c.method === "PUT").at(-1)?.body).toMatchObject({
      ipv4Only: false, dnsServers: ["9.9.9.9"],
    });
  });
});

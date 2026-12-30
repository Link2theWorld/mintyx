import { fireEvent, screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { useState } from "react";
import { describe, expect, it, vi } from "vitest";
import { ApiError } from "../api/client";
import type { LineDraft } from "../api/schemas";
import { LANG_KEY } from "../i18n/I18nProvider";
import { renderWithProviders } from "../test/render";
import { LineForm, formPathFor, localSiteCover } from "./LineForm";

const naiveDraft: Extract<LineDraft, { protocol: "naive" }> = {
  protocol: "naive", name: "Naive", port: 8443, enabled: true, host: "", listen: "",
  naive: { domain: "n.example.com", certFile: "/c.pem", keyFile: "/k.pem", cover: "" },
};

const realityDraft: Extract<LineDraft, { protocol: "vless-reality" }> = {
  protocol: "vless-reality", name: "Tokyo", port: 443, enabled: true, host: "", listen: "",
  reality: { publicKey: "", shortId: "ab12", serverName: "www.example.com", target: "www.example.com:443" },
};

const forwardDraft: Extract<LineDraft, { protocol: "forward" }> = {
  protocol: "forward", name: "Forward 31337", port: 31337, enabled: true, host: "", listen: "",
  forward: { host: "", port: 0, network: "tcp", sources: [] },
};

const drafts: Record<LineDraft["protocol"], LineDraft> = {
  "vless-reality": realityDraft,
  "vless-xhttp": {
    protocol: "vless-xhttp", name: "CDN", port: 8443, enabled: true, host: "", listen: "",
    xhttp: { path: "/p", domain: "a.example.com", security: "none", certFile: "", keyFile: "" },
  },
  hysteria2: {
    protocol: "hysteria2", name: "UDP", port: 9443, enabled: true, host: "", listen: "",
    hysteria2: { domain: "h.example.com", certFile: "/c.pem", keyFile: "/k.pem", obfsPassword: "" },
  },
  naive: naiveDraft,
  forward: forwardDraft,
  shadowsocks: {
    protocol: "shadowsocks", name: "SS2022 23456", port: 23456, enabled: true, host: "", listen: "",
    shadowsocks: { method: "2022-blake3-aes-128-gcm", matchRtt: false },
  },
  socks: { protocol: "socks", name: "SOCKS5 23457", port: 23457, enabled: true, host: "", listen: "", socks: {} },
};

function renderForm(initial: LineDraft, onSubmit = vi.fn(() => Promise.resolve())) {
  localStorage.setItem(LANG_KEY, "en");
  renderWithProviders(<LineForm mode="create" initial={initial} onSubmit={onSubmit} onCancel={() => undefined} />);
  return onSubmit;
}

// Optional fields carry an "(optional)" suffix in their accessible name.
const has = (label: string) => screen.queryByLabelText(new RegExp(`^${label}( \\(optional\\))?$`)) !== null;

describe("LineForm fields per protocol", () => {
  it("REALITY shows cover website and forward target, no certificate", () => {
    renderForm(drafts["vless-reality"]);
    expect([has("Cover website"), has("Forward target"), has("Short ID")]).toEqual([true, true, true]);
    expect([has("Certificate file path"), has("Obfuscation password"), has("Path")]).toEqual([false, false, false]);
    expect(screen.getByText("Generated when you save")).toBeInTheDocument();
  });

  it("XHTTP behind a CDN hides certificate fields until HTTPS-on-this-server is chosen", async () => {
    renderForm(drafts["vless-xhttp"]);
    expect([has("Domain"), has("Path"), has("Certificate file path")]).toEqual([true, true, false]);
    await userEvent.click(screen.getByLabelText("HTTPS on this server (direct)"));
    expect([has("Certificate file path"), has("Private key file path")]).toEqual([true, true]);
    expect(has("Cover website")).toBe(false);
  });

  it("Hysteria2 shows certificate and obfuscation password with its explanation", () => {
    renderForm(drafts.hysteria2);
    expect([has("Certificate file path"), has("Private key file path"), has("Obfuscation password")]).toEqual([true, true, true]);
    expect(screen.getByText(/block UDP by its fingerprint/)).toBeInTheDocument();
    expect([has("Cover website"), has("Path")]).toEqual([false, false]);
  });
});

describe("LineForm for Naive", () => {
  it("asks for domain, certificate and cover site, and no separate address", () => {
    renderForm(drafts.naive);
    expect([has("Domain"), has("Certificate file path"), has("Private key file path"), has("Cover website")]).toEqual([true, true, true, true]);
    expect([has("Connect address"), has("Obfuscation password"), has("Path")]).toEqual([false, false, false]);
    expect(screen.getByText(/443 is kept for REALITY/)).toBeInTheDocument();
  });

  it("submits the cover site and never a host", async () => {
    const onSubmit = renderForm({ ...drafts.naive, host: "stale.example.com" });
    expect(screen.getByRole("radio", { name: "Blank page" })).toBeChecked();
    await userEvent.click(screen.getByRole("radio", { name: "Another website" }));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText(/Give the website’s address/)).toBeInTheDocument();
    expect(onSubmit).not.toHaveBeenCalled();
    fireEvent.change(screen.getByLabelText("Cover website address"), { target: { value: " https://www.example.com " } });
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({
      ...naiveDraft, naive: { ...naiveDraft.naive, cover: "https://www.example.com" },
    }));
  });

  it("shows the built-in website as a choice, not as an address", async () => {
    const onSubmit = renderForm({ ...naiveDraft, naive: { ...naiveDraft.naive, cover: "builtin" } });
    expect(screen.getByRole("radio", { name: "Built-in website" })).toBeChecked();
    expect(screen.queryByLabelText("Cover website address")).toBeNull();
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({ ...naiveDraft, naive: { ...naiveDraft.naive, cover: "builtin" } }));
  });

  it("warns before anything is typed when the server has no Caddy", () => {
    localStorage.setItem(LANG_KEY, "en");
    const props = { onSubmit: () => Promise.resolve(), onCancel: () => undefined };
    renderWithProviders(<LineForm mode="create" initial={drafts.naive} naiveMissing {...props} />);
    expect(screen.getByText(/does not have the Caddy that Naive lines need/)).toBeInTheDocument();
  });

  it("asks only for the domain when the panel gets the certificate", async () => {
    const auto = { ...naiveDraft, naive: { ...naiveDraft.naive, autoCert: true, certFile: "", keyFile: "" } };
    const onSubmit = renderForm(auto);
    expect([has("Certificate file path"), has("Private key file path")]).toEqual([false, false]);
    expect(screen.getByText(/gets a certificate from Let's Encrypt over port 80/)).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(auto));
  });

  it("asks for the files again when the line brings its own certificate", async () => {
    const onSubmit = renderForm({ ...naiveDraft, naive: { ...naiveDraft.naive, autoCert: true } });
    await userEvent.click(screen.getByLabelText("Use certificate files already on the server"));
    expect([has("Certificate file path"), has("Private key file path")]).toEqual([true, true]);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({ ...naiveDraft, naive: { ...naiveDraft.naive, autoCert: false } }));
  });

  it("says why the certificate could not be got", async () => {
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(409, "certificate", "n.example.com does not point at this server: it resolves to 203.0.113.9", "elsewhere")));
    renderForm({ ...naiveDraft, naive: { ...naiveDraft.naive, autoCert: true } }, onSubmit);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText(/This domain does not point at this server\..*203\.0\.113\.9/)).toBeInTheDocument();
  });

  it("explains the server's refusal for lack of Caddy", async () => {
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(409, "conflict", "Naive lines need Caddy", "protocol")));
    renderForm(drafts.naive, onSubmit);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText("This server does not have the Caddy that Naive lines need. Run the deployer again to install it.")).toBeInTheDocument();
  });
});

describe("LineForm for forward lines", () => {
  it("asks for the target and who may use it, and no connect address", () => {
    renderForm(drafts.forward);
    expect([has("Target address"), has("Target port"), has("Only from these addresses")]).toEqual([true, true, true]);
    expect([has("Connect address"), has("Certificate file path"), has("Domain")]).toEqual([false, false, false]);
    expect(screen.getByRole("radio", { name: "TCP" })).toBeChecked();
    // A new forward line has no target yet: the port box starts empty, not at 0.
    expect(screen.getByLabelText("Target port")).toHaveValue("");
  });

  it("submits the target, the network and the sources, trimmed and without repeats", async () => {
    const onSubmit = renderForm(drafts.forward);
    await userEvent.type(screen.getByLabelText("Target address"), " 192.0.2.20 ");
    await userEvent.type(screen.getByLabelText("Target port"), "3389");
    await userEvent.click(screen.getByText("UDP"));
    await userEvent.type(screen.getByLabelText("Only from these addresses (optional)"), "203.0.113.0/24,198.51.100.7,203.0.113.0/24,");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({
      ...forwardDraft, forward: { host: "192.0.2.20", port: 3389, network: "udp", sources: ["203.0.113.0/24", "198.51.100.7"] },
    }));
  });

  it("needs a target before sending", async () => {
    const onSubmit = renderForm(drafts.forward);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(screen.getAllByText("Please fill this in")).toHaveLength(2));
    expect(onSubmit).not.toHaveBeenCalled();
  });

  it("puts the server's complaint about the target under it", async () => {
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(400, "invalid", "target must be another machine", "forward.host")));
    renderForm({ ...forwardDraft, forward: { ...forwardDraft.forward, host: "127.0.0.1", port: 8080 } }, onSubmit);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    const item = screen.getByLabelText("Target address").closest(".ant-form-item");
    await waitFor(() => expect(item).toHaveTextContent("target must be another machine"));
  });
});

describe("LineForm for lines other servers use", () => {
  it("Shadowsocks 2022 asks for the cipher and an optional key, says it is for relays, and keeps the connect address", () => {
    renderForm(drafts.shadowsocks);
    expect([has("Cipher"), has("Server key"), has("Connect address")]).toEqual([true, true, true]);
    expect([has("Domain"), has("Certificate file path"), has("Target address")]).toEqual([false, false, false]);
    expect(screen.getByText(/paste it into an exit on the relay/)).toBeInTheDocument();
    expect(screen.getByText(/for both TCP and UDP/)).toBeInTheDocument();
    expect(screen.queryByText(/SOCKS5 is not encrypted/)).toBeNull();
  });

  it("sends no key unless one is typed", async () => {
    const onSubmit = renderForm(drafts.shadowsocks);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(drafts.shadowsocks));
  });

  it("sends a typed key trimmed", async () => {
    const onSubmit = renderForm(drafts.shadowsocks);
    await userEvent.type(screen.getByLabelText("Server key (optional)"), " AAAAAAAAAAAAAAAAAAAAAA== ");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({
      ...drafts.shadowsocks, shadowsocks: { method: "2022-blake3-aes-128-gcm", matchRtt: false, key: "AAAAAAAAAAAAAAAAAAAAAA==" },
    }));
  });

  it("offers to show websites visitors' real latency, and says when this server cannot", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<LineForm mode="create" initial={drafts.shadowsocks} rttTrouble="rtt.noXray" onSubmit={onSubmit} onCancel={() => undefined} />);
    const rtt = screen.getByRole("switch", { name: "Show websites visitors' real latency" });
    expect(rtt).not.toBeChecked();
    // Nobody asked for it yet, so there is nothing to warn about.
    expect(screen.queryByText(/The Xray on this server cannot do this yet/)).toBeNull();
    await userEvent.click(rtt);
    expect(await screen.findByText(/The Xray on this server cannot do this yet/)).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({
      ...drafts.shadowsocks, shadowsocks: { method: "2022-blake3-aes-128-gcm", matchRtt: true },
    }));
  });

  it("SOCKS5 warns that it is plaintext and sends an empty block", async () => {
    const onSubmit = renderForm(drafts.socks);
    expect(screen.getByText(/SOCKS5 is not encrypted/)).toBeInTheDocument();
    expect([has("Cipher"), has("Server key"), has("Connect address")]).toEqual([false, false, true]);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(drafts.socks));
  });

  it("puts the server's complaint about the key under it", async () => {
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(400, "invalid", "not base64 of 16 bytes", "shadowsocks.key")));
    renderForm(drafts.shadowsocks, onSubmit);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    const item = screen.getByLabelText("Server key (optional)").closest(".ant-form-item");
    await waitFor(() => expect(item).toHaveTextContent("not base64 of 16 bytes"));
  });
});

describe("LineForm server region", () => {
  const regionSelect = () => screen.queryByRole("combobox", { name: "Server region" });

  it("is offered only while drafting a REALITY line", () => {
    localStorage.setItem(LANG_KEY, "en");
    const props = { region: "" as const, onRegionChange: () => undefined, onSubmit: () => Promise.resolve(), onCancel: () => undefined };
    const shown = (mode: "create" | "edit", initial: LineDraft) => {
      const view = renderWithProviders(<LineForm mode={mode} initial={initial} {...props} />);
      const found = regionSelect() !== null;
      view.unmount();
      return found;
    };
    // An edit has no draft to re-request, and only REALITY has a cover site to suggest.
    expect([shown("create", drafts["vless-reality"]), shown("edit", drafts["vless-reality"]), shown("create", drafts.hysteria2)])
      .toEqual([true, false, false]);
  });

  it("reports the picked region", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onRegionChange = vi.fn();
    renderWithProviders(
      <LineForm mode="create" initial={drafts["vless-reality"]} region="" onRegionChange={onRegionChange} onSubmit={() => Promise.resolve()} onCancel={() => undefined} />,
    );
    await userEvent.click(screen.getByRole("combobox", { name: "Server region" }));
    await userEvent.click(await screen.findByText("Japan"));
    expect(onRegionChange).toHaveBeenCalledWith("jp");
  });
});

describe("LineForm server errors", () => {
  it("places a port conflict under the port field", async () => {
    const onSubmit = vi.fn(() => Promise.reject(new ApiError(409, "conflict", "port in use", "port")));
    renderForm(drafts.hysteria2, onSubmit);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));

    await waitFor(() => expect(onSubmit).toHaveBeenCalledTimes(1));
    const port = screen.getByLabelText("Port");
    const item = port.closest(".ant-form-item");
    await waitFor(() => expect(item).toHaveTextContent("This port is already in use"));
    expect(screen.getByLabelText("Name").closest(".ant-form-item")).not.toHaveTextContent("already in use");
  });

  it("submits the merged line, keeping fields the form does not render", async () => {
    const onSubmit = renderForm(drafts["vless-reality"]);
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    const d = realityDraft;
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith({ ...d, reality: { ...d.reality, serverNames: ["www.example.com"], shortIds: ["ab12"] } }));
  });
});

describe("LineForm REALITY lists and key", () => {
  const moved: Extract<LineDraft, { protocol: "vless-reality" }> = {
    protocol: "vless-reality", name: "Moved", port: 443, enabled: true, host: "", listen: "",
    reality: { publicKey: "pub", shortId: "", serverName: "a.example.com", shortIds: ["", "0a1b"], serverNames: ["a.example.com", "b.example.com"], target: "a.example.com:443" },
  };

  it("keeps the lists as they were, an empty short ID first included", async () => {
    const onSubmit = renderForm(moved);
    expect(screen.getByRole("checkbox", { name: "Also accept clients that send no short ID" })).toBeChecked();
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(moved));
  });

  it("adds server names and short IDs, and sends a private key given", async () => {
    const onSubmit = renderForm(drafts["vless-reality"]);
    await userEvent.type(screen.getByLabelText("Cover website"), "cdn.example.com,");
    await userEvent.type(screen.getByLabelText("Short ID (optional)"), "6BA85179E30D4FC2,");
    await userEvent.click(screen.getByRole("checkbox", { name: "Also accept clients that send no short ID" }));
    await userEvent.type(screen.getByLabelText("Private key (optional)"), " dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo ");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({
      reality: {
        publicKey: "", serverName: "www.example.com", shortId: "ab12", target: "www.example.com:443",
        serverNames: ["www.example.com", "cdn.example.com"], shortIds: ["ab12", "6ba85179e30d4fc2", ""],
        privateKey: "dwdtCnMYpX08FsFyUbJmRd9ML4frwJkqsXf7pR25LCo",
      },
    })));
  });

  it("checks short IDs before sending", async () => {
    const onSubmit = renderForm(drafts["vless-reality"]);
    await userEvent.type(screen.getByLabelText("Short ID (optional)"), "abc,");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText(/up to 16 hex digits/)).toBeInTheDocument();
    expect(onSubmit).not.toHaveBeenCalled();
  });
});

describe("LineForm REALITY in front of a Naive line", () => {
  const naiveLines = [{ id: 7, name: "Naive 8443", domain: "n.example.com" }];
  const kindName = "Pass unrecognised connections to";
  const kind = () => screen.queryByRole("combobox", { name: kindName });

  it("offers this server's Naive lines and sends the line in place of an address", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn(() => Promise.resolve());
    renderWithProviders(<LineForm mode="create" initial={realityDraft} naiveLines={naiveLines} onSubmit={onSubmit} onCancel={() => undefined} />);
    expect(has("Forward target")).toBe(true);
    await userEvent.click(screen.getByRole("combobox", { name: kindName }));
    await userEvent.click(await screen.findByText("Naive line “Naive 8443” on this server (n.example.com)"));
    expect(has("Forward target")).toBe(false);
    expect(screen.getByText(/The two lines share this port/)).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    // The drafted cover site would not match the Naive line's certificate.
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({
      reality: {
        publicKey: "", serverName: "n.example.com", shortId: "ab12", target: "",
        serverNames: ["n.example.com"], shortIds: ["ab12"], targetLineId: 7,
      },
    })));
  });

  it("keeps the other server names of a line being edited, the Naive domain first", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn<(line: LineDraft) => Promise<void>>(() => Promise.resolve());
    renderWithProviders(<LineForm mode="edit" initial={realityDraft} naiveLines={naiveLines} onSubmit={onSubmit} onCancel={() => undefined} />);
    await userEvent.click(screen.getByRole("combobox", { name: kindName }));
    await userEvent.click(await screen.findByText("Naive line “Naive 8443” on this server (n.example.com)"));
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledTimes(1));
    const sent = onSubmit.mock.calls[0]?.[0];
    const reality = sent?.protocol === "vless-reality" ? sent.reality : undefined;
    expect([reality?.serverNames, reality?.targetLineId, reality?.target]).toEqual([["n.example.com", "www.example.com"], 7, ""]);
  });

  it("keeps the Naive domain when a draft for another region arrives, and hides the region", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn<(line: LineDraft) => Promise<void>>(() => Promise.resolve());
    const jp = { ...realityDraft, reality: { ...realityDraft.reality, serverName: "www.jp.example", target: "www.jp.example:443" } };
    // The draft asked for before the Naive line was picked arrives after.
    function Drafting() {
      const [initial, setInitial] = useState<LineDraft>(realityDraft);
      return (
        <>
          <button type="button" onClick={() => setInitial(jp)}>draft arrives</button>
          <LineForm mode="create" initial={initial} naiveLines={naiveLines} region="" onRegionChange={() => undefined} onSubmit={onSubmit} onCancel={() => undefined} />
        </>
      );
    }
    renderWithProviders(<Drafting />);
    await userEvent.click(screen.getByRole("combobox", { name: kindName }));
    await userEvent.click(await screen.findByText("Naive line “Naive 8443” on this server (n.example.com)"));
    expect(screen.queryByRole("combobox", { name: "Server region" })).toBeNull();
    await userEvent.click(screen.getByRole("button", { name: "draft arrives" }));
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledTimes(1));
    const sent = onSubmit.mock.calls[0]?.[0];
    const reality = sent?.protocol === "vless-reality" ? sent.reality : undefined;
    expect([reality?.serverNames, reality?.targetLineId]).toEqual([["n.example.com"], 7]);
  });

  it("asks for a site when an edited line goes back from its Naive line to one", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const onSubmit = vi.fn<(line: LineDraft) => Promise<void>>(() => Promise.resolve());
    const fronting = { ...realityDraft, reality: { ...realityDraft.reality, serverName: "n.example.com", target: "127.0.0.1:8443", targetLineId: 7 } };
    renderWithProviders(<LineForm mode="edit" initial={fronting} naiveLines={naiveLines} onSubmit={onSubmit} onCancel={() => undefined} />);
    expect(has("Forward target")).toBe(false);
    await userEvent.click(screen.getByRole("combobox", { name: kindName }));
    await userEvent.click(await screen.findByText("A website (address below)"));
    // The Naive line's loopback address is no site to hand probes to.
    const target = screen.getByLabelText("Forward target");
    expect(target).toHaveValue("");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    expect(await screen.findByText("Please fill this in")).toBeInTheDocument();
    expect(onSubmit).not.toHaveBeenCalled();
    await userEvent.type(target, "www.example.com:443");
    await userEvent.click(screen.getByRole("button", { name: "Save" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledTimes(1));
    const sent = onSubmit.mock.calls[0]?.[0];
    const reality = sent?.protocol === "vless-reality" ? sent.reality : undefined;
    expect([reality?.target, reality?.targetLineId]).toEqual(["www.example.com:443", undefined]);
  });

  it.each(["", "builtin"])("offers a website on this server it handed probes to in place of the Naive line's cover %j", async (had) => {
    localStorage.setItem(LANG_KEY, "en");
    const onSetCover = vi.fn(() => Promise.resolve());
    const local = { ...realityDraft, reality: { ...realityDraft.reality, target: "127.0.0.1:9443" } };
    renderWithProviders(<LineForm mode="edit" initial={local} naiveLines={naiveLines.map((n) => ({ ...n, cover: had }))} onSetCover={onSetCover} onSubmit={vi.fn()} onCancel={() => undefined} />);
    await userEvent.click(screen.getByRole("combobox", { name: kindName }));
    await userEvent.click(await screen.findByText("Naive line “Naive 8443” on this server (n.example.com)"));
    const offer = "The current target 127.0.0.1:9443 will be gone from port 443. Make it the cover website of the Naive line “Naive 8443”?";
    expect(screen.getByText(offer)).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Use as cover website" }));
    expect(onSetCover).toHaveBeenCalledWith(7, "https://127.0.0.1:9443");
    await waitFor(() => expect(screen.queryByText(offer)).not.toBeInTheDocument());
  });

  it("offers nothing for a site elsewhere, or a Naive line that has a cover already", async () => {
    localStorage.setItem(LANG_KEY, "en");
    const covered = naiveLines.map((n) => ({ ...n, cover: "https://www.example.org" }));
    const local = { ...realityDraft, reality: { ...realityDraft.reality, target: "127.0.0.1:9443" } };
    for (const [initial, lines] of [[realityDraft, naiveLines], [local, covered]] as const) {
      const { unmount } = renderWithProviders(<LineForm mode="edit" initial={initial} naiveLines={lines} onSetCover={vi.fn()} onSubmit={vi.fn()} onCancel={() => undefined} />);
      await userEvent.click(screen.getByRole("combobox", { name: kindName }));
      await userEvent.click(await screen.findByText("Naive line “Naive 8443” on this server (n.example.com)"));
      expect(screen.queryByRole("button", { name: "Use as cover website" })).toBeNull();
      unmount();
    }
  });

  it("asks nothing when the server has no Naive line", () => {
    renderForm(realityDraft);
    expect(kind()).toBeNull();
  });
});

describe("LineForm advanced: REALITY port and listen address", () => {
  it("keeps REALITY on 443 unless changed under Advanced, and warns when it is", async () => {
    const onSubmit = renderForm(drafts["vless-reality"]);
    expect(screen.queryByText(/Not 443/)).not.toBeInTheDocument();
    await userEvent.click(screen.getByText("Advanced"));
    const port = screen.getByLabelText("Port");
    await userEvent.clear(port);
    await userEvent.type(port, "8443");
    expect(await screen.findByText(/Not 443: a TLS server posing as a big website/)).toBeInTheDocument();
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenCalledWith(expect.objectContaining({ protocol: "vless-reality", port: 8443 })));
  });

  it("opens Advanced at once for a REALITY draft off 443", () => {
    renderForm({ ...realityDraft, port: 24431 });
    expect(screen.getByText(/Not 443/)).toBeVisible();
    expect(screen.getByLabelText("Port")).toBeVisible();
  });

  it("sends the listen address, and puts the server's complaint on it", async () => {
    const onSubmit = vi.fn()
      .mockRejectedValueOnce(new ApiError(400, "invalid", "0.0.0.0 listens on every address, IPv6 included", "listen"))
      .mockResolvedValue(undefined);
    renderForm(drafts.hysteria2, onSubmit);
    await userEvent.click(screen.getByText("Advanced"));
    const listen = screen.getByLabelText("Listen address (optional)");
    await userEvent.type(listen, "0.0.0.0");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    expect(await screen.findByText(/listens on every address, IPv6 included/)).toBeInTheDocument();
    await userEvent.clear(listen);
    await userEvent.type(listen, " 192.0.2.10 ");
    await userEvent.click(screen.getByRole("button", { name: "Create" }));
    await waitFor(() => expect(onSubmit).toHaveBeenLastCalledWith(expect.objectContaining({ protocol: "hysteria2", port: 9443, listen: "192.0.2.10" })));
  });
});

describe("formPathFor", () => {
  it.each([
    ["port", "hysteria2", "port"],
    ["listen", "vless-reality", "listen"],
    ["reality.serverName", "vless-reality", ["reality", "serverNames"]],
    ["serverName", "vless-reality", ["reality", "serverNames"]],
    ["reality.shortIds", "vless-reality", ["reality", "shortIds"]],
    ["reality.privateKey", "vless-reality", ["reality", "privateKey"]],
    ["reality.targetLineId", "vless-reality", ["reality", "targetLineId"]],
    ["obfsPassword", "vless-reality", null],
    ["xhttp.path", "hysteria2", null],
    ["naive.cover", "naive", ["naive", "cover"]],
    ["domain", "naive", ["naive", "domain"]],
    ["forward.host", "forward", ["forward", "host"]],
    ["forward.sources", "forward", ["forward", "sources"]],
    ["host", "forward", "host"],
    ["forward.host", "naive", null],
    ["shadowsocks.key", "shadowsocks", ["shadowsocks", "key"]],
    ["method", "shadowsocks", ["shadowsocks", "method"]],
    ["shadowsocks.matchRtt", "shadowsocks", ["shadowsocks", "matchRtt"]],
    ["shadowsocks.key", "socks", null],
  ] as const)("%s on %s → %j", (field, protocol, want) => {
    expect(formPathFor(field, protocol)).toEqual(want);
  });
});

describe("localSiteCover", () => {
  it("turns a REALITY target on this server into a cover site address", () => {
    expect([
      localSiteCover("127.0.0.1:9443"), localSiteCover(" 127.8.0.1:443 "), localSiteCover("[::1]:9443"), localSiteCover("localhost:8443"),
    ]).toEqual(["https://127.0.0.1:9443", "https://127.8.0.1:443", "https://[::1]:9443", "https://127.0.0.1:8443"]);
  });

  it("leaves any other target alone", () => {
    for (const target of ["www.example.com:443", "10.0.0.5:9443", "127.0.0.1", "127.0.0.1:0", "127.0.0.1:70000", "127.00.0.1:9443", "[2001:db8::1]:443", ""]) {
      expect(localSiteCover(target), target).toBeNull();
    }
  });
});

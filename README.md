<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/brand/mintyx-logo-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/brand/mintyx-logo.png">
  <img src="docs/brand/mintyx-logo.png" width="180" alt="Mintyx — Self-Hosted Xray &amp; NaiveProxy VPS Panel">
</picture>

# Mintyx — Self-Hosted Xray &amp; NaiveProxy Panel

***A quiet roof in the cloud, without ever speaking to a terminal.***

**One-click self-hosted VPS panel for Xray-core and NaiveProxy (Caddy), designed for everyday people—shipped with a desktop SSH deployer, auto-healing REALITY cover sites, a visual drag-and-drop route graph, and native [Myntra](https://github.com/Link2theWorld/Myntra) pairing.**

[![Latest Release](https://img.shields.io/github/v/release/Link2theWorld/mintyx?style=flat-square&color=5B8DEF)](https://github.com/Link2theWorld/mintyx/releases/latest)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue?style=flat-square)](LICENSE)
[![Built with Go](https://img.shields.io/badge/built%20with-Go%20%2B%20React-555?style=flat-square)](go.mod)
[![Deployer](https://img.shields.io/badge/deployer-Windows%20%7C%20macOS%20%7C%20Linux-555?style=flat-square)](#quick-start)
[![GitHub Stars](https://img.shields.io/github/stars/Link2theWorld/mintyx?style=flat-square&color=E57399)](https://github.com/Link2theWorld/mintyx/stargazers)

**English** · [简体中文](README.zh-CN.md)

[Video Walkthrough](#video-walkthrough) · [Quick Start](#quick-start) · [What's Inside](#whats-inside) · [Compare vs 3x-ui](#how-mintyx-compares) · [FAQ](#faq) · [Docs](#documentation)

</div>

---

**Not supported for use in mainland China.**

Mintyx is a personal VPS panel written completely from scratch in Go and React—zero legacy `3x-ui` / `x-ui` code, zero hand-edited JSON configs. Open the desktop deployer on your own computer, enter your server's SSH credentials, click once, and get a clean panel with your first working line in minutes.

## Video Walkthrough

3 minutes covering one-click deployment, core features, and capabilities unique to Mintyx:

https://github.com/user-attachments/assets/86d28c96-c89a-4ff3-a594-acabcf82d8ec

## Quick Start

### 1. Download the desktop deployer

| Your computer | Download |
|---|---|
| Windows 10 / 11 | [mintyx-deploy-windows.exe](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-windows.exe) |
| macOS (Apple Silicon &amp; Intel) | [mintyx-deploy-macos.zip](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-macos.zip) |
| Linux (`x86_64`) | [mintyx-deploy-linux.tar.gz](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-linux.tar.gz) |

All builds and `SHA256SUMS` are published on [GitHub Releases](https://github.com/Link2theWorld/mintyx/releases).

### 2. Launch the deployer

Double-click the `.exe` on Windows, or unzip and double-click `mintyx-deploy` on macOS. A terminal window opens and launches the local deployment UI in your browser—keep the window open until deployment finishes.

First-launch OS prompts:
- **Windows**: When SmartScreen appears, click **More info** → **Run anyway**.
- **macOS 15+**: Click **Done**, then open **System Settings → Privacy &amp; Security**, scroll to the bottom, and click **Open Anyway**.
- **macOS 14 and earlier**: Control-click `mintyx-deploy` → **Open**.

See [Deployer Guide](docs/deployer.md#第一次打开被系统拦住) for antivirus false positives and checksum verification.

### 3. Deploy in one click

1. Enter your VPS IP, SSH port, username, and password (or private key), then click **Connect**.
2. Under **Choose a client**, pick the client you will use, then pick the server's region and click **Deploy**. Mintyx checks the OS, uploads the panel, installs Xray-core and Caddy (for NaiveProxy), and registers the systemd service automatically.
   Deploying a new server for Myntra, you can also enter a domain that already points at it under **Domain (optional)** (with no CDN proxy such as Cloudflare in front of it): the deployer then adds a NaiveProxy line and a Hysteria2 line on that domain, and the panel gets their certificate from Let's Encrypt.
3. When it finishes:
   - **Myntra** (the default): the page reads **Added to Myntra on this computer**. The server and its line are already in [Myntra](https://github.com/Link2theWorld/Myntra) on this computer, so click **Connect** in Myntra and you are online. From then on, manage the server in Myntra under **Profiles › Servers**; you do not need the deployer again.
   - **Other clients**: scan the QR code or copy the link into your client app. The page lists which app to install on each system.
4. Save the one-time admin password shown at the end.
5. If your provider's console has a "security group" or "firewall", allow the ports the page names there too (with a domain, also TCP 80 and the Hysteria2 UDP port), or the lines will not connect.
6. To manage the panel in a browser, click **Open panel**.

For Myntra, install and open it once on the same computer before you deploy, so the deployer can add the server to it. Deployed first? Install Myntra, then click **Try pairing again** on the page.

If a server reads **Needs pairing again** in Myntra, connect to it in the deployer with the address and SSH port Myntra shows, leave the client on Myntra, tick **Re-pair only** and click **Deploy**. Its visitors and lines stay as they are; the server is only paired with Myntra again. See [Deployer Guide](docs/deployer.md#重新配对到-myntra).

**Server requirements**: 64-bit Linux (`x86_64` or `arm64`) with `systemd`, accessible via `root` or a `sudo`-capable user. When renting a VPS, Debian 12 or Ubuntu 24.04 is the easiest pick.

## What's Inside

- **Seven Inbound Protocols**: VLESS + REALITY, VLESS + XHTTP, Hysteria2, NaiveProxy (via managed Caddy with reproducible builds and zero-downtime unix-socket reloads), Shadowsocks 2022, SOCKS5, and TCP/UDP port forwarding. REALITY (`443/tcp`) and Hysteria2 (`443/udp`) coexist cleanly on the same server, and NaiveProxy can sit behind REALITY sharing port `443`. NaiveProxy and Hysteria2 lines can have the panel get and renew their certificate from Let's Encrypt, or use certificate files already on the server.
- **Self-Healing REALITY Cover Sites**: Automatically selects valid TLS 1.3 + HTTP/2 X25519 cover sites based on your server's region, excluding overused targets. Rechecks every 6 hours and rotates seamlessly without changing your keys or short IDs.
- **Visual Route Graph**: Guests, lines, outbound exits, and the internet laid out on an interactive canvas—drag a line to reroute traffic through another server link, WireGuard (e.g. Cloudflare WARP config paste), or a secondary NIC.
- **Ordered Routing Rules**: Route by guest, line, domain, IP, protocol, or source to Direct, Block, or a specific outbound exit, with per-guest defaults and fallback exits.
- **Guests &amp; Sharing**: Manage per-device or per-person access with traffic quotas, expiry dates, automatic monthly resets, last-active timestamps, subscription URLs, and multi-server subscription merging.
- **Reachability &amp; Health Monitoring**: Periodic reachability probes distinguish network blocks from host outages, with email alerts for status changes, disk pressure, or memory pressure.
- **Attack Log &amp; Abuse Reports**: Aggregates port scans and brute-force login attempts by source and type, with one-click English abuse report generation.
- **One-Click Host Apps**: Install common host tools like Nginx and Docker, and AI agents like Claude Code and Codex, from the panel.
- **Native [Myntra](https://github.com/Link2theWorld/Myntra) Pairing**: Choose Myntra when you deploy and the server and its line are paired straight into the Myntra desktop client on that computer, where you can manage the server from then on: Myntra makes each server a desktop like macOS that also opens terminals and starts installed software from its icon. When the panel is reachable from the internet (say, on your own domain over HTTPS), a connection code from Settings works too.
- **Crafted Themes**: Light, Dark, Midnight, plus **Myntra Sky** (matching the Myntra client) and mobile-friendly layouts.

## How Mintyx Compares

| Capability | Mintyx | Traditional panels (`3x-ui` / `x-ui`) | Manual SSH + JSON scripts |
|---|---|---|---|
| **Setup flow** | Desktop GUI deployer over SSH, zero terminal commands | Copy-paste SSH shell install script | Manual package, TLS &amp; config setup |
| **NaiveProxy (Caddy)** | First-class managed Caddy + unified traffic/quota accounting | Not built-in | Manual Caddy + forwardproxy build |
| **REALITY cover sites** | Auto-picked by region, rechecked every 6h, auto-rotated | Manual SNI/dest selection | Manual selection &amp; maintenance |
| **Routing &amp; Exits** | Visual drag-and-drop Route Graph + ordered rules + WireGuard paste | Raw JSON / form tables | Hand-edited Xray routing JSON |
| **Client ecosystem** | Built-in pairing &amp; shared theme with [Myntra](https://github.com/Link2theWorld/Myntra) | Generic share links only | Generic share links only |
| **Migration** | One-command import from `3x-ui` (clients keep existing links) | — | Manual rebuild |

## FAQ

### How does Mintyx differ from `3x-ui`?
Mintyx is written from scratch in Go and React with zero code or schema from `3x-ui`. It is purpose-built for a single person managing their own server—replacing raw JSON forms with a desktop one-click deployer, managed NaiveProxy (Caddy), self-healing REALITY cover sites, and a visual drag-and-drop route graph.

### Can I migrate from `3x-ui` without breaking existing client configs?
Yes. Mintyx includes a one-command importer that migrates your inbounds, clients, outbounds, and routing rules so existing devices keep working without re-importing links. See [Migrating from 3x-ui](docs/import-3xui.md).

### How does Mintyx work with Myntra?
[Myntra](https://github.com/Link2theWorld/Myntra) is the companion leak-proof NaiveProxy desktop client for Windows and macOS. Leave the client on Myntra when you deploy and the deployer pairs the server straight into Myntra on that computer, where you can then manage its lines, visitors and the whole server. The two share the **Myntra Sky** theme.

### Why won't Chinese websites open through the server?
The panel probably has **Block traffic to mainland China** on under **Settings → Traffic rules**. It blocks `geosite:cn` and `geoip:cn` on every line; panels deployed with earlier versions have it on by default, new ones have it off. Turn it off to reach Chinese websites through the server (in Myntra: that server's **Manage › Panel settings**). Behind a relay, turn it off on every Mintyx server along the way. You can also have your client send Chinese websites direct, such as Myntra's **China direct**, but those sites then see your real IP.

### Does Mintyx work with scripts or AI agents?
Yes. The deployer also exposes a non-interactive CLI documented in [Deployer CLI](docs/deployer.md#命令行给脚本和-ai-agent-用), and the panel ships a full [HTTP API](API.md).

## Documentation

- [Deployer Guide](docs/deployer.md): What the deployer changes on your server and computer, password recovery, uninstall, and [CLI for scripts &amp; AI agents](docs/deployer.md#命令行给脚本和-ai-agent-用)
- [Migrating from 3x-ui](docs/import-3xui.md): One-command migration keeping existing client links intact
- [SPEC.md](SPEC.md): Full functional specification
- [API.md](API.md): Panel HTTP API reference

## Build from Source

Requires Go 1.27 and Node.js 26:

```sh
scripts/build-deployer.sh
```

The resulting deployer binaries land in `dist/` with both `amd64` and `arm64` panel binaries embedded. See [Deployer Guide](docs/deployer.md#构建).

The Caddy binary used for NaiveProxy lines is built reproducibly and verified against `build/caddy-naive/SHA256SUMS`:

```sh
build/caddy-naive/build.sh --check
```

## Feedback &amp; Contact

Found a bug or want to propose a feature? Open an [Issue](https://github.com/Link2theWorld/mintyx/issues) or submit a Pull Request. For everything else, email [i@fand.dev](mailto:i@fand.dev).

## License

[GPLv3](LICENSE). Bundled handwritten UI fonts (Long Cang, Caveat) are licensed under the SIL Open Font License 1.1 (`web/src/assets/fonts/`). Xray-core (MPL 2.0) and `caddy-naive` (Caddy + `klzgrad/forwardproxy`, Apache-2.0) are downloaded and run as separate binaries under their respective licenses.

---

**Not supported for use in mainland China.**

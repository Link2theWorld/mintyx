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

[Video Walkthrough](#video-walkthrough) · [Quick Start](#quick-start) · [What's Inside](#whats-inside) · [Compare vs 3x-ui](#how-mintyx-compares) · [FAQ](#faq) · [Knowledge Base](docs/README.md) · [llms.txt](llms.txt)

</div>

---

**Not supported for use in mainland China.**

Mintyx is a personal VPS panel written completely from scratch in Go and React—zero legacy `3x-ui` / `x-ui` code, zero hand-edited JSON configs. Open the desktop deployer on your own computer, enter your server's SSH credentials, click once, and get a clean panel with your first working line in minutes.

## Video Walkthrough

3 minutes covering one-click deployment, core features, and capabilities unique to Mintyx:

https://github.com/user-attachments/assets/86d28c96-c89a-4ff3-a594-acabcf82d8ec

## Quick Start

### Option A — Deploy directly inside Myntra (Recommended for Myntra users)

[Myntra](https://github.com/Link2theWorld/Myntra) (developed in `Link2theWorld/Myntra`; [`client/`](client/) here is a copy synced from its `main` every hour) includes a **built-in SSH server deployer**—no separate deployer download is needed:

1. Download **Myntra** (`Myntra-*-windows-*-setup.exe` or `Myntra-*-macos-*.dmg`) from [GitHub Releases](https://github.com/Link2theWorld/mintyx/releases) (or [Link2theWorld/Myntra Releases](https://github.com/Link2theWorld/Myntra/releases)).
2. Open **Add Server → Deploy New Server**, enter your VPS IP, SSH port, root/sudo credentials, region, and an optional domain (pointing directly to the VPS for automatic Let's Encrypt NaiveProxy + Hysteria2 lines).
3. Click **Deploy**. Myntra instructs your VPS to download the standalone `mintyx-linux-amd64` / `mintyx-linux-arm64` server binary directly from GitHub Releases, verifies its SHA-256 checksum, sets up Xray-core, Caddy, and `mintyx-link`, and pairs the server straight into Myntra in memory.
4. Save the one-time admin password shown at the end. You can later re-pair SSH credentials, upgrade `mintyx` / `xray` / `caddy-naive`, or reset the admin password directly from the server's settings in Myntra.

### Option B — Standalone desktop deployer or Linux server binary (any client, scripts, or browser-only panel)

#### 1. Download the standalone deployer or server binary

| Target | Download |
|---|---|
| Windows 10 / 11 (desktop deployer) | [mintyx-deploy-windows.exe](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-windows.exe) |
| macOS Apple Silicon &amp; Intel (desktop deployer) | [mintyx-deploy-macos.zip](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-macos.zip) |
| Linux `x86_64` (desktop/CLI deployer) | [mintyx-deploy-linux.tar.gz](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-linux.tar.gz) |
| Linux `x86_64` VPS (standalone server binary with embedded Web UI) | [mintyx-linux-amd64](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-linux-amd64) |
| Linux `arm64` VPS (standalone server binary with embedded Web UI) | [mintyx-linux-arm64](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-linux-arm64) |

All builds and `SHA256SUMS.txt` are published on [GitHub Releases](https://github.com/Link2theWorld/mintyx/releases).

#### 2. Launch the deployer

Double-click the `.exe` on Windows, or unzip and double-click `mintyx-deploy` on macOS. A terminal window opens and launches the local deployment UI in your browser—keep the window open until deployment finishes.

First-launch OS prompts:
- **Windows**: When SmartScreen appears, click **More info** → **Run anyway**.
- **macOS 15+**: Click **Done**, then open **System Settings → Privacy &amp; Security**, scroll to the bottom, and click **Open Anyway**.
- **macOS 14 and earlier**: Control-click `mintyx-deploy` → **Open**.

See [Deployer Guide](docs/deployer.md#第一次打开被系统拦住) for antivirus false positives and checksum verification.

#### 3. Deploy in one click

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

**Server requirements**: 64-bit Linux (`x86_64` or `arm64`) with `systemd`, accessible via `root` or a `sudo`-capable user. When renting a VPS, Debian 13 is the easiest pick. Fedora 45 deploys too, but without the panel's Apps page, which needs a system that uses apt.

## What's Inside

- **Seven Inbound Protocols**: VLESS + REALITY, VLESS + XHTTP, Hysteria2, NaiveProxy (via managed Caddy with reproducible builds and zero-downtime unix-socket reloads), Shadowsocks 2022, SOCKS5, and TCP/UDP port forwarding. REALITY (`443/tcp`) and Hysteria2 (`443/udp`) coexist cleanly on the same server, and NaiveProxy can sit behind REALITY sharing port `443`. NaiveProxy and Hysteria2 lines can have the panel get and renew their certificate from Let's Encrypt, or use certificate files already on the server.
- **Self-Healing REALITY Cover Sites**: Automatically selects valid TLS 1.3 + HTTP/2 X25519 cover sites based on your server's region, excluding overused targets and sites behind public CDNs, and tries each candidate from mainland China first. Rechecks every 6 hours and rotates seamlessly without changing your keys or short IDs.
- **Visual Route Graph**: Guests, lines, outbound exits, and the internet laid out on an interactive canvas—drag a line to reroute traffic through another server link, WireGuard (e.g. Cloudflare WARP config paste), or a secondary NIC.
- **Matched Round Trips**: Through a relay and a second server, a website measures a few milliseconds over TCP and the guest's 150 ms over TLS, which gives a proxy away. With Mintyx on both servers they can be made to agree; off by default, see [how it works](docs/PROTOCOLS_AND_ROUTING.md#5-matched-round-trips-on-two-server-chains).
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

- [Knowledge Base Index](docs/README.md): Complete structured guide index
- [Deployer Guide](docs/deployer.md): What the deployer changes on your server and computer, password recovery, uninstall, and [CLI for scripts &amp; AI agents](docs/deployer.md#命令行给脚本和-ai-agent-用)
- [Migrating from 3x-ui](docs/import-3xui.md): One-command migration keeping existing client links intact
- [Protocols &amp; Visual Routing](docs/PROTOCOLS_AND_ROUTING.md): VLESS REALITY, XHTTP, Hysteria2, NaiveProxy (Caddy), auto-healing cover sites &amp; Route Graph
- [Troubleshooting &amp; Myntra Pairing](docs/TROUBLESHOOTING.md): Firewall ports, Chinese sites in Global mode, re-pairing &amp; first-launch prompts
- [Bilingual FAQ](docs/FAQ.md) · [Security Policy](SECURITY.md) · [llms.txt](llms.txt) · [llms-full.txt](llms-full.txt)
- [SPEC.md](SPEC.md): Full functional specification
- [API.md](API.md): Panel HTTP API reference

## Repository Layout, Build &amp; Release Modes

This repository serves as the unified monorepo for both the Mintyx server and the Myntra client, while the client itself is developed and released in `Link2theWorld/Myntra`:

- **Root (`cmd/`, `internal/`, `web/`, `go.mod`)**: Clean-room Mintyx server, embedded React web panel (`web/` embedded into `cmd/mintyx`), and standalone `mintyx-deploy` SSH deployer—kept 100% free of GPL/AGPL dependencies so the server remains MIT-relicensable.
- **`client/`**: The [Myntra](https://github.com/Link2theWorld/Myntra) multi-platform client (under `client/LICENSE`, GPLv3), a copy of `Link2theWorld/Myntra` `main` (Concord edition, with its `concord` core submodule). `.github/workflows/sync-client.yml` refreshes it every hour with `scripts/import-client.sh` and fails pull requests that edit `client/` here; make client changes in Myntra.

### Build from Source

Requires Go 1.27 and Node.js 26 for the server &amp; standalone deployer:

```sh
scripts/build-deployer.sh
scripts/package-release.sh   # macOS: produces dist/release/{mintyx-linux-*,mintyx-deploy-*,SHA256SUMS.txt}
```

`dist/` receives both `mintyx-linux-amd64` / `mintyx-linux-arm64` (with `web/dist` embedded) and the desktop `mintyx-deploy` binaries. If you build `go build ./cmd/mintyx-deploy` directly without embedding the payload, you can still deploy any published server version with `mintyx-deploy deploy -release-tag <tag> [-release-sha256 <sha256>]`. See [Deployer Guide](docs/deployer.md#构建).

Xray and the Caddy binary used for NaiveProxy lines are built reproducibly and verified against `build/xray/SHA256SUMS` and `build/caddy-naive/SHA256SUMS`:

```sh
build/xray/build.sh --check
build/caddy-naive/build.sh --check
```

### Release Workflows

- **Unified Same-Version Release (`v2.0.0+` tags, `.github/workflows/unified-release.yml`)**: Builds the server + web panel + `mintyx-deploy`, pins the exact `mintyx-linux-{amd64,arm64}` SHA-256 digests into the Myntra `client/` build via `--dart-define`, publishes the unified Server + Client release on `Link2theWorld/mintyx`. Myntra's own releases are unchanged.
- **Standalone Server &amp; Deployer Release (`mintyx-v*` / `server-v*` / `v0.*` / `v1.*` tags or `workflow_dispatch`, `.github/workflows/build.yml`)**: Publishes standalone `mintyx-linux-amd64`, `mintyx-linux-arm64`, `mintyx-deploy-*`, and `SHA256SUMS.txt`.
- **Standalone Client Release &amp; Sync (`client-v*` tags / `workflow_dispatch`, `.github/workflows/client.yml` + `sync-client.yml`)**: Runs Myntra client checks when `client/**` changes and builds client releases from the monorepo; `sync-client.yml` pulls `Link2theWorld/Myntra` `main` into `client/` every hour. Myntra stays the source of the client and keeps its own `v*` and `concord-v*` releases.

## Feedback &amp; Contact

Found a bug or want to propose a feature? Open an [Issue](https://github.com/Link2theWorld/mintyx/issues) or submit a Pull Request. To ask how something works or talk ideas over, use the [Discussions](https://github.com/Link2theWorld/Myntra/discussions) shared with Myntra. For everything else, email [i@fand.dev](mailto:i@fand.dev).

## License

Root Mintyx server, React web panel, and `mintyx-deploy` (`cmd/`, `internal/`, `web/`): currently distributed under [GPLv3](LICENSE), authored clean-room with MIT-compatible dependencies only so the server remains MIT-relicensable; `client/` carries the Myntra client under `client/LICENSE` (GPLv3). Bundled handwritten UI fonts (Long Cang, Caveat) are licensed under the SIL Open Font License 1.1 (`web/src/assets/fonts/`). Xray-core (MPL 2.0, with two patches that are public under the same license, see [build/xray](build/xray/README.md)) and `caddy-naive` (Caddy + `klzgrad/forwardproxy`, Apache-2.0) are downloaded and run as separate binaries under their respective licenses.

---

**Not supported for use in mainland China.**

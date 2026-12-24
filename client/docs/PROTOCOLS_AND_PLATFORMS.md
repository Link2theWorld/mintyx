# Protocols, Platforms and Mintyx

Myntra connects to your own server over NaiveProxy, Hysteria2, TUIC, VLESS and other protocols. The desktop app is updated for Windows x64 and Macs with Apple silicon, and it can deploy a server and open it like a desktop.

---

## 1. NaiveProxy + Paired UDP / WebRTC Architecture

Myntra uses Chromium's network stack via [`cronet-go`](https://github.com/SagerNet/cronet-go) to connect to **NaiveProxy** servers over HTTPS (HTTP/2) or QUIC.

NaiveProxy carries TCP only, so UDP (WebRTC, STUN, QUIC, games) needs a second node:
- Add a **Hysteria2** (`hy2://`, `hysteria2://`), **TUIC**, or **Hysteria** node on the **same server address** as your NaiveProxy node.
- Myntra pairs them automatically so TCP and UDP leave from the **same exit IP**.
- If no matching UDP node exists on that host, **UDP is refused**, never sent directly.

### Supported Share Link Formats

```text
naive+https://user:password@example.com:443#Tokyo
naive+quic://user:password@example.com:443#Tokyo
hysteria2://password@example.com:443#Tokyo-UDP
```

Also supported: **VLESS** (REALITY / XHTTP), **TUIC**, **VMess**, **Trojan**, **Shadowsocks**, **AnyTLS**, and **SOCKS**, plus subscription imports and multi-hop chained proxies (`dialer-proxy`, visualized on the home world map).

---

## 2. Platform & Update-Tier Matrix

| Platform | Minimum OS | Packaging / Repo | Update Status |
|---|---|---|---|
| **Windows (x64)** | Windows 10+ | Installer (`-setup.exe`, recommended) or `-portable.zip` | Actively updated (`concord-v4.x`) |
| **macOS (Apple Silicon)** | macOS 12+ | `.dmg` (install in `/Applications`) | Actively updated (`concord-v4.x`) |
| **Android (arm64)** | Android 7.0+ | `.apk` ([Android Releases](https://github.com/Link2theWorld/Myntra/releases?q=android)) | Actively updated (`android-v1.x`, own versioning) |
| **Windows (ARM64)** | Windows 10+ | `-setup.exe` / `-portable.zip` | Frozen on [`concord-v3.5.0`](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0) |
| **macOS (Intel)** | macOS 12+ | `.dmg` | Frozen on [`concord-v3.5.0`](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0) |
| **Linux (Debian 13 / Ubuntu 26.04 x86_64)** | Debian 13 / Ubuntu 26.04 | `.deb` + signed `apt` repo (`deb/stable/`, `systemd-resolved`) | Frozen on [`concord-v3.5.0`](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0) |
| **Linux (Fedora x86_64)** | Fedora | GPG-signed `.rpm` + `dnf` repo (`rpm/stable/`) | Frozen on [`concord-v3.5.0`](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0) |
| **iOS (iPhone / iPad)** | iOS 15+ | Build & sign from source ([ios/README.md](../ios/README.md)) | Rebuild from `main` |

Note: Linux AppImage and `arm64` packages are intentionally excluded because AppImage's `nosuid` FUSE mount cannot safely install or run the privileged kill-switch Helper.

---

## 3. Your Server: Deploying and Managing It with Mintyx

You rent the server; Myntra does not provide one. [Mintyx](https://github.com/Link2theWorld/mintyx) is the self-hosted panel, by the same author, that Myntra deploys on it and pairs with. This part is for Windows and macOS.

1. **Deploy.** In Myntra, choose **Add server › Deploy with Mintyx**, or run the standalone `mintyx-deploy`. Enter the IP address, SSH port and password of a 64-bit Linux VPS, pick its region and deploy. With a domain that points straight at the server, you also get NaiveProxy and Hysteria2 lines with a Let's Encrypt certificate.
2. **Manage.** Paired servers appear in **Profiles › Servers**, with their health, lines, visitors, exits and routing, apps, attack records and logs.
3. **Open it like a desktop.** On a wide window, each server is a desktop. Since 4.2.0, files, Docker, websites (Nginx and Caddy), Fail2Ban, processes, traffic and speed tests have windows of their own, which need Mintyx 1.0.0 or later on the server. Terminals need Mintyx v0.9.1 or later.
4. **Run AI agents there.** Claude Code, Codex and Hermes Agent can be installed on the server. Claude Code and Codex have buttons to sign in, change the model, update and start in a chosen folder. The conversation stays in the terminal, and you bring your own accounts.
5. **Pair again.** If a server reads **Needs pairing again**, press **Re-pair server** on its page, or run the deployer with **Re-pair only** ticked. Accounts, lines and visitors stay as they are.
6. **Back up.** Backups can carry server pairings, sealed with a password. On a Mac, Touch ID can sign in to panels.

The kill switch protects the computer Myntra runs on, not the server. Web version: <https://link2theworld.github.io/Myntra/server-desktop/>

# Protocols, Supported Platforms & Mintyx Server Pairing

---

## 1. NaiveProxy + Paired UDP / WebRTC Architecture

Myntra uses Chromium's network stack via [`cronet-go`](https://github.com/SagerNet/cronet-go) to connect to **NaiveProxy** servers over HTTPS (HTTP/2) or QUIC, blending cleanly with browser TLS/HTTP2 fingerprints.

Because NaiveProxy carries TCP only, Myntra handles UDP (WebRTC, STUN, QUIC, games) with a **zero-leak pairing rule**:
- Add a **Hysteria2** (`hy2://`, `hysteria2://`), **TUIC**, or **Hysteria** node on the **same server address** as your NaiveProxy node.
- Myntra pairs them automatically so TCP and UDP leave from the **same exit IP**.
- If no matching UDP node exists on that host, **UDP is hard-refused**—it is never sent direct over your ISP.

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

## 3. Built-In Mintyx Server Deployment & Management

Myntra pairs natively with [Mintyx](https://github.com/Link2theWorld/mintyx) (self-hosted Xray & NaiveProxy VPS panel):

1. **One-click VPS deployment inside Myntra:** Open **Add Server → Deploy New Server** (or run standalone `mintyx-deploy`), enter your 64-bit Linux VPS IP, SSH port, and credentials, pick a region (plus an optional domain pointing directly to the VPS for automatic Let's Encrypt NaiveProxy + Hysteria2), and deploy.
2. **Manage servers without a browser:** Paired servers appear in **Profiles › Servers** with health checks, lines, visitors, exits/routing, host apps, attack records, and logs. Wide windows present each server as a macOS-like desktop with Activity Monitor charts and (on Mintyx v0.9.1+) interactive terminals and app launchers.
3. **Re-pairing:** If a server shows *Needs pairing again*, reconnect via the deployer with **Re-pair only** checked—accounts, lines, and visitors remain untouched.
4. **Backups & Touch ID:** macOS supports panel login keys with Touch ID; password-sealed backups can store and restore server pairings alone.

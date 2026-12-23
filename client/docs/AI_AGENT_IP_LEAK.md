# Stopping AI Agents & Scripts from Leaking Your Real IP

> **Short answer:** Run AI coding agents (Claude Code, Codex, Cursor, custom scripts, or CLI tools) on a **desktop computer** (Windows, macOS, or Linux) under a **standard user account** with Myntra connected in **Global** routing mode (and **Strict Mode** enabled if you want zero direct egress before connection). Never rely on a system proxy—or on an Android phone—for AI app privacy.

Web version: <https://link2theworld.github.io/Myntra/ai-agent-ip-leak/>

---

## Why Ordinary Proxy Clients Fail with AI Agents

Most proxy clients assume every program politely respects `HTTP_PROXY` / `HTTPS_PROXY` or the OS system proxy. AI coding agents, Node/Python/Go runtimes, and shell subprocesses routinely bypass those assumptions:

| Escape Mechanism | Ordinary System Proxy / TUN Client | Myntra (Desktop) |
|---|---|---|
| Subprocess ignores `HTTP_PROXY` / system proxy | Connects straight out via ISP | Forced TUN strict route captures all traffic; no system-proxy-only fallback |
| Binary binds the physical network adapter or opens raw sockets | Bypasses TUN route table | OS firewall (**WFP** / **pf** / **nftables**) drops every outbound packet outside the TUN |
| Direct DNS lookup to ISP or `8.8.8.8:53` | Leaks queried domains and real resolver | Port 53 outside the tunnel is blocked; lookups resolve server-side or via DoH inside TUN |
| Dual-stack IPv6 fallback | Leaks host's public IPv6 prefix | IPv6 rejected completely |
| UDP / QUIC / WebRTC / STUN probes | Often falls back to direct UDP | Routed via paired same-host Hysteria2/TUIC node, or hard-refused |
| Proxy core crashes mid-session | OS restores direct routes and leaks real IP | OS firewall rules outlive the core; machine stays offline instead of leaking |
| WSL 2 Linux agent on Windows | Often escapes via Hyper-V NAT | Machine policy pins WSL 2 to **VirtioProxy** + **Hyper-V firewall guard** |

---

## Recommended Desktop Configuration for AI Workloads

1. **Install properly (Windows):** Use the **installer** (`Myntra-<version>-windows-amd64-setup.exe`) into `Program Files`—do **not** use the portable zip from a user-writable directory when running untrusted tools (see [Honest Security Boundaries](#honest-security-boundaries)).
2. **Use a standard user account:** Never run your coding agent or terminal as Administrator / `root`.
3. **Keep routing on `Global`:** In `China direct` mode, requests to mainland-China domains (and overseas Tencent WeChat servers) bypass the tunnel and expose your real IP—including whenever an AI agent fetches a mainland URL or package mirror.
   - If Chinese sites fail to open in `Global` mode on an older Mintyx server, disable **Block traffic to mainland China** under **Profiles › Servers › Manage › Panel settings → Traffic rules** (on every Mintyx server in a relay chain).
4. **Enable `Strict Mode`:** Keeps the OS firewall block active even when Myntra is disconnected or restarting; lifting the block requires administrator approval. Strict Mode also freezes the LAN allowlist to the networks present when it was enabled.
5. **Keep WSL 2 updated on Windows:** If Myntra warns that WSL is too old for VirtioProxy or Hyper-V firewall coverage, run `wsl --update`. (Note: ICMP `ping` does not work inside WSL under VirtioProxy.)
6. **Check `My Fingerprint` (Windows & macOS):** Align system timezone, language, and region with your exit location, review high-risk cloud-syncing IMEs and privacy toggles, and verify what browsers report via the local browser check page.

---

## Why AI Apps Are NOT Recommended on Android

> **Warning:** Using AI apps such as Claude or ChatGPT on an Android phone is **not recommended** and may lead to account restrictions or bans.

Even with Android's system **Always-on VPN** and **Block connections without VPN** enabled, Android apps can still read:
- Device system language and timezone
- SIM carrier and SIM country code
- Whether a system VPN interface is active

Myntra cannot alter or mask those Android OS APIs. When they conflict with your exit IP, services may restrict or ban your account. Use AI apps on a desktop computer instead. See [android/README.md](../android/README.md).

---

## Honest Security Boundaries

Myntra lowers the chance of exposing your real IP—it does **not** guarantee anonymity or prevent service bans:
- Any process with administrator/`root` privileges can remove firewall rules (and on macOS, `pf` allows `root`-owned traffic because the core runs as `root`).
- Without Strict Mode, a process running in your user session that can automate GUI clicks can disconnect Myntra or edit your profiles/LAN allowlist.
- Windows Sandbox, Hyper-V VMs on the Default Switch, and bridged VMware/VirtualBox guests are outside coverage.
- Full threat model and disclaimers: [README.md#limitations](../README.md#limitations) and [README.md#disclaimer](../README.md#disclaimer).

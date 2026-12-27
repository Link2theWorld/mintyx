# AI Agents and Your Real IP Address

Run Claude Code, Codex, Cursor and scripts on a computer where Myntra is connected, under a standard user account, with routing on **Global**. While Myntra is connected, the system firewall blocks what does not go through the tunnel, whether or not the program respects a proxy.

Myntra is a free, open-source app for Windows and macOS that helps keep AI coding agents from leaking your real IP address. While it's connected, traffic goes through your own server by default, or the system firewall blocks it. You can also open that server like a desktop.

Web version: <https://link2theworld.github.io/Myntra/ai-agent-ip-leak/>

## Why a system proxy is not enough

A system proxy, or a variable such as `HTTP_PROXY`, works only for programs that choose to follow it. An AI agent also starts shells, package managers and other tools, and each one decides for itself.

| What a program might do | With only a system proxy | With Myntra on a desktop |
|---|---|---|
| Ignore `HTTP_PROXY` or the system proxy | Connects straight out | A TUN with strict routing captures its traffic |
| Bind the physical network adapter or open raw sockets | Connects straight out | The firewall blocks it (**WFP** on Windows, **pf** on macOS, **nftables** on Linux) |
| Ask the ISP's DNS server | Shows the names you look up | Plain DNS outside the tunnel is blocked; names are resolved on the server, or over DoH inside the tunnel |
| Use IPv6 | Can show your IPv6 address | Rejected |
| Send UDP, such as QUIC, WebRTC or STUN | Often goes out directly | Goes through a Hysteria2, TUIC or Hysteria node on the same server, or is refused |
| Keep running after the proxy crashes | Can connect straight out | The firewall rules outlive the core, so the computer stays offline |
| Run inside WSL 2 on Windows | Depends on how WSL is set up | WSL 2 is pinned to **VirtioProxy**, with a **Hyper-V firewall** rule behind it |

## Set up the computer

1. **On Windows, use the installer.** `Myntra-Concord-<version>-windows-amd64-setup.exe` goes into `Program Files`; keep it there, since TUN and the kill switch do not work from a folder that programs running as you can change. See [Limits](#limits).
2. **Use a standard user account.** Do not run the agent or its terminal as administrator or `root`.
3. **Keep routing on `Global`.** In `China direct` mode, mainland-China sites and the overseas Tencent servers WeChat uses see your real IP address, also when an agent opens them.
   - If Chinese sites do not open in `Global` mode, the server is probably blocking them. Turn off **Block traffic to mainland China** on the **Servers** page, under **Manage › Panel settings › Traffic rules**, on every Mintyx server along the way.
4. **Turn on `Strict mode`.** It keeps the block while Myntra is disconnected or restarting. Lifting it takes an administrator. It also holds the LAN allowlist to the networks it was turned on with.
5. **Keep WSL 2 up to date on Windows.** If Myntra says WSL is too old, run `wsl --update`. `ping` does not work inside WSL under VirtioProxy.
6. **Look at `My Fingerprint`** (Windows x64 and Macs with Apple silicon, 4.0.0 and later). It shows what sites and programs can read from this computer, and whether the time zone, language and region fit the exit.

## AI apps on Android

> **Using AI apps such as Claude or ChatGPT on an Android phone is not recommended and may get your account restricted or banned.**

Even with **Always-on VPN** and **Block connections without VPN** turned on, Android apps can read:

- the phone's language and time zone
- the SIM's carrier and country
- whether a VPN is on

Myntra can't change or hide any of this. Use AI apps on a computer instead. See the [Android notes](../android/README.md).

## Limits

Myntra lowers the chance of exposing your real IP address. It does **not** guarantee anonymity or keep your accounts from being banned.

- A program with administrator or `root` rights can remove the firewall rules.
- On macOS, 4.1.1 and later let only Myntra's own core past the block. Earlier versions let every `root` program past, and Intel Macs, which stay on 3.5.0, still do.
- Without strict mode, a program that can click Myntra's buttons can disconnect it. With or without it, a program running as you can edit your servers and profiles.
- Myntra protects the computer it runs on, not your server.
- Windows Sandbox, Hyper-V VMs on the Default Switch, and bridged VMware or VirtualBox guests are not covered.
- The full list is in the README, under [Limitations](../README.md#limitations) and [Disclaimer](../README.md#disclaimer).

<div align="center">

<img src="assets/images/icon.png" alt="Myntra icon: IP leak protection for AI coding agents" width="88">

# Myntra

**The world wrote back.**

Myntra is a free, open-source app for Windows and macOS that helps keep AI coding agents from leaking your real IP address. While it's connected, traffic goes through your own server by default, or the system firewall blocks it. You can also open that server like a desktop.

**Use in mainland China, account pools, model distillation and any fraud or abuse are prohibited.** See [Prohibited use](#prohibited-use).

**Using AI apps on an Android phone is not recommended: your account may be banned.** See the [Android notes](android/README.md).

[![Latest release](https://img.shields.io/github/v/release/Link2theWorld/Myntra?filter=concord-v*&style=flat-square&color=555)](https://github.com/Link2theWorld/Myntra/releases/latest)
[![License](https://img.shields.io/github/license/Link2theWorld/Myntra?style=flat-square&color=555)](LICENSE)

[普通话](README_zh_CN.md) · [粵語](README_yue.md) · **English** · [Русский](README_ru.md)

[Quick start](#quick-start) · [Download](#download) · [Features](#features) · [Limitations](#limitations) · [FAQ](#faq)

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="snapshots/myntra-home-dark.png">
    <img alt="Myntra's home screen with demo data: a world map shows the route traffic takes from this computer through Tokyo and Singapore to London. Below it are the connect button, exit IP, traffic card, routing and strict mode switches, and a row of server flags" src="snapshots/myntra-home.png" width="80%">
  </picture>
</p>

## Why Myntra

You let an AI agent write code and run commands on your computer, and you don't read every line it runs. It may ignore
your proxy settings, and so may any script it starts. Either one can bind your network adapter directly, query your
ISP's DNS server, or send UDP outside the proxy. One connection like that is enough to expose your real IP address.

So Myntra doesn't count on programs to behave. While it's connected, whatever doesn't go through the tunnel is blocked
by the operating system's firewall. [Limitations](#limitations) lists what it can't cover.

## Quick start

It is all clicking, with no commands to type. The red circles in the pictures mark what to click or fill in.

### Step 1: Rent a server

A server (also called a VPS) is a computer in a data center that stays on all the time, rented by the month. Websites
see you in whichever country it is in.

One choice matters when you order: pick **Debian 13** as the system. Fedora 45 connects too, but the server's App Center
does not work on it, so you could not install Claude Code and the like there.

Then find these three things in the provider's email or console and write them down:

| Write down | What it looks like |
| --- | --- |
| IP address | Four numbers, such as `203.0.113.8` |
| SSH port | Usually `22` |
| root password | Sent by the provider, or the one you set when ordering |

### Step 2: Install Myntra

Open the [download page](https://github.com/Link2theWorld/Myntra/releases/latest) and get the one file for your computer:

- **Windows**: the file ending in `windows-amd64-setup.exe`. Double-click it to install. If "Windows protected your PC"
  appears, click **More info**, then **Run anyway**.
- **Mac** (M1 or newer): the file ending in `macos-arm64.dmg`. Open it, drag Myntra into Applications, then open Myntra
  from Applications.

On first launch your computer asks for administrator approval. Allow it: this installs the kill switch. For any other
computer, see [Download](#download).

### Step 3: Fill in three things and let it install

On Myntra's home page, scroll down and click **Deploy with Mintyx**.

<p align="center"><img src="snapshots/quickstart-1-en.png" alt="Myntra's home page with no server yet, the Deploy with Mintyx button circled in red" width="640"></p>

Enter what you wrote down in step 1: ① the IP address, ② the root password, then ③ click **Deploy**. Leave the rest
alone; change the port only if yours is not 22.

<p align="center"><img src="snapshots/quickstart-2-en.png" alt="The deploy window: 1 is the IP address, 2 is the password, 3 is the Deploy button" width="380"></p>

Wait a few minutes and keep Myntra open. When it says **Server deployed**, it is ready: ① click **Copy password** and
keep it somewhere safe, as it is shown only this once; ② click **Done**.

<p align="center"><img src="snapshots/quickstart-3-en.png" alt="The finished window: 1 is Copy password, 2 is Done" width="400"></p>

### Step 4: Click the big round button

Back on the home page, click the big round button in the middle. When the line on the map starts to move, the little lock
is closed and the IP on the left is your server's, you are connected.

<p align="center"><img src="snapshots/quickstart-4-en.png" alt="The home page once connected, with demo data: a line on the map runs from this computer to Tokyo, and the big round button is circled in red" width="640"></p>

From then on, just open Myntra and click that button.

### Troubleshooting

- **Connected, but websites will not load.** On your provider's website, find the "security group" or "firewall" and allow
  the TCP port shown in the window when the deployment finished (usually 443).
- **Printers, NAS or screen casting stopped working.** The LAN is blocked by default; add those devices to the LAN
  allowlist in Settings › General, as [Features](#features) explains.
- **Chinese websites will not open.** The server probably has **Block traffic to mainland China** on, as servers deployed
  with earlier versions do by default. In that server's **Manage › Panel settings**, turn it off under **Traffic rules**;
  if traffic passes through a relay, turn it off on every Mintyx server along the way. **China direct** opens them too,
  but those sites then see your real IP, including when an AI agent on this computer visits them.
- **A server reads Needs pairing again.** On the **Servers** page, under **Managed by me**, click **Re-pair server** on it and enter the server's
  password once more. Its accounts, lines and visitors stay as they are.

<details>
<summary><b>More: family devices, NaiveProxy, servers you already have, the standalone deployer</b></summary>

- **Managing the server.** **Managed by me** on the **Servers** page shows whether it is healthy and lets you add a visitor for a family
  member's device.
- **Other systems.** Any other 64-bit Linux with systemd works too.
- **NaiveProxy.** By default you get one VLESS + REALITY line. It needs no domain or certificate and carries UDP itself,
  which is enough for most people. For NaiveProxy, have a domain that points at the server (not behind a CDN proxy such as
  Cloudflare's) and enter it under **Domain pointing to this VPS** when you deploy. That adds a NaiveProxy line and a
  Hysteria2 line on the same domain to carry UDP, and the panel gets and renews their certificate from Let's Encrypt. If
  your provider has a security group, also allow TCP 80 and the ports of these two lines.
- **Servers you deployed before.** With a panel on Mintyx v0.8.0 or later, open the server from the **Servers** page, go to **Lines**, click
  **Add line**, and add a NaiveProxy line and a Hysteria2 line on the same domain, each with **Certificate** set to **Get
  automatically**. Tap the banner that appears once a line is made to use it on this computer.
- **Deploying outside Myntra.** There is also a standalone deployer; see
  [Mintyx's quick start](https://github.com/Link2theWorld/mintyx#quick-start). Install Myntra on the same computer and
  open it once first, so the deployer can add the server to it. If it says Myntra is not installed or pairing timed out,
  open Myntra and click **Try pairing again**.

</details>

## Features

### Leak protection

- **Kill switch at the firewall.** Windows Filtering Platform on Windows, pf on macOS, and nftables on Linux
  (Myntra Concord) block everything outside the TUN (including forwarded container and VM traffic on Linux). The block
  holds from boot until Myntra takes over and stays in place if the core crashes. Disconnecting or
  quitting lifts it until the next restart; pausing protection lifts it entirely and asks for an administrator.
  Only a pause goes unflagged: disconnected, or with a core that has no administrator rights, the home page and the
  tray icon show a red warning. Strict mode, on the home page and in Settings › General, keeps the block whenever Myntra is not connected; then only an administrator can
  let traffic out directly or turn strict mode off.
- **Router mode on desktop.** First check that your external router is this network's default gateway. Turn on
  **Router mode** on Home and confirm to disconnect Myntra's local proxy. Traffic follows the system network settings.
  Myntra cannot verify the exit, and your real IP may be exposed. Strict mode prevents this switch.
  Turning it off leaves Myntra disconnected. Connect to resume, or quit to end the mode without changing startup settings.
- **TUN always on, strict route forced.** There is no system-proxy-only mode to fall back to.
- **IPv6 blocked.** No IPv6 path exists for traffic to escape by.
- **DNS resolved on the server side.** Lookups go into the tunnel; TCP connections hand the domain to the server, and
  plain DNS on port 53 outside the tunnel is blocked.
- **WebRTC and other UDP.** NaiveProxy cannot carry UDP, so Myntra sends UDP (QUIC, WebRTC, games) through a
  Hysteria2, TUIC or Hysteria node on the same server, sharing one exit IP. Without such a node, UDP is refused. In
  China direct mode, apps' UDP to mainland-China destinations goes straight out, but a browser's does not: WebRTC would
  show web pages your real address. iOS does not say which app is connecting, so there a browser's goes straight out too.
- **Local network blocked by default.** The router's admin page, NAS, printers and screen casting are blocked too.
  Add the devices you use to the LAN allowlist in Settings › General. Finding screen casting targets, AirPlay devices
  and printers also needs 224.0.0.251 and 239.255.255.250, and AirDrop needs fe80::/10.
- **WSL 2 covered on Windows.** A machine policy pins WSL 2 to VirtioProxy networking, so Linux programs connect
  through Windows and meet the same block (ping does not work inside WSL), and the Hyper-V firewall holds back WSL
  guests that still come up in NAT. Myntra warns when the installed WSL is too old for either; run `wsl --update`.

### My Fingerprint

On Windows x64 and Apple silicon Macs, see what sites and programs can read from this computer and whether it fits the
exit. One button sets the system time zone, language and region to those of the exit, or of a persona you pick (a preset
country, time zone and language).

A privacy group shows whether location and ad tracking are on, what the computer is called and which input methods it
has; one that sends what you type to its maker is marked as high risk. It also lists root certificates added to this
computer, says whose they are and whether a computer in the exit's country would normally have them, removes one on request, and warns
you when the certificate of China's academic access channel is there, since that channel can decrypt what goes through
it. The browser check opens a page served by this computer; it only reads and does not alter the browser.

From 4.5.0 on, a Network & proxy group checks the hosts file, the ports this computer listens on and proxy environment
variables. On Windows it also checks DNS, time sync and remote access, and a System & security group checks Windows'
security settings, activation, developer mode, the administrator account and signs of a virtual machine.

From 5.0.0 on, a Real latency switch shows up when one of your servers sends traffic on through another. The TCP latency
a website measures is then the last server's, a few milliseconds, while the TLS latency is yours, and comparing the two
gives a proxy away. The switch sets both servers so that the two agree. Both need Mintyx 1.1.0 or later and pairing with
Myntra, and you have to reach the first over a REALITY or Naive line. The price is one more round trip for each new
connection. It only concerns latency; a website may tell a proxy by other means.

### Conversations at work

On Windows and macOS, the home page shows how many conversations Claude, Codex and Antigravity are running at once, in
three levels whose numbers you can change. A page behind it lists the other programs that connect to them, such as
coding apps, quota monitors, relays and scripts, with about how often. It only counts and warns, and reads the programs'
own records on this computer; no vendor publishes a number that is safe. On Windows, 4.5.0 and later also tell you when
a conversation keeps running behind a locked screen or in a remote session.

### Traffic and the network log

In the desktop app, click the **Traffic** card on the home page or open **Settings › Traffic**. Since 4.4.3, and on one
page since 4.4.4.

- **Usage.** Charts a day, week, month or year, and lists what each app, server and site used. Pick an app to see
  only the servers and sites it went to. Nothing is recorded until you choose **Start counting**. The record stays on this
  computer, is left out of backups and can be cleared at any time. Hourly detail is kept for 35 days, then merged into days.
- **Network log.** Shows which app sent each request, the site it went to and the server it used. Filter by app, server or
  state, or search for a domain. Only the latest 2000 since Myntra was opened are kept, and none are written to disk.

### Your server, opened like a desktop

- **Your own servers, managed in Myntra.** Servers deployed and paired with [Mintyx](https://github.com/Link2theWorld/mintyx)
  appear on the Servers page, under Managed by me. The overview says whether a server is fine and what needs fixing, and its lines,
  visitors, exits and routing, apps, attack records and logs are managed there too, with no browser.
- **A desktop for each server.** On a wide window each server is a desktop like macOS, where each function and each of
  the server's apps opens in its own window and Activity Monitor charts CPU, memory, disk and network use. On Mintyx
  v0.9.1 or later the desktop also opens terminals and starts installed software from its icon. On Mintyx v1.0.0 or
  later, files, Docker, websites, processes, traffic and speed tests each have a window, with no commands to type.
- **Claude Code, Codex and Hermes Agent on your server.** Install them from the server's App Center. Claude Code and
  Codex have buttons to sign in, change the model, update and choose the folder to start in; the conversation itself
  stays in the terminal, and you bring your own account. The buttons need Myntra 4.2.0 or later, and Mintyx
  v1.0.0 or later on the server. The kill switch protects the computer Myntra runs on, not the server.
- **Login keys and backups.** On a Mac, sign in to panels with a login key and Touch ID; backups can carry the server
  pairings, sealed with a backup password, and a restore can bring back the servers alone.

### Protocols and routing

- **NaiveProxy built in.** Myntra connects to a NaiveProxy server over HTTPS (HTTP/2) or QUIC, using Chromium's network
  stack through [cronet-go](https://github.com/SagerNet/cronet-go).
- **Two routing modes behind one switch.** Global (the default) sends everything to the server; China direct lets
  mainland-China destinations, and the overseas Tencent servers WeChat uses abroad, go straight out and sends the rest
  to the server. If Chinese websites will not open in Global mode, your server is probably blocking them (many servers
  block `geosite:cn`, as servers from earlier versions of Mintyx do by default); turn that block off on the server, as
  [Troubleshooting](#troubleshooting) shows. Use Global on a computer that runs AI agents.
- **A home page you read at a glance.** A world map draws the route from this computer to the exit. A chained proxy
  (`dialer-proxy`) shows every hop, and the route flows while connected. Below it, one big button connects and
  disconnects, beside the exit IP, the **Traffic** card with its speeds, and the switches for routing and strict mode.
  Each server is a flag: press one to move there or to change its protocol. Press the exit on the map to see which
  protocol its server uses to reach it, once that server is paired. Add a server by pasting a share link.

## How the leak protection works

| Path a program might try | What Myntra does |
| --- | --- |
| Ignoring the system proxy | All traffic is captured by the TUN, which strict routing keeps in charge. |
| Binding the physical adapter or opening raw sockets | The firewall blocks every packet that does not leave through the TUN. |
| Asking the ISP's DNS server | Port 53 outside the tunnel is blocked. The TUN answers with fake IPs and the real lookup happens on the server, or over DNS-over-HTTPS inside the tunnel. |
| IPv6 | Rejected. |
| WebRTC, STUN and other UDP | Carried by the paired UDP node on the same server, or refused. |
| The core crashing | The firewall rules outlive the core, so the machine stays offline instead of exposed. |

What may still leave outside the tunnel: loopback, DHCP and neighbour discovery, the devices on your LAN allowlist,
and the core's own connections, to your server and the few listed under [Limitations](#limitations).

The [knowledge base](docs/README.md) goes into more detail.

## How Myntra compares

| Capability | Myntra | Standard Clash clients | Typical commercial VPN |
| --- | --- | --- | --- |
| **Firewall kill switch** | OS-level WFP (Windows), pf (macOS) &amp; nftables (Linux), survives core crash &amp; boot | Usually TUN routing only; apps can bind physical NIC | App-managed, varies by vendor |
| **NaiveProxy (Chromium stack)** | Built-in via `cronet-go` (HTTP/2 &amp; QUIC) | Usually not built in | Rarely supported |
| **UDP / WebRTC protection** | Paired same-host Hysteria2 / TUIC node, or hard-refused | Depends on proxy &amp; user rules | VPN tunnel only |
| **WSL 2 coverage (Windows)** | VirtioProxy policy + Hyper-V firewall guard | Often leaks over NAT | Often requires manual config |
| **LAN isolation** | Blocked by default with explicit allowlist | Exposed by default | Varies |
| **Companion self-hosted panel** | [Mintyx](https://github.com/Link2theWorld/mintyx)'s deployer sets up and pairs the server in one click; manage it in Myntra | Manual subscription | Closed infrastructure |

## Supported links

Click **+** on the home page and paste a subscription or share link. QR codes, files and the other ways are on the Servers
page.

```text
naive+https://user:password@example.com:443#Tokyo
naive+quic://user:password@example.com:443#Tokyo
hysteria2://password@example.com:443#Tokyo-UDP
```

Hysteria2 (`hy2://`, `hysteria2://`), TUIC, VLESS, VMess, Trojan, Shadowsocks, AnyTLS and SOCKS links work too.
Give the NaiveProxy node and its UDP node the same server address and Myntra pairs them automatically.

## FAQ

### How do I stop an AI agent from leaking my real IP address?

Run the agent on a computer where Myntra is connected, under a standard user account. Claude Code, Codex, Cursor or a
script can ignore proxy settings, bind the physical adapter or open its own UDP sockets, and the firewall still drops
every packet that does not leave through the tunnel. Keep routing on Global: in China direct mode, the agent's
connections to mainland-China sites go straight out too.

### Does Myntra stop DNS, IPv6 and WebRTC leaks?

Yes. Plain DNS outside the tunnel is blocked and lookups happen on the server, IPv6 is rejected, and WebRTC/STUN goes
through the paired UDP node on the same server or is refused. [How the leak protection works](#how-the-leak-protection-works)
has the details.

### What happens if the connection drops or the core crashes?

The machine stays offline. The kill switch lives in Windows Filtering Platform, pf, or nftables, not in the app, so it
outlives the core and holds from boot until Myntra takes over.

### My computer is offline after removing Myntra

If Myntra is still installed, turn strict mode off in its settings. If it is gone, follow these steps, which need no
network:

1. Close any AI agent that is running. Afterwards Myntra no longer protects this computer, which connects directly from
   your real IP address.
2. If Myntra is still running, right-click its tray icon (menu bar icon on macOS) and choose Exit. Closing the window is
   not enough.
3. Open this page on another computer, save the command below in a text file, bring it over on a USB drive, then copy
   and paste it. If you only have a phone, type it by hand.

- **Windows portable version, 4.4.0 to 4.4.5**: before you delete the folder, double-click
  `Uninstall Myntra.exe` in it, choose Yes and press Enter. If "Windows protected your PC" appears, choose More info,
  then Run anyway. Once it says Done, delete the folder. If the folder is already gone, unpack the same zip again
  anywhere and run the program from there. For 4.3.0 and earlier, use the next entry.
- **Windows**: right-click Start, choose the entry marked Admin, then Yes. Paste this line and press Enter:

  ```powershell
  powershell -NoProfile -Command "Set-Variable ErrorActionPreference Stop; cd -LiteralPath (Split-Path ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\MyntraConcordHelper').ImagePath -replace '^\W|\W? --owner-sid.*')); .\MyntraConcordHelper uninstall; .\MyntraConcordHelper --release-kill-switch"
  ```

  By hand, these three lines are enough. Press Enter after each:

  ```powershell
  cd "C:\Program Files\Myntra Concord"
  .\MyntraConcordHelper uninstall
  .\MyntraConcordHelper --release-kill-switch
  ```

  If the first line cannot find the path, Myntra was probably in another folder: run `sc.exe qc MyntraConcordHelper`, see
  which folder `BINARY_PATH_NAME` gives, and replace the first line with it, as in
  `pushd "C:\Users\Me\Downloads\Myntra"`.

  Nothing is printed when it is done. If it prints `os error 5`, the window is not an administrator one: open the entry
  marked Admin and start again. If it prints any other error, check your typing first. If the computer is still offline,
  download the repair tool, [MyntraRepair-windows-amd64.exe](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-amd64.exe)
  ([arm64](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-arm64.exe) on an ARM
  PC) on another device, copy it over, run it and choose Yes. If "Windows protected your PC" appears, choose More info,
  then Run anyway.
- **macOS**: on an administrator account, open Terminal, paste this line, press Return and enter your login password,
  which does not show as you type:

  ```bash
  h='/Library/Application Support/Myntra Concord/MyntraConcordHelper'; sudo "$h" --release-kill-switch && sudo "$h" uninstall
  ```

  Nothing is printed after the password when it is done. If it prints `command not found` and the computer is still
  offline, download the repair tool, [MyntraRepair-macos.zip](https://github.com/Link2theWorld/Myntra/releases/download/v2.4.0/MyntraRepair-macos.zip)
  on another device, copy it over, unzip it, double-click `MyntraRepair.command` and enter your login password. If macOS
  will not open it, type `sudo sh ` with a trailing space in Terminal, drag `MyntraRepair.command` into the window,
  press Return and enter your password.
- **Linux (Myntra Concord)**: if the package is still installed, run:

  ```bash
  sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair
  ```

  If the files were deleted by hand, run:

  ```bash
  sudo sh -c 'systemctl disable --now myntra-concord-helper.service myntra-concord-bootguard.service 2>/dev/null; rm -f /etc/systemd/system/myntra-concord-helper.service /etc/systemd/system/myntra-concord-bootguard.service; systemctl daemon-reload 2>/dev/null; nft delete table inet myntra_killswitch 2>/dev/null; resolvectl revert myntra0 2>/dev/null; rm -rf /etc/myntra-concord /var/lib/myntra-concord /run/myntra-concord; true'
  ```

If the computer is still offline, restart it.

If web pages still do not open in a browser, the system proxy is probably still on, pointing at the app that was
deleted. Turn it off: on Windows, Settings → Network & internet → Proxy → Use a proxy server; on macOS, System Settings →
Network → the network in use → Details → Proxies.

Why it happens: removing Myntra with strict mode on, or deleting its files without its uninstaller or package manager,
leaves its block in place. That blocks the LAN too, except for devices on the allowlist. The steps above lift the block
and turn strict mode off, and on Windows give WSL back its network settings. The source of the repair tool is in
[`core/cmd/repair`](core/cmd/repair).

### Is Myntra a VPN? Do I need my own server?

It is not a VPN service: it brings no servers, so you need one of your own. It captures all traffic in a TUN, so it
covers the whole computer the way a VPN with a kill switch does. The easiest way to set up a server is to deploy it with
[Mintyx](https://github.com/Link2theWorld/mintyx), as [Quick start](#quick-start) shows. For NaiveProxy, add a
Hysteria2 or TUIC node on the same host to carry UDP.

### How is Myntra different from Clash clients?

Myntra is built to keep traffic inside the tunnel. It has no system-proxy mode: TUN and strict routing stay on, the
firewall blocks traffic that escapes the tunnel, and LAN access is blocked by default. NaiveProxy is built in.

### Is this related to Myntra, the fashion store?

No. Myntra (this project) is not affiliated with Myntra, the fashion store in India.

## Prohibited use

Myntra is built for one person protecting their privacy on their own computer. The following uses are prohibited:

- Any use in mainland China.
- Mass account registration, account farming or stockpiling, or running account pools.
- Distilling AI models, including collecting a model's answers in bulk to train another model.
- Buying, selling, renting or sharing accounts, or reselling or relaying API access.
- Evading a service's bans or anti-abuse measures, including returning with a new account or IP after a ban.
- Fake traffic, fake orders, promotion abuse, credential stuffing, abusive scraping and other automated abuse.
- Fraud, gambling, money laundering, spreading illegal content, and anything else that breaks the law where you are.

The project gives these uses no help of any kind. Issues, pull requests and questions about them are closed without
reply. Myntra will not take features built for scale or many accounts: multiple instances, a separate exit per
process, IP rotation or a command-line version are all declined. Anyone who uses Myntra this way bears the full legal
responsibility; the project and its developers have nothing to do with it.

Official builds come only from [this repository's releases](https://github.com/Link2theWorld/Myntra/releases) and the
package repositories the installers set up. Versions that others fork, modify or repackage are not connected with this
project. The project does not support them, and it opposes using them for anything on the list above.

## Disclaimer

- Myntra is a free, open-source tool. It provides no servers, nodes, subscriptions or network access service, and has no
  partnership, agency or guarantee relationship with anyone who does.
- Make sure using it is lawful in your country or region. How you use it, and what follows, is your own responsibility.
- It lowers the chance of exposing your real IP address. It does not guarantee anonymity or keep your accounts from being
  banned; see [Limitations](#limitations) for what it cannot cover. If being identified would put you in danger, do not
  rely on it alone.
- The desktop versions change the system's network and firewall settings. While the kill switch or strict mode is in
  effect, the computer may have no internet access. Turn strict mode off before uninstalling; if the computer stays
  offline afterwards, see the [FAQ](#my-computer-is-offline-after-removing-myntra).
- It is provided "as is", without warranty of any kind. To the maximum extent permitted by law, the developers and
  contributors are not liable for losses arising from using it or being unable to use it.
- The developers do not collect your subscriptions, nodes, browsing records or logs. Looking up the exit IP, testing the
  network and checking your fingerprint contact third-party sites, which see the IP address you are using at the time;
  when you are not connected, that is your real IP address.

The full statement is in the app under Settings › Disclaimer; each release carries the version that applies to it. It
does not limit any right GPL-3.0 grants you.

## Download

### Supported systems

| System | Supported versions | How to install | Updates |
| --- | --- | --- | --- |
| Windows | Windows 10 and later, x64 and ARM64 | Installer | x64 keeps updating; ARM64 stays on 3.5.0 |
| macOS | macOS 12 and later, Apple silicon and Intel | DMG | Apple silicon keeps updating; Intel stays on 3.5.0 |
| Linux (deb-based) | Debian 13, Ubuntu 26.04, x86_64 | `.deb` with its own apt repository | Keeps updating |
| Linux (rpm-based) | Fedora, x86_64 | `.rpm` with its own dnf repository | Keeps updating |
| iOS | iOS 15 and later, iPhone and iPad | No download: build and sign it on a Mac with your own Apple developer account, as [ios/README.md](ios/README.md) explains | Rebuild from source yourself |
| Android | Android 7.0 and later | `.apk` (arm64) from the [Android releases](https://github.com/Link2theWorld/Myntra/releases?q=android); see [android/README.md](android/README.md). **AI apps are not recommended on Android phones: your account may be banned** | Updated, with version numbers of its own |

iOS and Android let no app set up a firewall of its own, so the phone apps have no strict mode. The kill switch comes from
the system: on iOS it is on from the start, and on Android you turn it on in the system settings; see
[Limitations](#limitations).

### Get a release

Get the latest build from [GitHub Releases](https://github.com/Link2theWorld/Myntra/releases/latest).

| Platform | File |
| --- | --- |
| Windows 10 and later, x64 | `Myntra-Concord-<version>-windows-amd64-setup.exe` |
| macOS 12 and later, Apple silicon | `Myntra-Concord-<version>-macos-arm64.dmg` |
| Linux (Fedora, x86_64) | `Myntra-Concord-<version>-linux-amd64.rpm` |
| Linux (Debian 13 or Ubuntu 26.04, x86_64) | `Myntra-Concord-<version>-linux-amd64.deb` |

The platforms below stay on Myntra Concord 3.5.0 and get no later releases; download them from the
[3.5.0 release page](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0). Their in-app updates stay on 3.5.0 too.

| Platform | File |
| --- | --- |
| Windows 10 and later, ARM64 | `Myntra-Concord-3.5.0-windows-arm64-setup.exe`, or the `-portable.zip` |
| macOS 12 and later, Intel | `Myntra-Concord-3.5.0-macos-amd64.dmg` |

The Windows portable zip ended with 4.4.5; [Limitations](#limitations) explains why. To move to the installer, quit
Myntra, run `Uninstall Myntra.exe` in the portable folder, then install. Your servers and settings stay; strict mode is
turned off on the way, so turn it back on afterwards. Every release carries a `SHA256SUMS` file and its signature.

- **macOS:** open the dmg, drag Myntra into Applications and open it from there. Opened straight from the dmg, it
  cannot turn on the kill switch.
- **Windows:** the installer has no Microsoft code signature, so Windows may say "Windows protected your PC". Click
  **More info**, then **Run anyway**.
- **Linux (Fedora, Myntra Concord):** release `.rpm` packages and `dnf` repository metadata are GPG-signed with the
  **Myntra Concord rpm signing** key (fingerprint `E229C704ABB90E2264DB55830AA57416EDF040CF`, public key in
  [`linux/packaging/rpm/myntra-concord-rpm.asc`](linux/packaging/rpm/myntra-concord-rpm.asc) and published at
  `https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc`), and covered by
  `Myntra-Concord-<version>-SHA256SUMS` and `SHA256SUMS.sig`. Import the key and install the `.rpm` with `dnf`:

  ```bash
  sudo rpm --import https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc
  sudo dnf install ./Myntra-Concord-<version>-linux-amd64.rpm
  ```

  Installing the package configures `/etc/yum.repos.d/myntra-concord.repo` (`rpm/stable/` and `rpm/pre/` on GitHub
  Pages, with `gpgcheck=1` and `repo_gpgcheck=1`), so future updates arrive via `sudo dnf upgrade`, GNOME Software, or
  Myntra Concord's Helper-assisted in-app updater. On first launch, approve the administrator (polkit) prompt to
  register the Helper service and nftables kill switch. To uninstall cleanly (removing the systemd units,
  `inet myntra_killswitch` table, and `resolvectl` DNS rules):

  ```bash
  sudo dnf remove myntra-concord
  ```

- **Linux (Debian 13, Ubuntu 26.04, Myntra Concord):** only these two releases are supported. Install the downloaded
  `.deb` with `apt`:

  ```bash
  sudo apt install ./Myntra-Concord-<version>-linux-amd64.deb
  ```

  Installing the package adds `/etc/apt/sources.list.d/myntra-concord.sources` and the public key
  `/usr/share/keyrings/myntra-concord.asc` for the `deb/stable/` and `deb/pre/` repositories on GitHub Pages, signed with
  the same **Myntra Concord rpm signing** key (fingerprint `E229C704ABB90E2264DB55830AA57416EDF040CF`), so future updates
  arrive via `sudo apt update && sudo apt upgrade`, the system's software updater, or Myntra Concord's Helper-assisted
  in-app updater. The `.deb` file itself carries no GPG signature: check a download against
  `Myntra-Concord-<version>-SHA256SUMS` and `SHA256SUMS.sig`. The package depends on `systemd-resolved`, which Ubuntu
  already runs; Debian 13 does not install it by default, so `apt` adds it and it takes over `/etc/resolv.conf`. On first
  launch, approve the administrator (polkit) prompt to register the Helper service and nftables kill switch. To
  uninstall cleanly, also removing the repository configuration:

  ```bash
  sudo apt purge myntra-concord
  ```

- **iOS:** there is no download, because the App Store lists VPN apps only from organizations. To use Myntra on an
  iPhone or iPad, build and sign it yourself with a Mac and a paid Apple developer account, as
  [ios/README.md](ios/README.md) explains. Disconnect Myntra before you install a newer build.
- **Android:** download the `.apk` from the [Android releases](https://github.com/Link2theWorld/Myntra/releases?q=android),
  open it on the phone, then turn on the kill switch in the system settings, as
  [android/README.md](android/README.md) explains. Using AI apps such as Claude or ChatGPT on an Android phone is not
  recommended, because it may get your account banned or cause other problems: Android apps can read the phone's
  language, time zone and SIM details and can tell that a VPN is on, and Myntra can't change or hide any of that.

## Build from source

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50, [Go](https://go.dev/dl/) 1.27 and
[Rust](https://rustup.rs/) installed through rustup. Each platform builds on its own host.

```bash
git clone --recursive https://github.com/Link2theWorld/Myntra.git
cd Myntra
flutter pub get
dart tool/package.dart                    # installer and portable zip on Windows, dmg on macOS
dart tool/package.dart --targets=zip      # Windows portable zip only, no Inno Setup needed
```

Packages land in `dist/`. The Go core, the NaiveProxy library and the Rust helper are compiled as part of the Flutter
build. The Windows installer needs [Inno Setup](https://jrsoftware.org/isinfo.php) 6; macOS needs Xcode and Node.js.

There is no iOS download: the App Store lists VPN apps only from organizations. [ios/README.md](ios/README.md) explains
how to build the iOS app and sign it with your own Apple developer account. [android/README.md](android/README.md) covers
building the Android app.

## Limitations

- The firewall rules need administrator rights to install, and a process with the same rights can remove them. Run
  agents and untrusted tools as a standard user.
- On macOS, version 4.1.1 and later let out only Myntra's own core. Intel Macs stay on 3.5.0, whose pf rules let every
  connection owned by root pass, so on those Macs a program running as root can bypass the kill switch.
- On macOS the kill switch needs an administrator account and the app in Applications, not run from its disk image.
- The core takes commands only from the Myntra app installed beside it, or on macOS the app its administrator copy
  was installed from, which it recognises by its file, so that check is only as strong as the permissions on the app's
  files. The macOS app, which updates itself in place, leaves those files to you. On Windows those files include the
  helper, a service Windows starts as SYSTEM at every boot, so from 4.5.0 on the helper runs only from Program Files or
  another folder that only administrators can change. Installed anywhere else, Myntra has no TUN and no kill switch,
  which is also why there is no portable zip any more. Even in Program Files, the check sees which program is asking,
  not what code runs inside it, so a program running as you can still run its own code inside Myntra and command the
  core, which has administrator rights, from there. On macOS no install location makes the check hold against a program
  running as you.
- iOS gives apps no firewall, so the iOS app has no strict mode, and its kill switch relies on iOS itself: a lost tunnel
  comes back by itself, and traffic is held back until then. The local network, calls and push notifications go around
  it, and once you disconnect, traffic goes straight out. [The iOS notes](ios/README.md#how-ios-differs) list the other
  differences.
- On Android the kill switch comes from the system, and you turn it on in Android's VPN settings. While it is off,
  traffic goes out directly after a disconnect or a failure. There is no strict mode either. Android apps can read the
  phone's SIM, time zone and more, and can tell that a VPN is on, so using AI apps on an Android phone is not
  recommended: your account may be banned. [The Android notes](android/README.md#how-android-differs) list the other
  differences.
- In China direct mode, mainland-China destinations see your real IP by design. Use Global mode when that matters.
- Without strict mode, disconnecting, quitting, or starting Myntra without auto-connect lets traffic out directly until
  the next restart, with no administrator prompt. A program that can click Myntra's own buttons can do the same.
- Strict mode, on Windows installs, macOS, and Linux (Myntra Concord), closes that. While it is on, nothing goes out until Myntra connects, not
  the core's own connections either, so subscriptions, updates and speed tests wait for a connection. Letting traffic
  out directly asks for an administrator and lasts until Myntra connects or starts again, or the computer restarts.
  Turning strict mode on asks for nobody, so a program can turn it on and leave the machine offline. The Windows
  prompt names only MyntraConcordHelper: decline an administrator prompt you did not start yourself.
- Servers, profiles and the LAN allowlist are yours to edit, so an agent running as you can edit them too: it can add
  a server it controls, which then sees your real IP, or allow your router, which tells any program your public IP
  over UPnP or NAT-PMP. Strict mode keeps the LAN allowlist to the networks it was turned on with.
- On Windows, connections accepted from outside, and their replies, are not blocked. On macOS, since 4.1.1, other
  devices may be unable to reach file sharing or remote login on the Mac while the block is on, unless they are on the
  LAN allowlist.
- Health checks of a group's `DIRECT` members, and geodata downloads the core makes before the tunnel is up, go out
  directly.
- **Linux packaging scope:** **Myntra Concord** ships for `x86_64` only: a GPG-signed `.rpm`
  for Fedora (`Myntra-Concord-<version>-linux-amd64.rpm`, signing fingerprint `E229C704ABB90E2264DB55830AA57416EDF040CF`)
  and a `.deb` for Debian 13 and Ubuntu 26.04 only (`Myntra-Concord-<version>-linux-amd64.deb`); AppImage and `arm64`
  packages are not provided. AppImage is excluded because its FUSE mount sets
  `nosuid` and lives in a user-writable archive, so it cannot safely install or run the privileged Helper.
- **Linux firewall reload window:** operations that flush or replace the kernel's nftables ruleset
  (`firewall-cmd --reload`, `systemctl restart nftables`, or `nft flush ruleset`) temporarily clear Myntra's
  `inet myntra_killswitch` table. The Helper monitors for table removal and automatically re-applies the rules, but a
  brief race window exists between the flush and re-application during which packets could leave directly if the tunnel
  is down. Any process with root privileges can also alter or delete the nftables table.
- **GNOME without AppIndicator:** on GNOME desktops without an AppIndicator/StatusNotifier shell extension, such as Fedora
  Workstation and Debian 13 (Ubuntu ships one), the system tray icon is not visible. Closing the window hides it to the
  background; re-launch **Myntra Concord** from the application launcher (or run `myntra-concord`) to bring the window
  back.
- **Linux updates:** RPM installs with the privileged Helper active support in-app updates and rollbacks: the Helper
  verifies both `SHA256SUMS`/`.sig` and the pinned RPM GPG signature (`E229C704ABB90E2264DB55830AA57416EDF040CF`) before
  applying the local `.rpm` through `dnf` (working even while the kill switch is active). Updates are also published to
  the signed GitHub Pages `dnf` repository configured by `/etc/yum.repos.d/myntra-concord.repo` (`rpm/stable/` and
  `rpm/pre/`). For `.deb` installs, the Helper verifies `SHA256SUMS`/`.sig` and the package's name, architecture and
  version, then installs the local `.deb` with `apt-get` (also while the kill switch is active, waiting while Ubuntu's
  unattended upgrades hold the package lock); `apt upgrade` updates from `deb/stable/` and `deb/pre/` as well. Without an
  active Helper, the updater falls back to opening the release download page.
- **Linux uninstall and manual deletion:** removing the package with `sudo dnf remove myntra-concord` or `sudo apt purge myntra-concord` lifts the kill
  switch, removes the `myntra-concord-helper.service` and `myntra-concord-bootguard.service` units, deletes the
  `inet myntra_killswitch` table, and reverts `resolvectl` DNS on `myntra0`. If files are deleted manually while strict
  mode is on, use the Linux emergency repair command in the [FAQ](#my-computer-is-offline-after-removing-myntra) to
  restore network access.
- Windows Sandbox, Hyper-V VMs on the Default Switch and bridged VMware or VirtualBox guests are not covered.
- The Windows uninstaller removes the helper service, lifts the block, turns strict mode off, and, where it can, gives
  WSL back the policies and Hyper-V firewall settings it had before Myntra, except those an administrator has changed
  since. `Uninstall Myntra.exe` in the portable zips of 4.4.0 to 4.4.5 does the same. Removing
  Myntra without either leaves all of these in place. On macOS,
  deleting the app leaves the block, the helper that runs as root and its copy of the core, and a program an
  administrator account puts where the app was can command that helper. To remove Myntra this way, quit it, run the
  command in the [FAQ](#my-computer-is-offline-after-removing-myntra), then delete the files; if they are already
  gone, the same command cleans up. Downgrading to a version without the WSL guard leaves the WSL policies and firewall
  settings, which the older version cannot undo: uninstall the newer version before installing the older one, or, if it
  is already installed, use the repair tool in the FAQ.

## Acknowledgements

Thanks to the [FlClash](https://github.com/chen08209/FlClash) contributors for the original GPL-3.0 code, to
[Concord](https://github.com/concord-net/concord) for the desktop proxy core, and to
[mihomo](https://github.com/MetaCubeX/mihomo) for the core of the iOS and Android apps and earlier desktop
versions.
NaiveProxy support comes from [NaiveProxy](https://github.com/klzgrad/naiveproxy) and
[cronet-go](https://github.com/SagerNet/cronet-go).

## License

Myntra is released under the [GPL-3.0 license](LICENSE).

## 联系 · Contact

用法和功能建议请到[讨论区](https://github.com/Link2theWorld/Myntra/discussions)，软件出错请提 [Issue](https://github.com/Link2theWorld/Myntra/issues/new/choose)，也欢迎 Pull Request；其他事情请发邮件到 [i@fand.dev](mailto:i@fand.dev)。

Questions and feature ideas: [Discussions](https://github.com/Link2theWorld/Myntra/discussions). Bugs: open an [issue](https://github.com/Link2theWorld/Myntra/issues/new/choose). Pull requests are welcome. Anything else: [i@fand.dev](mailto:i@fand.dev).

<p align="center"><a href="https://github.com/Link2theWorld">Link to the World</a></p>

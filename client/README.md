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

If something goes wrong, see the [FAQ](#faq).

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

## Download

Open the [download page](https://github.com/Link2theWorld/Myntra/releases/latest) and pick the one file for your device:

| Your device | Which file |
| --- | --- |
| Windows 10 and later (x64) | The one ending in `windows-amd64-setup.exe` |
| Mac with an M1 or newer chip, macOS 12 and later | The one ending in `macos-arm64.dmg` |
| Debian 13, Ubuntu 26.04 (x86_64) | The one ending in `linux-amd64.deb` |
| Fedora (x86_64) | The one ending in `linux-amd64.rpm` |
| Android 7.0 and later | The `.apk` from the [Android releases](https://github.com/Link2theWorld/Myntra/releases?q=android); see the [Android notes](android/README.md) |
| iPhone and iPad, iOS 15 and later | No download: build it yourself on a Mac, as the [iOS notes](ios/README.md) explain |

<details>
<summary><b>Windows and Mac: what to watch for</b></summary>

- **Windows**: the installer has no Microsoft code signature, so "Windows protected your PC" may appear. Click **More info**, then **Run anyway**.
- **Mac**: drag Myntra into Applications and open it from there. Opened straight from the dmg, it cannot turn on the kill switch.
- **Coming from the Windows portable zip**: it ended with 4.4.5. Quit Myntra, run `Uninstall Myntra.exe` in the portable folder, then install. Your servers and settings stay; turn strict mode back on afterwards.

</details>

<details>
<summary><b>Linux: install and uninstall</b></summary>

**Debian 13, Ubuntu 26.04**

```bash
sudo apt install ./Myntra-Concord-<version>-linux-amd64.deb
```

On Debian 13 this also installs `systemd-resolved`, which takes over `/etc/resolv.conf`. To uninstall:

```bash
sudo apt purge myntra-concord
```

**Fedora**

```bash
sudo rpm --import https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc
sudo dnf install ./Myntra-Concord-<version>-linux-amd64.rpm
```

To uninstall:

```bash
sudo dnf remove myntra-concord
```

On first launch, approve the administrator prompt: this installs the kill switch. Later versions arrive with your system updates, or you can update inside Myntra.

</details>

<details>
<summary><b>Older computers: Intel Macs and Windows on ARM</b></summary>

These two stay on 3.5.0 and get no more updates. Download from the [3.5.0 release page](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0):

- Intel Mac: `Myntra-Concord-3.5.0-macos-amd64.dmg`
- Windows on ARM: `Myntra-Concord-3.5.0-windows-arm64-setup.exe`

</details>

<details>
<summary><b>For developers: build from source</b></summary>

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

For iOS, see [ios/README.md](ios/README.md); for Android, [android/README.md](android/README.md).

</details>

## Features

Click a title to open it.

<details>
<summary><b>Leak protection</b>: the system firewall blocks what doesn't go through your server</summary>

- **Kill switch.** It blocks from boot until Myntra takes over, and stays in place if the core crashes. Disconnecting or quitting lifts it until the next restart; while disconnected, the home page and the tray icon show a red warning.
- **Strict mode.** While it is on, everything is blocked whenever Myntra is not connected, and only an administrator can let traffic out directly or turn it off.
- **The whole computer, always.** TUN and strict routing stay on. There is no system-proxy-only mode to fall back to.
- **DNS and IPv6.** Domains are looked up on the server side, and plain DNS on port 53 outside the tunnel is blocked. IPv6 is off.
- **WebRTC and other UDP.** They go through the same server and share one exit IP. If a line cannot carry UDP itself, as with NaiveProxy, a Hysteria2, TUIC or Hysteria node on the same server does; without one, UDP is refused. In China direct mode, apps' UDP to mainland-China destinations goes straight out, but a browser's does not; iOS does not say which app is connecting, so there a browser's goes straight out too.
- **Local network blocked by default.** To use the router's admin page, NAS, printers or screen casting, add them to the LAN allowlist in Settings › General.
- **WSL 2 covered on Windows.** Myntra warns when the installed WSL is too old to cover; run `wsl --update`.
- **Router mode.** If your network already has an external router doing this job, turn this on from the home page. Myntra disconnects its local proxy and traffic follows the system network settings. Myntra cannot verify the exit, and your real IP may be exposed. Strict mode prevents this switch.

</details>

<details>
<summary><b>My Fingerprint</b>: what sites and programs can read from this computer</summary>

For Windows x64 and Macs with Apple silicon.

- One button sets the system time zone, language and region to those of the exit, or of a persona you pick.
- See whether location and ad tracking are on, what the computer is called and which input methods it has. One that sends what you type to its maker is marked as high risk.
- See the root certificates added to this computer, and remove the ones you don't want. The certificate of China's academic access channel is marked as high risk, with a warning when you connect, since that channel can decrypt what goes through it.
- **Software (since 5.2.0).** Lists the programs on this computer that risk controls notice, 62 in all. Android emulators, multi-account browsers, app cloners, auto-clickers, memory editors and running remote control programs are marked red; virtual machines, other proxies, private networks, packet capture and the like yellow. It only tells you: nothing is hidden or removed. Web pages can hardly read this list, and being on it does not mean an account will be banned.
- Check the hosts file, the ports this computer listens on, proxy environment variables and remote access. On Windows, also DNS, time sync, security settings and signs of a virtual machine.
- **Real latency.** When one of your servers sends traffic on through another, the TCP and TLS latency a website measures do not match, which gives a proxy away. This switch makes the two agree, at the price of one more round trip for each new connection. Both servers need Mintyx 1.1.0 or later and pairing, and you have to reach the first over a REALITY or Naive line. It only concerns latency; a website may tell a proxy by other means.

</details>

<details>
<summary><b>Conversations at work</b>: how many Claude, Codex and Antigravity are running at once</summary>

For Windows and macOS. The home page shows three levels whose numbers you can change; the page behind it lists the other programs that connect to them and about how often. On Windows, it also tells you when a conversation keeps running behind a locked screen or in a remote session.

It only counts and warns, and reads records on this computer. No vendor publishes a number that is safe.

</details>

<details>
<summary><b>Traffic and the network log</b>: what each app used and where it went</summary>

In the desktop app, click the **Traffic** card on the home page.

- **Usage.** What each app, server and site used in a day, week, month or year. Nothing is recorded until you choose **Start counting**; the record stays on this computer and can be cleared at any time.
- **Network log.** Which app sent each request, the site it went to and the server it used. Only the latest 2000 since Myntra was opened are kept, and none are written to disk.

</details>

<details>
<summary><b>Your server, opened like a desktop</b>: no commands and no browser needed</summary>

For Windows x64 and Macs with Apple silicon.

- Servers deployed and paired with [Mintyx](https://github.com/Link2theWorld/mintyx) appear on the Servers page, under Managed by me. Manage their lines, visitors, exits and routing, apps, attack records and logs there.
- On a wide window each server is a desktop like macOS. Files, Docker, websites, processes, traffic, speed tests and terminals each have a window.
- Install Claude Code, Codex and Hermes Agent from the server's App Center. The first two have buttons to sign in, change the model, update and choose the folder to start in; the conversation stays in the terminal, and you bring your own account.
- The server needs Mintyx v1.0.0 or later. The kill switch protects the computer Myntra runs on, not the server.
- On a Mac, sign in to panels with a login key and Touch ID. Backups can carry the server pairings, sealed with a backup password.

</details>

<details>
<summary><b>Lines and routing</b>: which links work, and Global versus China direct</summary>

- **Global (the default)** sends everything to the server. Use it on a computer that runs AI agents.
- **China direct** lets mainland-China destinations, and the overseas Tencent servers WeChat uses abroad, go straight out and sends the rest to the server.
- **Adding a line.** Click **+** on the home page and paste a subscription or share link. NaiveProxy, Hysteria2, TUIC, VLESS, VMess, Trojan, Shadowsocks, AnyTLS and SOCKS all work, and so do chained proxies (`dialer-proxy`).

```text
naive+https://user:password@example.com:443#Tokyo
naive+quic://user:password@example.com:443#Tokyo
hysteria2://password@example.com:443#Tokyo-UDP
```

Give the NaiveProxy node and its UDP node the same server address and Myntra pairs them automatically.

</details>

<details>
<summary><b>How the leak protection works</b></summary>

| Path a program might try | What Myntra does |
| --- | --- |
| Ignoring the system proxy | All traffic is captured by the TUN, which strict routing keeps in charge. |
| Binding the physical adapter or opening raw sockets | The firewall blocks every packet that does not leave through the TUN. |
| Asking the ISP's DNS server | Port 53 outside the tunnel is blocked. The TUN answers with fake IPs and the real lookup happens on the server, or over DNS-over-HTTPS inside the tunnel. |
| IPv6 | Rejected. |
| WebRTC, STUN and other UDP | Carried by the paired UDP node on the same server, or refused. |
| The core crashing | The firewall rules outlive the core, so the machine stays offline instead of exposed. |

On the desktop, the firewall is WFP on Windows, pf on macOS and nftables on Linux. What may still leave outside the tunnel: loopback, DHCP and neighbour discovery, the devices on your LAN allowlist, and the core's own connections, to your server and the few listed under [Limitations](#limitations). The [knowledge base](docs/README.md) goes into more detail.

</details>

<details>
<summary><b>How Myntra compares</b></summary>

| Capability | Myntra | Standard Clash clients | Typical commercial VPN |
| --- | --- | --- | --- |
| **Firewall kill switch** | OS-level WFP (Windows), pf (macOS) &amp; nftables (Linux), survives core crash &amp; boot | Usually TUN routing only; apps can bind physical NIC | App-managed, varies by vendor |
| **NaiveProxy** | Built into the core (HTTP/2 &amp; QUIC), with the TLS handshake of Chrome 159 | Usually not built in | Rarely supported |
| **UDP / WebRTC protection** | Paired same-host Hysteria2 / TUIC node, or hard-refused | Depends on proxy &amp; user rules | VPN tunnel only |
| **WSL 2 coverage (Windows)** | VirtioProxy policy + Hyper-V firewall guard | Often leaks over NAT | Often requires manual config |
| **LAN isolation** | Blocked by default with explicit allowlist | Exposed by default | Varies |
| **Companion self-hosted panel** | [Mintyx](https://github.com/Link2theWorld/mintyx)'s deployer sets up and pairs the server in one click; manage it in Myntra | Manual subscription | Closed infrastructure |

</details>

## Cores and protocol

The desktop core comes in two branches:

| Branch | Core | Status |
| --- | --- | --- |
| `main` | Based on [Concord](https://github.com/concord-net/concord) | The release you download today |
| `dev` | [Mynthe](https://github.com/Link2theWorld/mynthe), written by us, source public | In preparation, nothing to download yet |

<details>
<summary><b>The two cores compared</b>: Mynthe starts with about half the memory of Concord</summary>

Lower is better in every row.

| Test | Concord (`main`) | Mynthe (`dev`) |
| --- | --- | --- |
| Memory at start | 21.8 MB | **11.7 MB** |
| Memory with 1,000 idle connections | 38.4 MB | **23.6 MB** |
| CPU time, 8 downloads at once | 0.50 s | **0.23 s** |
| Total time, 8 downloads at once | 1.98 s | **1.85 s** |
| CPU time, 500 small requests | **0.21 s** | 0.24 s |
| Time until a new page opens after a Hysteria2 line dies | 30 s | **2.5 s** |
| 5 MB upload with 3% packet loss (WireGuard) | 15 s | **2.6 s** |

The first five rows use VLESS. Everything ran inside one 3-core Linux server, so these are not internet speeds. Mynthe has only just had its first public version, and nobody outside the project has audited it. [All results](https://github.com/Link2theWorld/mynthe/blob/main/e2e/results/2027-01-01.json)

</details>

<details>
<summary><b>2Simple, our own protocol</b>: closer to a real browser than NaiveProxy, and much faster uploads under packet loss</summary>

[2Simple](https://github.com/Link2theWorld/2simple) is an encrypted transport protocol we made ourselves. It will work in Myntra once `dev` runs on Mynthe. `main` cannot use it.

| Test | 2Simple | NaiveProxy |
| --- | --- | --- |
| Told apart from a browser by the start of a connection | **43%** | 100% |
| Told apart from a browser by the whole connection | **86%** | 100% |
| 4 MB upload, 1% packet loss | **2.5–4.2 s** | 14–21 s |
| 2 MB upload, 5% packet loss | **7–10 s** | 35–42 s |
| 50 small connections at once, with packet loss | **0.3–0.45 s** | 0.5–0.7 s |
| 50 small connections at once, no packet loss | about 1.0 s | **about 0.42 s** |

**What makes it look more like a browser:**

- Small pieces of data go out in the rhythm of a real browser, padded to matching lengths.
- A connection is replaced after ten to twenty requests instead of being used forever.
- A visitor without the right password only sees an ordinary web page.
- It only uses certificates issued to your domain by a trusted authority, never self-signed ones.

**Where it still falls short:**

- Someone who watches a whole connection can still tell most of the time.
- Downloads are close to NaiveProxy, which is slightly faster. Web browsing uses about a third more traffic.
- It is a prototype. It has had no security audit and no test on a real long-distance line.

The percentages come from our own detection program, on TCP without packet loss, set so that 1% of real browser connections are flagged by mistake. Speeds were measured on a simulated line with a 150 ms round trip and 100 Mbps, with Linux clients on both sides. On a Mac the upload advantage is smaller.

</details>

## FAQ

<details>
<summary><b>Connected, but websites will not load</b></summary>

On your provider's website, find the "security group" or "firewall" and allow the TCP port shown in the window when the deployment finished (usually 443).

</details>

<details>
<summary><b>Printers, NAS or screen casting stopped working</b></summary>

The LAN is blocked by default. Add those devices to the LAN allowlist in Settings › General. Finding screen casting targets, AirPlay devices and printers also needs `224.0.0.251` and `239.255.255.250`, and AirDrop needs `fe80::/10`.

</details>

<details>
<summary><b>Chinese websites will not open</b></summary>

The server probably has **Block traffic to mainland China** on, as servers deployed with earlier versions do by default. In that server's **Manage › Panel settings**, turn it off under **Traffic rules**; if traffic passes through a relay, turn it off on every Mintyx server along the way.

**China direct** opens them too, but those sites then see your real IP, including when an AI agent on this computer visits them.

</details>

<details>
<summary><b>A server reads Needs pairing again</b></summary>

On the **Servers** page, under **Managed by me**, click **Re-pair server** on it and enter the server's password once more. Its accounts, lines and visitors stay as they are.

</details>

<details>
<summary><b>How do I stop an AI agent from leaking my real IP address?</b></summary>

Run the agent on a computer where Myntra is connected, under a standard user account. Claude Code, Codex, Cursor or a
script can ignore proxy settings, bind the physical adapter or open its own UDP sockets, and the firewall still drops
every packet that does not leave through the tunnel. Keep routing on Global: in China direct mode, the agent's
connections to mainland-China sites go straight out too.

</details>

<details>
<summary><b>What happens if the connection drops or the core crashes?</b></summary>

The computer stays offline instead of falling back to your real IP. The kill switch lives in the system firewall, not in the app, so it outlives the core.

</details>

<details>
<summary><b>Is Myntra a VPN? Do I need my own server?</b></summary>

It is not a VPN service: it brings no servers, so you need one of your own, which [Quick start](#quick-start) sets up. It covers the whole computer the way a VPN with a kill switch does.

</details>

<details>
<summary><b>Is this related to Myntra, the fashion store?</b></summary>

No. Myntra (this project) is not affiliated with Myntra, the fashion store in India.

</details>

### My computer is offline after removing Myntra

If Myntra is still installed, turn strict mode off in its settings.

<details>
<summary><b>If it is already gone, open the repair steps (no network needed)</b></summary>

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

</details>

## Limitations

- A program with administrator rights can remove the firewall rules. Run agents and untrusted tools as a standard user.
- Without strict mode, disconnecting, quitting, or starting Myntra without auto-connect lets traffic out directly until the next restart.
- In China direct mode, mainland-China sites see your real IP. Use Global mode when that matters.
- An AI agent running as you can also edit Myntra's servers, profiles and LAN allowlist.
- The phone apps have no strict mode. Using AI apps on an Android phone is not recommended: your account may be banned.

<details>
<summary><b>All limitations, by system</b></summary>

**Every computer**

- A program that can click Myntra's own buttons can disconnect it too, with no administrator prompt. Strict mode closes that: nothing goes out until Myntra connects, so subscriptions, updates and speed tests wait as well. Letting traffic out directly then asks for an administrator, and lasts until Myntra connects or starts again, or the computer restarts.
- Turning strict mode on asks for nobody, so another program can turn it on and leave the computer offline.
- An AI agent can add a server it controls, which then sees your real IP, or allow your router, which tells any program your public IP over UPnP or NAT-PMP. Strict mode keeps the LAN allowlist to the networks it was turned on with.
- The core takes commands only from the Myntra app installed beside it. That check sees which program is asking, not whose code runs inside it, so a program running as you can still run its own code inside Myntra and command the core, which has administrator rights, from there.
- Health checks of a group's `DIRECT` members, and geodata downloads the core makes before the tunnel is up, go out directly.

**Windows**

- The administrator prompt names only MyntraConcordHelper. Decline any you did not start yourself.
- TUN and the kill switch work only when Myntra is installed in Program Files or another folder that only administrators can change, which is also why there is no portable zip any more.
- Connections accepted from outside, and their replies, are not blocked.
- Windows Sandbox, Hyper-V VMs on the Default Switch and bridged VMware or VirtualBox guests are not covered.
- Remove Myntra with its uninstaller, which lifts the block, turns strict mode off and gives WSL back its settings where it can. Deleting the files leaves all of these in place. Before going back to a version without the WSL guard, uninstall the newer one first.

**macOS**

- The kill switch needs an administrator account and the app in Applications.
- The core's check recognises the app by its files, which you can change yourself, so no install location makes it hold against a program running as you.
- Intel Macs stay on 3.5.0, which lets every connection owned by root pass, so a program running as root can bypass the kill switch.
- While the block is on, other devices may be unable to reach file sharing or remote login on the Mac, unless they are on the LAN allowlist.
- Deleting the app leaves the block and the helper that runs as root, and a program an administrator account puts where the app was can command that helper. To delete it, quit Myntra, run the command in the [FAQ](#my-computer-is-offline-after-removing-myntra), then delete the files.

**Linux**

- Packages are `x86_64` only, for Fedora, Debian 13 and Ubuntu 26.04. There is no AppImage.
- Anything that flushes or replaces the nftables rules, such as `firewall-cmd --reload`, clears the kill switch for a moment. Myntra puts it back by itself, but packets could leave directly in between if the tunnel is down.
- On GNOME without an AppIndicator extension, such as Fedora Workstation and Debian 13, there is no tray icon. Closing the window leaves the app in the background; open it again from the application launcher to bring the window back.

**Phones**

- On iOS the kill switch relies on the system and is on from the start: a lost tunnel comes back by itself, and traffic is held back until then. The local network, calls and push notifications go around it, and once you disconnect, traffic goes straight out. See [the iOS notes](ios/README.md#how-ios-differs).
- On Android you turn the kill switch on yourself in the system's VPN settings. While it is off, traffic goes out directly after a disconnect or a failure. Android apps can read the phone's language, time zone and SIM details and can tell that a VPN is on, and Myntra can't change that. See [the Android notes](android/README.md#how-android-differs).

</details>

## Prohibited use

Myntra is built for one person protecting their privacy on their own computer. The following uses are prohibited:

- Any use in mainland China.
- Mass account registration, account farming or stockpiling, or running account pools.
- Distilling AI models, including collecting a model's answers in bulk to train another model.
- Buying, selling, renting or sharing accounts, or reselling or relaying API access.
- Evading a service's bans or anti-abuse measures, including returning with a new account or IP after a ban.
- Fake traffic, fake orders, promotion abuse, credential stuffing, abusive scraping and other automated abuse.
- Fraud, gambling, money laundering, spreading illegal content, and anything else that breaks the law where you are.

<details>
<summary><b>No help, and no features, for any of these</b></summary>

The project gives these uses no help of any kind. Issues, pull requests and questions about them are closed without
reply. Myntra will not take features built for scale or many accounts: multiple instances, a separate exit per
process, IP rotation or a command-line version are all declined. Anyone who uses Myntra this way bears the full legal
responsibility; the project and its developers have nothing to do with it.

Official builds come only from [this repository's releases](https://github.com/Link2theWorld/Myntra/releases) and the
package repositories the installers set up. Versions that others fork, modify or repackage are not connected with this
project. The project does not support them, and it opposes using them for anything on the list above.

</details>

## Disclaimer

Myntra is a free, open-source tool provided "as is". How you use it, and what follows, is your own responsibility. It lowers the chance of exposing your real IP address, but does not guarantee anonymity or keep your accounts from being banned.

<details>
<summary><b>Read the full disclaimer</b></summary>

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

</details>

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

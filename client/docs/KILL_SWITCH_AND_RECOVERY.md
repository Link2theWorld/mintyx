# Kill Switch, LAN Allowlist and Recovery

While Myntra is connected, the system firewall blocks traffic that does not go through the tunnel. If the core crashes, the computer stays offline. If it is still offline after Myntra was removed, go to [section 3](#3-recovering-internet-access-after-removing-myntra).

Web version: <https://link2theworld.github.io/Myntra/kill-switch/>

---

## 1. How the Firewall Kill Switch Works Across Operating Systems

| OS | Firewall Engine | Scope & Persistence |
|---|---|---|
| **Windows 10/11** | Windows Filtering Platform (**WFP**) via privileged `MyntraConcordHelper` | Holds from boot until Myntra takes over; survives core crashes; covers WSL 2 via VirtioProxy policy + Hyper-V firewall guard |
| **macOS 12+** | **pf** (Packet Filter) | Holds from boot and survives core crashes; requires admin account and running from `/Applications` (not directly from the `.dmg`). Since 4.1.1, only Myntra's own core gets past the block. Intel Macs stay on 3.5.0, which still lets every `root` program past |
| **Linux (Myntra Concord)** | **nftables** (`inet myntra_killswitch` table) + `systemd` bootguard | Covers host traffic plus forwarded container and VM traffic on the host; briefly cleared if `firewall-cmd --reload` / `nft flush ruleset` runs until Helper re-applies |
| **Android 7.0+** | OS VPN Settings (no app firewall) | Enable **Always-on VPN** and **Block connections without VPN** (Android 8.0+) under Settings → General → Kill switch |
| **iOS 15+** | iOS VPN setting (no app firewall) | On by default under Settings → General → Kill switch. A lost tunnel reconnects by itself and traffic is held back until then. The local network, calls and push notifications go around it; no Strict Mode |

### Standard Kill Switch vs Strict Mode (Desktop)

- **Normal mode:** Disconnecting or quitting lifts the block until the next restart (with a red warning on the home page and tray icon). Pausing protection lifts the block explicitly after an administrator prompt.
- **Strict Mode:** Keeps the firewall block active whenever Myntra is not connected—blocking even Myntra's own subscription updates and speed tests until connected. Allowing direct internet access or turning Strict Mode off requires an administrator prompt. Turning Strict Mode on locks the LAN allowlist to its current networks.

---

## 2. Local Network (LAN) Isolation & Allowlist

By default, Myntra blocks all LAN traffic—including your router admin page, NAS, network printers, and screen casting—to stop local discovery or UPnP/NAT-PMP from revealing your public IP.

To allow specific local devices, add them under **Settings › General → LAN allowlist**:
- Add specific device IPs/CIDRs (avoid allowlisting your router unless necessary, since UPnP/NAT-PMP can expose your public IP to local apps).
- **Screen casting, AirPlay & mDNS/SSDP discovery:** add `224.0.0.251` and `239.255.255.250`.
- **AirDrop (macOS):** add `fe80::/10`.
- **File sharing and remote login into a Mac (4.1.1 and later):** add the devices that connect to it.

---

## 3. Recovering Internet Access After Removing Myntra

If desktop Myntra is still installed, turn **Strict Mode off** in its settings. If it is gone, follow these steps, which need no network:

1. Close any AI agent that is running. Afterwards Myntra no longer protects this computer, which connects directly from your real IP address.
2. If Myntra is still running, right-click its tray icon (menu bar icon on macOS) and choose **Exit**. Closing the window is not enough.
3. Open this page on another computer, save the command for your system in a text file, bring it over on a USB drive, then copy and paste it. If you only have a phone, type it by hand.

If the computer is still offline at the end, restart it.

### Windows portable version, 4.4.0 and later

1. Before you delete the folder, double-click `Uninstall Myntra.exe` in it, choose **Yes** and press Enter. If *Windows protected your PC* appears, choose **More info**, then **Run anyway**. The program removes the background service, lifts the block, turns Strict Mode off and restores WSL's network settings.
2. Once it says *Done*, close the window and delete the folder. If it stops halfway, it says at which step: restart the computer and run it again.

If the folder is already gone, unpack the same zip again anywhere and run the program from there. If another copy of Myntra on this computer still uses the service or the block, they stay with it. For 4.3.0 and earlier, follow the steps below.

### Windows

1. Right-click **Start**, choose the entry marked *Admin*, then **Yes**. Paste this line and press Enter:
   ```powershell
   powershell -NoProfile -Command "Set-Variable ErrorActionPreference Stop; cd -LiteralPath (Split-Path ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\MyntraConcordHelper').ImagePath -replace '^\W|\W? --owner-sid.*')); .\MyntraConcordHelper uninstall; .\MyntraConcordHelper --release-kill-switch"
   ```
   By hand, these three lines are enough. Press Enter after each:
   ```powershell
   cd "C:\Program Files\Myntra Concord"
   .\MyntraConcordHelper uninstall
   .\MyntraConcordHelper --release-kill-switch
   ```
   If the first line cannot find the path, Myntra was probably in another folder: run `sc.exe qc MyntraConcordHelper`, see which folder `BINARY_PATH_NAME` gives, and replace the first line with it, as in `pushd "C:\Users\Me\Downloads\Myntra"`.
2. Nothing is printed when it is done. If it prints `os error 5`, the window is not an administrator one: open the entry marked *Admin* and start again. If it prints any other error, check your typing first.
3. If the computer is still offline, download the repair tool, **`MyntraRepair-windows-amd64.exe`** ([amd64](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-amd64.exe) / [arm64](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-arm64.exe)) on another device, copy it over, run it and choose **Yes** (SmartScreen: *More info → Run anyway*).

### macOS

1. On an administrator account, open Terminal, paste this line, press Return and enter your login password. Run it too when you delete the app yourself.
   ```bash
   h='/Library/Application Support/Myntra Concord/MyntraConcordHelper'; sudo "$h" --release-kill-switch && sudo "$h" uninstall
   ```
2. Nothing is printed after the password when it is done. If it prints `command not found` and the computer is still offline, download the repair tool, [`MyntraRepair-macos.zip`](https://github.com/Link2theWorld/Myntra/releases/download/v2.4.0/MyntraRepair-macos.zip) on another device, copy it over, unzip it and double-click `MyntraRepair.command` (or run `sudo sh <path-to-MyntraRepair.command>` in Terminal).

### Web pages still do not open on Windows or macOS

If the block is gone but a browser still fails, the system proxy is probably still on, pointing at the app that was deleted. Turn it off: on Windows, *Settings → Network & internet → Proxy → Use a proxy server*; on macOS, *System Settings → Network → the network in use → Details → Proxies*.

### Linux (Myntra Concord)

- **Clean uninstall (recommended):**
  - Fedora: `sudo dnf remove myntra-concord`
  - Debian 13 / Ubuntu 26.04: `sudo apt purge myntra-concord`
- **Package still installed, stuck offline:**
  ```bash
  sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair
  ```
- **Files manually deleted (emergency one-liner):**
  ```bash
  sudo sh -c 'systemctl disable --now myntra-concord-helper.service myntra-concord-bootguard.service 2>/dev/null; rm -f /etc/systemd/system/myntra-concord-helper.service /etc/systemd/system/myntra-concord-bootguard.service; systemctl daemon-reload 2>/dev/null; nft delete table inet myntra_killswitch 2>/dev/null; resolvectl revert myntra0 2>/dev/null; rm -rf /etc/myntra-concord /var/lib/myntra-concord /run/myntra-concord; true'
  ```

### Why it happens

Removing Myntra with Strict Mode on, or deleting its files without its uninstaller or package manager, leaves its block in place. That blocks the LAN too, except for devices on the allowlist. These steps lift the block and turn Strict Mode off, and on Windows give WSL back its network settings. The repair tool's source is in [`core/cmd/repair`](../core/cmd/repair).

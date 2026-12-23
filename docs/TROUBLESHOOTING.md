# Troubleshooting & Myntra Pairing Guide

---

## 1. Websites Won't Load After Deploying

- **Most common cause:** Your VPS provider's web console has a **security group / cloud firewall** blocking the inbound ports.
- **Fix:** Open the exact TCP port shown on the deployer's finish page in your provider's firewall. If you configured a domain for NaiveProxy + Hysteria2, also allow **TCP 80** (for Let's Encrypt) and the **Hysteria2 UDP port**.

## 2. Chinese Websites Won't Open Through the Server (Global Mode)

- **Cause:** Panels deployed with earlier versions of Mintyx enabled **Block traffic to mainland China** (`geosite:cn` and `geoip:cn`) by default under **Settings → Traffic rules**.
- **Fix:** Turn off **Block traffic to mainland China** in **Settings → Traffic rules** (inside Myntra: open that server's **Manage › Panel settings → Traffic rules**). If traffic passes through a relay chain, disable it on **every Mintyx server** along the path.
- Note: Using client-side *China direct* also opens Chinese websites, but exposes your real IP to them—avoid *China direct* on computers running AI agents.

## 3. Myntra Pairing Timed Out or "Myntra Not Installed"

- **Before deploying:** Install and open [Myntra](https://github.com/Link2theWorld/Myntra) at least once on the same computer so the local pairing endpoint is active.
- **Already deployed first?** Install and open Myntra, then click **Try pairing again** on the deployer's finish page.

## 4. Server Shows "Needs Pairing Again" in Myntra

1. Open `mintyx-deploy` on your computer.
2. Connect to that server using the IP address and SSH port shown in Myntra.
3. Leave **Choose a client** set to **Myntra**, check **Re-pair only**, and click **Deploy**.
4. Existing accounts, lines, and visitors are completely preserved; only the Myntra pairing credentials are refreshed. See [deployer.md#重新配对到-myntra](deployer.md#重新配对到-myntra).

## 5. First-Launch OS Warnings for `mintyx-deploy`

- **Windows SmartScreen:** Click **More info → Run anyway** (verify SHA-256 against `SHA256SUMS.txt` first).
- **macOS 15+:** Click **Done**, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
- **macOS 14 and earlier:** Control-click `mintyx-deploy` → **Open**.
- Keep the terminal window open until deployment completes. See [deployer.md#第一次打开被系统拦住](deployer.md#第一次打开被系统拦住).

## 6. `3x-ui` Migration Refuses to Run

- `mintyx import-3xui -apply` intentionally refuses to write into a Mintyx panel that already contains lines, guests, outbounds, or rules. Deploy Mintyx cleanly without creating initial lines first, dry-run without `-apply` to inspect what converts, then run with `-apply`. Full reference: [import-3xui.md](import-3xui.md).

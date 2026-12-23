# Frequently Asked Questions · 常见问题（EN / 中文）

---

## English FAQ

### How does Myntra stop AI agents from leaking my real IP?
Run AI agents (Claude Code, Codex, Cursor, scripts) on desktop under a standard user account with Myntra connected in **Global** routing mode. Even if a process ignores proxy variables, binds the physical NIC, queries port 53 DNS directly, or opens UDP sockets, the OS firewall (WFP / pf / nftables) drops every packet outside the TUN. See [AI_AGENT_IP_LEAK.md](AI_AGENT_IP_LEAK.md).

### Does Myntra stop DNS, IPv6, and WebRTC leaks?
Yes. Plain DNS on port 53 outside the tunnel is blocked and lookups resolve server-side (or via DoH inside the tunnel), IPv6 is rejected completely, and WebRTC/STUN UDP traffic uses a paired Hysteria2/TUIC node on the same server—or is hard-refused if no UDP node is paired.

### What happens if the proxy core crashes or the machine reboots?
The firewall rules live in the OS (WFP, pf, or nftables), not inside the proxy process, so they outlive crashes and hold from boot until Myntra takes over. With **Strict Mode** enabled, the block also persists when disconnected.

### My computer has no internet after uninstalling Myntra—how do I fix it?
Uninstalling desktop Myntra with Strict Mode on—or deleting portable/Linux files manually—leaves the firewall block in place. Use `MyntraRepair` on Windows/macOS or `sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair` / the emergency nftables command on Linux. Exact commands: [KILL_SWITCH_AND_RECOVERY.md](KILL_SWITCH_AND_RECOVERY.md).

### Can I use Claude or ChatGPT on an Android phone with Myntra?
**Not recommended.** Android exposes system language, timezone, SIM carrier/country, and active VPN state to installed apps, and Myntra cannot hide them; mismatches can trigger account restrictions or bans. Use desktop instead.

### Does Myntra include servers or subscriptions?
No. Myntra is a free, open-source (GPL-3.0) client only. Deploy your own VPS in one click using its companion panel [Mintyx](https://github.com/Link2theWorld/mintyx), or import your own share links.

---

## 中文常见问题

### 1. Myntra 怎么防止 AI 助手（Claude Code / Codex / Cursor）泄露真实 IP、降低 AI 封号风险？
在电脑上使用**普通用户权限**运行 AI 助手和脚本，连接 Myntra 并保持路由模式为 **Global（全局）**，配合你自己的海外独立服务器出口（如干净的 VPS 或自备原生/住宅出口，Myntra 本身不提供任何节点）。即使程序忽略系统代理、直连物理网卡、向运营商发 53 端口 DNS 或开 UDP 套接字，操作系统防火墙（Windows WFP / macOS pf / Linux nftables）也会把隧道外的所有数据包全部丢弃。注意不要在运行 AI 助手的电脑上开「中国大陆直连」，同时可用「我的指纹」核对系统时区、语言与地区设置（注：Myntra 降低真实 IP 泄露概率，但不保证账号绝对不被封禁）。

### 2. 为什么不建议在安卓手机上用 Myntra 跑 Claude / ChatGPT？
因为安卓应用能直接读取手机的系统语言、时区、SIM 卡运营商与国家码，也能检测到 VPN 处于开启状态，这些信号 Myntra 无法修改或隐藏，容易导致账号受限或封号。请改在电脑上使用。

### 3. 卸载或删掉 Myntra 后电脑断网了怎么办？
在开启严格模式时卸载、或直接删除 Windows 便携版 / Linux 文件，系统防火墙封锁会留在原处。Windows 与 macOS 运行官方 `MyntraRepair` 修复工具，Linux 运行 `sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair` 或紧急修复命令即可解除，详见 [KILL_SWITCH_AND_RECOVERY.md](KILL_SWITCH_AND_RECOVERY.md)。

### 4. 连上以后局域网打印机、NAS、投屏不能用怎么办？
Myntra 默认阻断局域网访问以防隐私与 UPnP 泄露。请在「设置 › 通用 → 局域网白名单」添加需要访问的设备 IP；投屏/AirPlay/打印机发现需放行 `224.0.0.251` 与 `239.255.255.250`，macOS AirDrop 需放行 `fe80::/10`。

### 5. 哪些平台持续更新，哪些停留在 3.5.0？
Windows x64、macOS Apple Silicon 与 Android（arm64 APK，独立版本号）持续更新；Windows ARM64、Intel Mac 与 Linux（Debian 13 / Ubuntu 26.04 `.deb`、Fedora `.rpm`）停留在 Concord 3.5.0；iOS 需自行在 Mac 上编译签名。

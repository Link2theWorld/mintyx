# Frequently Asked Questions · 常见问题（EN / 中文）

---

## English FAQ

### How is Mintyx different from `3x-ui` or `x-ui`?
Mintyx is written completely from scratch in Go and React with zero code or database schema from `3x-ui`. It replaces SSH install scripts and raw JSON editors with a desktop GUI SSH deployer (`mintyx-deploy` or built directly into Myntra), first-class managed NaiveProxy (Caddy) with unified quota tracking, auto-healing REALITY cover sites rechecked every 6 hours, a visual drag-and-drop Route Graph, and native Myntra pairing.

### Can I migrate from `3x-ui` without breaking existing client links?
Yes. `mintyx import-3xui` reads `/etc/x-ui/x-ui.db` in read-only mode (never modifying 3x-ui), previews changes before applying, backs up `mintyx.db`, and imports VLESS REALITY, VLESS XHTTP, Hysteria2, TCP dokodemo-door tunnels, clients, quotas, outbounds, and routing rules so existing client share links keep working. See [import-3xui.md](import-3xui.md).

### What server OS does Mintyx require?
Any 64-bit Linux VPS (`x86_64` or `arm64`) running `systemd` with `root` or `sudo` SSH access. Debian 13 is the simplest choice; Fedora 45 works too, but without the panel's Apps page, which needs a system that uses apt.

### Do I need a domain name to use Mintyx?
Not for VLESS + REALITY—the deployer sets up a working VLESS + REALITY line automatically with no domain or certificate files. Provide a domain pointing directly at your VPS (not behind a CDN proxy) only if you want automatic Let's Encrypt **NaiveProxy + Hysteria2** lines.

### Can scripts or AI agents automate Mintyx?
Yes. `mintyx-deploy` ships a non-interactive CLI documented in [docs/deployer.md](deployer.md#命令行给脚本和-ai-agent-用), and the panel exposes a full [HTTP API](../API.md).

---

## 中文常见问题

### 1. Mintyx 和 `3x-ui` 有什么区别？适合个人海外 VPS 自建节点吗？
Mintyx 是用 Go + React 从零全新编写的自托管 VPS 面板（适合个人和亲友免命令行一键自建节点），不含任何 `3x-ui`/`x-ui` 历史代码。用图形化桌面 SSH 部署器取代手敲命令和手改 JSON，原生托管 Caddy NaiveProxy 并统一统计流量配额，支持 VLESS REALITY 伪装站 6 小时自动巡检轮换、可视化拖拽路由图与 WireGuard/WARP 出口，以及与 [Myntra](https://github.com/Link2theWorld/Myntra) 无缝配对。

### 2. 从 `3x-ui` 迁过来会影响现有客户端吗？
不会。`mintyx import-3xui` 只读打开 `x-ui.db`（完全不改 3x-ui），先演练预览再 `-apply` 写入（写入前自动备份并在出错时回滚），完整迁移 VLESS REALITY、XHTTP、Hysteria2、客户/流量配额、出站链和路由规则，原有客户端链接直接继续可用。详见 [import-3xui.md](import-3xui.md)。

### 3. 没有域名能部署吗？
可以。部署器默认会创建一条无需域名和证书的 VLESS + REALITY 线路（自带 UDP）。只有需要 NaiveProxy + Hysteria2 组合时，才需要填入一个直接解析到 VPS（不套 Cloudflare 代理）的域名，面板会自动向 Let's Encrypt 申请并续期证书。

### 4. 连上后为什么打不开国内网站？
旧版部署的面板默认开启了「**设置 → 分流规则 → 拦截中国大陆流量**」（`geosite:cn` / `geoip:cn`）。关闭该开关（中转链路上的每一台 Mintyx 都要关）即可经服务器访问国内网站而不暴露真实 IP。

### 5. 能否在 Myntra 里直接部署和管理 Mintyx？
可以。Myntra 客户端内置了 SSH 部署器（**添加服务器 → 部署新服务器**），无需单独下载 `mintyx-deploy`；部署完成后在 Myntra 的 **配置 › 服务器** 中即可像操作 macOS 桌面一样管理线路、访客、路由、宿主机应用、攻击日志和终端。

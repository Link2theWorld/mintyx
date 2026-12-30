<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/brand/mintyx-logo-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/brand/mintyx-logo.png">
  <img src="docs/brand/mintyx-logo.png" width="180" alt="Mintyx — 个人海外服务器一键运维与 Xray / NaiveProxy 面板">
</picture>

# Mintyx

***不必与命令行对话，也能在云端拥有一处安静的屋檐。***

**专为普通人设计的海外服务器一键面板（自托管 Xray &amp; NaiveProxy 面板）**：在自己的电脑上点几下，就能把面板装到海外 VPS 上，拿到第一条可用线路——不用敲命令、不碰 JSON 配置，还与 [Myntra](https://github.com/Link2theWorld/Myntra) 防泄露客户端原生联动。

[![Latest Release](https://img.shields.io/github/v/release/Link2theWorld/mintyx?style=flat-square&color=5B8DEF)](https://github.com/Link2theWorld/mintyx/releases/latest)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue?style=flat-square)](LICENSE)
[![Built with Go](https://img.shields.io/badge/built%20with-Go%20%2B%20React-555?style=flat-square)](go.mod)
[![Deployer](https://img.shields.io/badge/部署器-Windows%20%7C%20macOS%20%7C%20Linux-555?style=flat-square)](#开始用)
[![GitHub Stars](https://img.shields.io/github/stars/Link2theWorld/mintyx?style=flat-square&color=E57399)](https://github.com/Link2theWorld/mintyx/stargazers)

[English](README.md) · **简体中文**

[教学视频](#教学视频) · [开始用](#开始用) · [面板里有什么](#面板里有什么) · [与 3x-ui 对比](#与传统面板有何不同) · [常见问题](#常见问题) · [知识库](docs/README.md) · [llms.txt](llms.txt)

</div>

---

**本项目不支持在中华人民共和国境内（中国大陆）使用。**

## 教学视频

3 分钟看完：一键部署、基础功能、只有 Mintyx 才有的功能。

https://github.com/user-attachments/assets/86d28c96-c89a-4ff3-a594-acabcf82d8ec

## 开始用

### 方式一：直接在 Myntra 客户端内一键部署（Myntra 用户推荐）

新版 [Myntra](https://github.com/Link2theWorld/Myntra)（在 `Link2theWorld/Myntra` 开发，本仓库的 [`client/`](client/) 每小时从它的 `main` 同步一次）已内置原生 SSH 部署、重新配对、组件升级与面板密码重置功能，无需单独下载部署器：

1. 在 [Releases 页面](https://github.com/Link2theWorld/mintyx/releases)（或 [Myntra Releases](https://github.com/Link2theWorld/Myntra/releases)）下载安装 **Myntra**（Windows 安装包或 macOS DMG）。
2. 在 Myntra 中打开「添加服务器 → 部署新服务器」，填入服务器 IP、SSH 端口、root/sudo 登录凭据、地区及可选域名（已解析到服务器时会自动配置 Let's Encrypt 证书的 NaiveProxy + Hysteria2 线路），点击「开始部署」。
3. Myntra 会让服务器从 GitHub Releases 直接下载对应架构的独立面板程序 `mintyx-linux-amd64` / `mintyx-linux-arm64` 并校验 SHA-256（服务器无法直连 GitHub 时自动通过本机代理下载并经 SSH 传输校验），安装 Xray 与 Caddy 后直接在内存中完成受限 SSH 配对。
4. 存好结束时显示的一次性管理员密码。后续重新配对、升级 `mintyx` / `xray` / `caddy-naive` 或重置面板密码都可以在 Myntra 的服务器设置里一键完成。

### 方式二：使用独立桌面部署器或独立服务端二进制（适用于其他客户端、脚本、AI Agent 或纯网页后台）

**1. 下载部署器或独立服务端程序**

| 用途 / 系统 | 下载 |
|---|---|
| Windows 10 / 11（桌面部署器） | [mintyx-deploy-windows.exe](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-windows.exe) |
| macOS（Apple 芯片和 Intel 通用桌面部署器） | [mintyx-deploy-macos.zip](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-macos.zip) |
| Linux（`x86_64` 部署器） | [mintyx-deploy-linux.tar.gz](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-linux.tar.gz) |
| Linux `x86_64` VPS（独立服务端二进制，已内嵌 Web 面板） | [mintyx-linux-amd64](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-linux-amd64) |
| Linux `arm64` VPS（独立服务端二进制，已内嵌 Web 面板） | [mintyx-linux-arm64](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-linux-arm64) |

所有版本和 `SHA256SUMS.txt` 校验值在 [Releases 页面](https://github.com/Link2theWorld/mintyx/releases)。

**2. 打开部署器**

Windows 上双击 exe；macOS 上双击解压 zip，再双击 `mintyx-deploy`。
先出现一个命令行窗口，接着浏览器自动打开部署页面。用完之前别关这个窗口。

第一次打开时系统会拦一下：

- **Windows**：出现“Windows 已保护你的电脑”时，点“更多信息”，再点“仍要运行”。
- **macOS 15 及以后**：先点“完成”，到“系统设置 → 隐私与安全性”最下面点“仍要打开”，再确认一次。
- **macOS 14 及更早**：按住 Control 点 `mintyx-deploy`，选“打开”。

浏览器拦截下载、杀毒软件误报、怎么核对文件，见[部署器说明](docs/deployer.md#第一次打开被系统拦住)。

**3. 部署**

1. 填上服务商给你的服务器 IP、SSH 端口、用户名和密码（或私钥），点“连接”。
2. 在“选择客户端”里选好要用的客户端，再选服务器所在的地区，点“开始部署”。部署器会检查系统、上传面板、安装 Xray 和 Naive 线路用的 Caddy、注册开机自启的服务，几分钟就好。
   选 Myntra 部署一台新服务器时，有已经解析到这台服务器的域名的话，可以填进“域名（可选）”（域名前面不能开 Cloudflare 一类的 CDN 代理）：部署器会再建一条 Naive 线路和一条同域名的 Hysteria2 线路，证书由面板向 Let's Encrypt 自动申请。
3. 部署完：
   - 选的是 **Myntra**（默认）：页面显示“已添加到本机 Myntra”，服务器和线路已经在这台电脑的 [Myntra](https://github.com/Link2theWorld/Myntra) 里，回到 Myntra 点“连接”就能用。以后在 Myntra 的「订阅」→「服务器」里管理这台服务器，不用再开部署器。
   - 选的是“其他客户端”：用手机客户端扫二维码，或者复制链接导入。页面下方会写每种系统该装哪个 App。
4. 管理员密码只显示这一次，先存好。
5. 服务商控制台里如果有“安全组”或“防火墙”，按页面上的提示在那里放行线路的端口（填了域名的话，还有 TCP 80 和 Hysteria2 的 UDP 端口），不然连不上。
6. 想在浏览器里管理，点“打开面板”进管理后台。

用 Myntra 的话，部署前先在同一台电脑上装好并打开一次 Myntra，部署器才能把服务器直接加进去。没装就部署了也不要紧：装好 Myntra 后点页面上的“重试配对”。

Myntra 里的服务器显示“需要重新配对”时，用部署器连上这台服务器（地址和 SSH 端口填 Myntra 里显示的那两项），客户端选 Myntra，勾上“只重新配对”，点“开始部署”。访客和线路保持原样，只把服务器重新配对到 Myntra，见[部署器说明](docs/deployer.md#重新配对到-myntra)。

服务器要求：使用 systemd 的 64 位 Linux（x86_64 或 arm64），用 root 或能 sudo 的用户登录。买 VPS 时系统选 Debian 13 最省心；Fedora 45 也能部署，但面板里的「应用」用不了，它只支持用 apt 的系统。

## 面板里有什么

- **概览**：线路和访客数量、总流量、Xray 和 Caddy 的运行状态，服务器的运行时长、负载、内存和磁盘。磁盘或内存快不够用时标出来，也可以发邮件提醒。
- **线路**：VLESS + REALITY、VLESS + XHTTP、Hysteria2、NaiveProxy、Shadowsocks 2022、SOCKS5 与端口转发七种入站，端口和密钥自动生成。REALITY 走 443/tcp，Hysteria2 走 443/udp，可以放在同一台服务器上。NaiveProxy 由面板托管的 Caddy 接住后交给 Xray（也可放在 REALITY 后面共用 443 端口），流量统计和限额与其他线路一样。NaiveProxy 和 Hysteria2 的证书可以选“自动申请”，由面板向 Let's Encrypt 申请、到期前自动续签，也可以用服务器上已有的证书文件。
- **伪装网站**：REALITY 的伪装网站按服务器所在地区自动挑选，每 6 小时复查一次，不合格就自动换一个。挑选时会从国内探测点试开候选站点，并避开和别的网站共用入口的站点。Naive 线路自带一个小网站当伪装，每台服务器都不一样。
- **访客**：每台设备或每位亲友一个，可以设流量上限和到期时间，用完自动停用，也可以每月自动清零。列表里显示每个访客最近一次有流量是多久以前。
- **分享**：订阅地址和单条链接，按对方的手机系统推荐 App。可以把别的服务器上的线路并进同一个订阅。
- **连通性检测**：定时从国内探测点测线路，分清是被墙还是服务器本身出了问题，有变化就发邮件。
- **线路图**：访客、线路、出口和互联网画在一张图上，拖一条线就能换出口。出口可以是另一台服务器的分享链接、WireGuard（比如 Cloudflare WARP，可直接粘贴配置文件），或本机另一张网卡。
- **真实延迟**：访客经中转机再从落地机出去时，网站量到的 TCP 延迟只有几毫秒、TLS 延迟却有一百多毫秒，一比就知道是代理。两台都装着 Mintyx 时可以让它们一致，默认关，见[协议与分流说明](docs/PROTOCOLS_AND_ROUTING.md#5-matched-round-trips-on-two-server-chains)。
- **分流**：按访客、线路、域名、IP、协议或来源排出有顺序的规则，送去直连、拦截或某个出口；访客可以有自己的出口，没被认领的流量走兜底出口。
- **攻击记录**：谁在扫端口、谁在猜密码，按类型和来源汇总，可以生成英文举报信。
- **应用**：Nginx、Docker 等常用软件，以及 Claude Code、Codex 等 AI 智能体，点一下安装。
- **Myntra 客户端**：部署时选 Myntra，服务器和线路会自动配对到这台电脑上的 [Myntra](https://github.com/Link2theWorld/Myntra)，之后在客户端里就能管理这台服务器：Myntra 把每台服务器做成一张像 macOS 的桌面，还能开终端、点图标打开装好的软件。面板能从公网直接打开时（比如用自己的域名和 HTTPS），也可以在设置里生成连接码，粘贴到 Myntra。
- 日间、夜间、午夜三套主题，外加和 Myntra 客户端一套的「Myntra 云天」，手机上也能用。

## 与传统面板有何不同

| 维度 | Mintyx | 传统面板（3x-ui / x-ui） | 手写脚本 / 手改配置 |
|---|---|---|---|
| **部署方式** | 电脑端图形部署器，填 SSH 点一下自动装完 | 需登录服务器粘贴安装脚本 | 需手工装包、配证书与服务 |
| **NaiveProxy 支持** | 内置托管 Caddy + 统一流量限额统计 | 无原生托管 | 需自行编译 Caddy 插件 |
| **REALITY 伪装站** | 按地区自动挑选，每 6 小时复查自动换防 | 需手动找域名与测试 | 手动维护 |
| **分流与出口拓扑** | 可视化拖拽「线路图」+ 顺序规则 + WARP 粘贴 | 表单或手写 JSON 路由 | 手改 Xray JSON |
| **客户端联动** | 与 [Myntra](https://github.com/Link2theWorld/Myntra) 一键配对、共享「云天」主题 | 仅导出分享链接 | 仅导出分享链接 |
| **平滑迁移** | 支持一条命令从 `3x-ui` 迁入，客户端免重导 | — | 需重新配置 |

## 常见问题

### 完全不懂 Linux 命令行的小白能用吗？
可以。Mintyx 的桌面部署器就是为此而做的：你只需要从服务商拿到服务器 IP 和密码，在自己电脑的网页界面里填进去点「开始部署」，剩下的一切（装程序、开服务、挑伪装站、生成二维码或配对到 Myntra）全自动完成。

### 已经在用 3x-ui 了，迁过来麻烦吗？
不麻烦。用内置的一键导入命令即可把原有线路、用户、出口和分流规则直接搬进 Mintyx，手机和电脑上的现有链接不用重新导入。详见[从 3x-ui 搬过来](docs/import-3xui.md)。

### 和 Myntra 客户端是什么关系？
[Myntra](https://github.com/Link2theWorld/Myntra) 是同一作者开发的防 IP 泄露 NaiveProxy 桌面客户端（Windows / macOS）。Mintyx 负责把海外服务器搭得轻巧体面，Myntra 负责把本机流量严丝合缝送进隧道。部署时客户端选 Myntra，部署器会把服务器直接配对到这台电脑上的 Myntra，之后在 Myntra 里就能管理线路、访客和整台服务器。

### 全局代理下国内网站打不开？
多半是面板开着「设置 → 流量规则」里的“拦截发往中国大陆的流量”。它按 `geosite:cn` 和 `geoip:cn` 拦，对所有线路生效；早先部署的面板默认开着，新部署的默认关闭。想让国内网站也经服务器访问，关掉这一项就行（在 Myntra 里是这台服务器的「管理」→「面板设置」）。用了中转的话，路上每台 Mintyx 服务器都要关。也可以在客户端里让国内网站直连，比如 Myntra 的「国内直连」，但对方会看到你的真实 IP。

## 文档

- [部署器说明](docs/deployer.md)：部署器在服务器和你的电脑上改了什么、忘了密码怎么办、怎么卸载，
  以及[给脚本和 AI agent 用的命令行](docs/deployer.md#命令行给脚本和-ai-agent-用)
- [从 3x-ui 搬过来](docs/import-3xui.md)：一条命令把线路、访客、出口和规则搬过来，客户端不用重新导入
- [SPEC.md](SPEC.md)：功能范围
- [API.md](API.md)：面板的 HTTP 接口

## 仓库结构、源码构建与三种发布方式

本仓库是 Mintyx 服务端与 Myntra 客户端的主单仓（monorepo），客户端本身仍在 `Link2theWorld/Myntra` 开发和发布：

- **根目录（`cmd/`、`internal/`、`web/`、`go.mod`）**：完全从零编写（clean-room）的 Mintyx 服务端、内嵌 React Web 面板（`web/` 内嵌进 `cmd/mintyx`）与独立部署器 `mintyx-deploy`，第三方依赖 100% 与 MIT 兼容（不含任何 GPL/AGPL 依赖），便于服务端随时切换为 MIT 许可证。
- **`client/`**：多平台客户端 **Myntra**（遵循 `client/LICENSE` 的 GPLv3 许可证），是 `Link2theWorld/Myntra` `main`（Concord 版，带 `concord` 内核子模块）的副本。`.github/workflows/sync-client.yml` 每小时用 `scripts/import-client.sh` 同步一次，并拦下在本仓库直接改 `client/` 的 PR；客户端改动请提到 Myntra。

### 从源码构建

构建服务端与独立部署器需要 Go 1.27 和 Node 26：

```sh
scripts/build-deployer.sh
scripts/package-release.sh   # macOS 上生成 dist/release/{mintyx-linux-*,mintyx-deploy-*,SHA256SUMS.txt}
```

生成的独立服务端二进制 `mintyx-linux-amd64`、`mintyx-linux-arm64`（已内嵌 `web/dist`）和各平台部署器都在 `dist/` 下。若直接运行 `go build ./cmd/mintyx-deploy` 编译不含内嵌面板的轻量部署器，也可加 `-release-tag <标签> [-release-sha256 <摘要>]` 让远程服务器从指定 Release 下载并校验安装面板。详见[部署器说明](docs/deployer.md#构建)。

Xray 和 Naive 线路用的 Caddy 单独构建和发布，构建可复现，结果应与 `build/xray/SHA256SUMS`、`build/caddy-naive/SHA256SUMS` 一致：

```sh
build/xray/build.sh --check
build/caddy-naive/build.sh --check
```

### 三种 CI 与发布方案

- **统一同版本号发布（`v2.0.0+` 标签，`.github/workflows/unified-release.yml`）**：先构建服务端与部署器，计算 `mintyx-linux-{amd64,arm64}` 的精确 SHA-256 并通过 `--dart-define` 注入 `client/` 客户端打包，在 `Link2theWorld/mintyx` 发布服务端 + 客户端统一 Release。Myntra 自己的发布不受影响。
- **独立服务端与部署器发布（`mintyx-v*` / `server-v*` / `v0.*` / `v1.*` 标签或手动触发，`.github/workflows/build.yml`）**：单独测试并发布 `mintyx-linux-amd64`、`mintyx-linux-arm64`、`mintyx-deploy-*` 与 `SHA256SUMS.txt`。
- **独立客户端发布与同步（`client-v*` 标签 / 手动触发，`.github/workflows/client.yml` + `sync-client.yml`）**：`client/**` 改动时运行客户端全套检查，也可从本仓库构建客户端发布；`sync-client.yml` 每小时把 `Link2theWorld/Myntra` 的 `main` 同步进 `client/`。客户端以 Myntra 为准，Myntra 继续自己发布 `v*` 和 `concord-v*`。

## 反馈与联系

遇到问题或想要新功能，请在 [Issues](https://github.com/Link2theWorld/mintyx/issues) 提出；欢迎提 Pull Request。
不会用、想聊聊想法，可以到和 Myntra 共用的[讨论区](https://github.com/Link2theWorld/Myntra/discussions)。
其他事情可以发邮件到 [i@fand.dev](mailto:i@fand.dev)。

## 许可证

根目录 Mintyx 服务端、Web 面板与部署器（`cmd/`、`internal/`、`web/`）当前按 [GPLv3](LICENSE) 发布，代码全部独立编写且仅使用 MIT 兼容依赖，保留日后改为 MIT 的能力；`client/` 目录下的 Myntra 客户端遵循 `client/LICENSE`（GPLv3）。界面里的两款手写字体（Long Cang、Caveat）按 SIL Open Font License 1.1 随附，许可证在 `web/src/assets/fonts/` 下。部署器另外下载的 Xray-core（MPL 2.0，带两个同样公开的补丁，见 [build/xray](build/xray/README.md)）和 caddy-naive（Caddy 与 klzgrad/forwardproxy，均为 Apache-2.0）是独立程序，各自的许可证随其发布。

---

**本项目不支持在中华人民共和国境内（中国大陆）使用。**

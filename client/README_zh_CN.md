<div align="center">

<img src="assets/images/icon.png" alt="Myntra 图标：给 AI 开发者的防 IP 泄露软件" width="88">

# Myntra

**你好，世界。**

Myntra 是给 AI 开发者用的开源软件，支持 Windows 和 macOS。连接后，流量默认只走你自己的服务器，走不通就由系统防火墙拦下，避免 AI 助手露出你的真实 IP。这台服务器，还能像桌面一样打开来用。

**禁止在中国大陆使用，禁止用于号池、模型蒸馏和任何黑灰产。** 详见[禁止用途](#禁止用途)。

**不建议在安卓手机上使用 AI 软件，可能会导致封号等问题。** 原因见[安卓版的说明](android/README_zh_CN.md)。

[![最新版](https://img.shields.io/github/v/release/Link2theWorld/Myntra?filter=concord-v*&style=flat-square&color=555)](https://github.com/Link2theWorld/Myntra/releases/latest)
[![许可证](https://img.shields.io/github/license/Link2theWorld/Myntra?style=flat-square&color=555)](LICENSE)

**普通话** · [粵語](README_yue.md) · [English](README.md) · [Русский](README_ru.md)

[快速开始](#快速开始) · [下载](#下载) · [功能](#功能) · [局限](#局限) · [常见问题](#常见问题)

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="snapshots/myntra-home-dark.png">
    <img alt="Myntra 首页（演示数据）：世界地图上画着流量从这台电脑经东京、新加坡到伦敦的线路，下面是连接按钮、出口 IP、流量卡片、分流和严格模式开关，以及一排服务器国旗" src="snapshots/myntra-home.png" width="80%">
  </picture>
</p>

## 为什么做 Myntra

让 AI 助手在电脑上写代码、跑命令，你不会每一行都看。它和它启动的脚本不一定理会代理设置，可能直接从网卡连出去、
去问运营商的 DNS，或者自己发 UDP。只要有一个连接这样出去，真实 IP 就露了。

所以 Myntra 不靠它们自觉。连接后，不走隧道的流量由系统防火墙拦下。它管不到的情况见[局限](#局限)。

## 快速开始

全程点鼠标，不用敲命令。图里红圈圈住的，就是要点或要填的地方。

### 第 1 步：租一台服务器

服务器（也叫 VPS）就是一台放在机房里、一直开着的电脑，按月租。它在哪个国家，网站看到的你就在哪个国家。

下单时只有一个地方要选对：系统选 **Debian 13**。Fedora 45 也能连，但用不了服务器上的「应用中心」，装不了 Claude Code 这些软件。

租好后，在服务商的邮件或后台里找到这三样，记下来：

| 要记下的 | 长什么样 |
| --- | --- |
| IP 地址 | 四段数字，比如 `203.0.113.8` |
| SSH 端口 | 一般是 `22` |
| root 密码 | 服务商发给你的，或者下单时自己设的 |

### 第 2 步：装好 Myntra

打开[下载页](https://github.com/Link2theWorld/Myntra/releases/latest)，按你的电脑下载一个文件：

- **Windows**：下载名字以 `windows-amd64-setup.exe` 结尾的文件，双击安装。弹出「Windows 已保护你的电脑」的话，点「更多信息」，再点「仍要运行」。
- **苹果电脑**（M1 或更新的芯片）：下载名字以 `macos-arm64.dmg` 结尾的文件，打开后把 Myntra 拖进「应用程序」，再从「应用程序」里打开它。

第一次打开时，电脑会要你确认管理员权限，同意就行，这是在装断网保护。别的电脑见[下载](#下载)。

### 第 3 步：填三样东西，等它装好

在 Myntra 首页往下看，点「用 Mintyx 部署」。

<p align="center"><img src="snapshots/quickstart-1-zh.png" alt="Myntra 首页还没有服务器时，红圈圈住「用 Mintyx 部署」按钮" width="640"></p>

把第 1 步记下的填进去：① 填 IP 地址，② 填 root 密码，③ 点「开始部署」。别的都不用动，只有端口不是 22 时才要改。

<p align="center"><img src="snapshots/quickstart-2-zh.png" alt="部署窗口：1 是 IP 地址，2 是密码，3 是「开始部署」按钮" width="380"></p>

等几分钟，中间别退出 Myntra。看到「服务器部署完成」就装好了：① 点「复制密码」，找个安全的地方存好，它只显示这一次；② 点「完成」。

<p align="center"><img src="snapshots/quickstart-3-zh.png" alt="部署完成的窗口：1 是「复制密码」，2 是「完成」" width="400"></p>

### 第 4 步：点大圆按钮

回到首页，点中间的大圆按钮。地图上的线动起来，小锁合上，左边显示的是你那台服务器的 IP，就连上了。

<p align="center"><img src="snapshots/quickstart-4-zh.png" alt="连接成功后的首页（演示数据）：地图上的线路从这台电脑连到东京，红圈圈住中间的大圆按钮" width="640"></p>

以后每次用，打开 Myntra 点一下这个按钮就行。

遇到问题，看[常见问题](#常见问题)。

<details>
<summary><b>想多了解一点：家人的设备、NaiveProxy、已有的服务器、独立部署器</b></summary>

- **管理服务器。** 在「服务器」页的「我管理的」里看它是否正常，或者给家人的设备加访客。
- **系统还能选什么。** 其他使用 systemd 的 64 位 Linux 也可以。
- **想用 NaiveProxy。** 默认建的是一条 VLESS + REALITY 线路，不需要域名和证书，UDP 也由它自己承载，大多数人用它就够了。
  想用 NaiveProxy 的话，准备一个解析到这台服务器的域名（不要开 Cloudflare 一类的 CDN 代理），部署时填进「已解析到此 VPS 的域名」。
  这样会再建一条 NaiveProxy 线路和一条同域名的 Hysteria2 线路承载 UDP，证书由面板向 Let's Encrypt 自动申请和续签。
  服务商那里有安全组的话，还要放行 TCP 80 和这两条线路的端口。
- **已经部署过的服务器。** 面板是 Mintyx v0.8.0 或更新的版本时，在「服务器」页打开这台服务器，到「线路」里点「新建线路」，建一条 NaiveProxy
  线路和一条同域名的 Hysteria2 线路，「证书」都选「自动申请」。建好后点一下出现的提示，就能在这台电脑上使用。
- **不在 Myntra 里部署。** 也可以用独立的部署器，见 [Mintyx 的说明](https://github.com/Link2theWorld/mintyx/blob/main/README.zh-CN.md#开始用)。
  先在同一台电脑上装好并打开一次 Myntra，它才能把服务器直接加进来；提示没装 Myntra 或配对超时的话，打开 Myntra 再点「重试配对」。

</details>

## 下载

到[下载页](https://github.com/Link2theWorld/Myntra/releases/latest)，按你的设备选一个文件：

| 你的设备 | 选哪个 |
| --- | --- |
| Windows 10 及以上（x64） | 名字以 `windows-amd64-setup.exe` 结尾的 |
| 苹果电脑，M1 或更新的芯片，macOS 12 及以上 | 名字以 `macos-arm64.dmg` 结尾的 |
| Debian 13、Ubuntu 26.04（x86_64） | 名字以 `linux-amd64.deb` 结尾的 |
| Fedora（x86_64） | 名字以 `linux-amd64.rpm` 结尾的 |
| 安卓 7.0 及以上 | 在[安卓版的发布页](https://github.com/Link2theWorld/Myntra/releases?q=android)下载 `.apk`，步骤见[安卓版的说明](android/README_zh_CN.md) |
| iPhone 和 iPad，iOS 15 及以上 | 没有安装包，要用 Mac 自己编译，步骤见 [iOS 版的说明](ios/README_zh_CN.md) |

<details>
<summary><b>Windows 和苹果电脑：安装时要注意的</b></summary>

- **Windows**：安装包没有微软的代码签名，系统可能提示「Windows 已保护你的电脑」。点「更多信息」，再点「仍要运行」。
- **苹果电脑**：把 Myntra 拖进「应用程序」，再从那里打开。直接在 dmg 里打开的话，断网保护不会生效。
- **以前用 Windows 便携版的**：便携版到 4.4.5 为止。先退出 Myntra，运行便携版文件夹里的 `Uninstall Myntra.exe`，再装安装包。服务器和设置都会留着，严格模式要重新打开。

</details>

<details>
<summary><b>Linux：安装和卸载</b></summary>

**Debian 13、Ubuntu 26.04**

```bash
sudo apt install ./Myntra-Concord-<版本>-linux-amd64.deb
```

Debian 13 会一并装上 `systemd-resolved`，由它接管 `/etc/resolv.conf`。卸载：

```bash
sudo apt purge myntra-concord
```

**Fedora**

```bash
sudo rpm --import https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc
sudo dnf install ./Myntra-Concord-<版本>-linux-amd64.rpm
```

卸载：

```bash
sudo dnf remove myntra-concord
```

第一次打开时，按提示用管理员密码授权，这是在装断网保护。以后跟着系统更新一起升级，也可以在 Myntra 里更新。

</details>

<details>
<summary><b>老电脑：Intel 芯片的 Mac 和 ARM 版 Windows</b></summary>

这两种停在 3.5.0，以后不再更新。请到 [3.5.0 的发布页](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0)下载：

- Intel 芯片的 Mac：`Myntra-Concord-3.5.0-macos-amd64.dmg`
- ARM 版 Windows：`Myntra-Concord-3.5.0-windows-arm64-setup.exe`

</details>

<details>
<summary><b>给开发者：从源码构建</b></summary>

需要 [Flutter](https://docs.flutter.dev/get-started/install) 3.50、[Go](https://go.dev/dl/) 1.27，以及通过 rustup
安装的 [Rust](https://rustup.rs/)。每个平台都在对应系统上构建。

```bash
git clone --recursive https://github.com/Link2theWorld/Myntra.git
cd Myntra
flutter pub get
dart tool/package.dart                    # Windows 出安装包和便携版，macOS 出 dmg
dart tool/package.dart --targets=zip      # 只出 Windows 便携版，不需要 Inno Setup
```

产物在 `dist/` 目录。Go 核心、NaiveProxy 库和 Rust Helper 会在 Flutter 构建时一起编译。Windows 安装包需要
[Inno Setup](https://jrsoftware.org/isinfo.php) 6；macOS 需要 Xcode 和 Node.js。

iOS 版见 [ios/README_zh_CN.md](ios/README_zh_CN.md)，安卓版见 [android/README_zh_CN.md](android/README_zh_CN.md)。

</details>

## 功能

点标题展开。

<details>
<summary><b>防泄露</b>：不走你服务器的流量，由系统防火墙拦下</summary>

- **断网保护。** 从开机起一直拦到 Myntra 接手，核心崩溃也照样拦。断开连接或退出会放行到下次重启，断开时首页和托盘图标会显示红色警告。
- **严格模式。** 打开后，只要 Myntra 没连接就一直拦着，只有管理员能放行直连或关掉它。
- **始终接管整台电脑。** TUN 和严格路由一直开着，没有只开系统代理的退路。
- **DNS 和 IPv6。** 域名在服务器那边解析，隧道外的 53 端口 DNS 一律拦截；IPv6 直接禁用。
- **WebRTC 和其他 UDP。** 走同一台服务器，出口 IP 一致。线路本身带不了 UDP（比如 NaiveProxy）时，交给同一台服务器上的 Hysteria2、TUIC 或 Hysteria 节点；没有这样的节点就拒绝。「国内直连」模式下，软件发往中国大陆的 UDP 会直接连出，浏览器的不会；iOS 分不清是哪个应用，浏览器的也会直接连出。
- **局域网默认也拦。** 路由器后台、NAS、打印机、投屏要用的话，在「设置」→「常规」的局域网白名单里添加。
- **Windows 上的 WSL 2 也受保护。** WSL 太旧、管不住时 Myntra 会提示，运行 `wsl --update` 更新即可。
- **软路由模式。** 网络里已经有外部软路由时，可以在首页打开它，Myntra 会断开本地代理，流量按系统网络设置发送。Myntra 无法验证实际出口，真实 IP 可能暴露。严格模式下不能启用。

</details>

<details>
<summary><b>我的指纹</b>：看网站和程序能从这台电脑读到什么</summary>

Windows x64 和 Apple 芯片的 Mac 可用。

- 一键把系统的时区、语言和地区改成和出口所在地一致，或者和你选的「角色」一致。
- 看定位和广告跟踪开没开、电脑叫什么名字、装了哪些输入法，会把打的字传给厂商的输入法标成高危。
- 列出后来装进系统的根证书，不要的可以直接删掉。发现“国际学术资源访问通道”的根证书会标成高危并在连接时提醒，因为经过那个通道的内容能被对方解密。
- **软件（5.2.0 起）。** 列出这台电脑上会引起风控注意的软件，能认 62 款。安卓模拟器、指纹浏览器、多开、按键精灵、改数据的工具和正在运行的远程控制软件标红；虚拟机、别家代理、组网、抓包这类标黄。只提示，不隐藏，也不替你删。网页基本读不到这份清单，在上面不等于会封号。
- 检查 hosts 文件、本机开着的端口、代理环境变量和远程访问；Windows 上还会看 DNS、时间同步、安全设置和虚拟机特征。
- **真实延迟。** 一台服务器把流量转给另一台时，网站量到的 TCP 延迟和 TLS 延迟对不上，一比就知道是代理；打开这个开关后两个一致，代价是每个新连接多等一个来回。两台都要是 Mintyx 1.1.0 以上并配对过，第一跳要用 REALITY 或 Naive 线路。它只管延迟，网站还可能从别的地方认出代理。

</details>

<details>
<summary><b>正在对话</b>：看 Claude、Codex、Antigravity 各有几条对话同时在跑</summary>

Windows 和 macOS 可用。首页分三档显示，数字可以自己调；点开能看到还有哪些软件在连它们、大约连了几次。Windows 上锁屏以后，或者电脑正被远程控制时，还有对话在跑也会提醒。

它只统计和提醒，不拦任何连接，数据来自这台电脑上的记录。各家都没有公布过多少条算安全。

</details>

<details>
<summary><b>流量和联网记录</b>：每个软件用了多少、连了哪里</summary>

电脑版在首页点「流量」卡片打开。

- **用量。** 按日、周、月、年看每个软件、每台服务器、每个网站用了多少。默认不记录，点「开始统计」才开始；记录只存在这台电脑上，随时可以清空。
- **联网记录。** 每条都写明是哪个软件发的、去了哪个网站、走了哪台服务器。只留这次打开以来最近的 2000 条，不写进硬盘。

</details>

<details>
<summary><b>自己的服务器，像桌面一样打开</b>：不用敲命令，也不用另开浏览器</summary>

Windows x64 和 Apple 芯片的 Mac 可用。

- 用 [Mintyx](https://github.com/Link2theWorld/mintyx) 部署并配对的服务器，出现在「服务器」页的「我管理的」里。线路、访客、出口和分流、应用、攻击记录和日志都在这里管。
- 窗口够宽时，每台服务器是一张像 macOS 的桌面。文件、Docker、网站、任务管理、流量统计、测速和终端都有自己的窗口。
- 在服务器的「应用中心」里可以装 Claude Code、Codex 和 Hermes Agent。前两个的登录、换模型、更新、选文件夹启动都是按钮，对话仍在终端里，账号要自己准备。
- 服务器上的 Mintyx 要是 v1.0.0 或更新的版本。断网保护只管装了 Myntra 的这台电脑，不管服务器。
- Mac 上可以用登录钥匙和 Touch ID 登录面板。备份可以带上服务器配对，用备份密码加密。

</details>

<details>
<summary><b>线路和分流</b>：能用哪些链接，「全局」和「国内直连」差在哪</summary>

- **全局（默认）** 全部走服务器。跑 AI 助手的电脑请用这个。
- **国内直连** 让中国大陆的目标直接访问（包括微信在中国大陆以外连的腾讯服务器），其余走服务器。
- **添加线路。** 在首页点「＋」，粘贴订阅链接或分享链接。支持 NaiveProxy、Hysteria2、TUIC、VLESS、VMess、Trojan、Shadowsocks、AnyTLS 和 SOCKS，也支持链式代理（`dialer-proxy`）。

```text
naive+https://user:password@example.com:443#东京
naive+quic://user:password@example.com:443#东京
hysteria2://password@example.com:443#东京-UDP
```

NaiveProxy 节点和它的 UDP 节点填同一个服务器地址，Myntra 会自动配对。

</details>

<details>
<summary><b>防泄露是怎么做到的</b></summary>

| 程序可能尝试的路径 | Myntra 的处理 |
| --- | --- |
| 无视系统代理 | 所有流量都被 TUN 接管，严格路由保证 TUN 说了算。 |
| 绑定物理网卡或开原始套接字 | 不从 TUN 出去的包都被防火墙拦下。 |
| 去问运营商的 DNS | 隧道外的 53 端口被拦截。TUN 用 fake-ip 应答，真正的解析在服务端完成，或经隧道内的 DoH 完成。 |
| IPv6 | 拒绝。 |
| WebRTC、STUN 等 UDP | 交给同一服务器上配对的 UDP 节点，否则拒绝。 |
| 核心崩溃 | 防火墙规则比核心活得久，机器保持断网，不会裸奔。 |

电脑版的防火墙，Windows 用 WFP，macOS 用 pf，Linux 用 nftables。仍允许在隧道外通行的只有：本机回环、DHCP 和邻居发现、局域网白名单里的设备，以及核心自己的连接（连服务器的，和[局限](#局限)里列出的几种）。更多细节见[知识库](docs/README.md)。

</details>

<details>
<summary><b>和其他客户端有什么不同</b></summary>

| 防护维度 | Myntra | 普通 Clash 客户端 | 常见商业 VPN |
| --- | --- | --- | --- |
| **防火墙级断网保护** | Windows WFP / macOS pf / Linux nftables，核心崩溃或开机前仍生效 | 通常仅靠 TUN 路由，程序绑物理网卡可绕过 | 随厂商实现不一 |
| **NaiveProxy** | 内核自带（HTTP/2 &amp; QUIC），TLS 握手照 Chrome 159 | 通常不内置 | 极少支持 |
| **WebRTC / UDP 防泄露** | 同服务器 Hysteria2 / TUIC 配对承载，无节点则直接拒绝 | 依赖规则与协议配置 | 仅走 VPN 通道 |
| **Windows WSL 2 防护** | 固定 VirtioProxy 策略 + Hyper-V 防火墙拦截 | NAT 模式下容易泄露 | 常需手工配置 |
| **局域网隔离** | 默认拦截，按需加入白名单 | 默认放行 | 实现不一 |
| **配套自建服务端** | [Mintyx](https://github.com/Link2theWorld/mintyx) 部署器一键部署并自动配对，在 Myntra 里管理 | 手动导入订阅 | 封闭服务器 |

</details>

## 核心和协议

电脑版的核心分两个分支：

| 分支 | 核心 | 现状 |
| --- | --- | --- |
| `main` | 基于 [Concord](https://github.com/concord-net/concord) | 现在下载到的正式版就是它 |
| `dev` | 自己写的 [Mynthe](https://github.com/Link2theWorld/mynthe)，源码公开 | 准备中，还没有能下载的版本 |

<details>
<summary><b>两个核心的对比</b>：Mynthe 刚启动时占的内存约是 Concord 的一半</summary>

数字都是越小越好。

| 项目 | Concord（`main`） | Mynthe（`dev`） |
| --- | --- | --- |
| 刚启动时的内存 | 21.8 MB | **11.7 MB** |
| 开着一千条空闲连接时的内存 | 38.4 MB | **23.6 MB** |
| 八个文件同时下载，处理器用时 | 0.50 秒 | **0.23 秒** |
| 八个文件同时下载，总共用时 | 1.98 秒 | **1.85 秒** |
| 五百个小请求，处理器用时 | **0.21 秒** | 0.24 秒 |
| Hysteria2 线路忽然断掉，多久能打开新网页 | 30 秒 | **2.5 秒** |
| 丢包 3% 时上传 5 MB（WireGuard） | 15 秒 | **2.6 秒** |

前五项走 VLESS。全部在一台三核的 Linux 服务器里测，不等于上网的速度。Mynthe 刚出第一个公开版本，还没有外面的人做过安全审计。[全部数字](https://github.com/Link2theWorld/mynthe/blob/main/e2e/results/2027-01-01.json)

</details>

<details>
<summary><b>我们自己的协议 2Simple</b>：比 NaiveProxy 更像真浏览器，丢包时上传快得多</summary>

[2Simple](https://github.com/Link2theWorld/2simple) 是我们自己做的加密传输协议，要等 `dev` 换上 Mynthe 才能在 Myntra 里用，`main` 用不了。

| 项目 | 2Simple | NaiveProxy |
| --- | --- | --- |
| 只看连接开头，被认出不是浏览器 | **43%** | 100% |
| 看完整条连接，被认出不是浏览器 | **86%** | 100% |
| 丢包 1% 时上传 4 MB | **2.5～4.2 秒** | 14～21 秒 |
| 丢包 5% 时上传 2 MB | **7～10 秒** | 35～42 秒 |
| 丢包时同时开 50 个小连接 | **0.3～0.45 秒** | 0.5～0.7 秒 |
| 不丢包时同时开 50 个小连接 | 约 1.0 秒 | **约 0.42 秒** |

**怎么做到更像浏览器：**

- 小数据按真浏览器的节奏一拍一拍地发，长短也照着补齐。
- 一条连接用十几次就换新的，不会一条用到底。
- 密码不对的人来访问，只会看到一个普通网页。
- 只用正规机构给你的域名签发的证书，不收自签证书。

**还不够好的地方：**

- 看完整条连接，大多数时候仍然认得出来。
- 下载和 NaiveProxy 接近，NaiveProxy 稍快一点。浏览网页要多用约三分之一流量。
- 还是原型，没做过安全审计，也没在远距离的真实线路上测过。

认出的比例是平时不丢包、走 TCP 时，用我们自己写的分辨程序测的，真浏览器被误认的比例控制在 1%。速度在模拟线路上测：来回 150 毫秒、带宽 100 Mbps，两边都用 Linux 客户端；换成 Mac，上传的优势会小一些。

</details>

## 常见问题

<details>
<summary><b>连上了，网页却打不开</b></summary>

登录服务商的网站，找到「安全组」或「防火墙」，放行部署完成时窗口里写的那个 TCP 端口（一般是 443）。

</details>

<details>
<summary><b>打印机、NAS、投屏用不了</b></summary>

局域网默认被拦。到「设置」→「常规」的局域网白名单里添加这些设备。要搜到投屏、AirPlay 设备和打印机，还得加 `224.0.0.251` 和 `239.255.255.250`，AirDrop 要加 `fe80::/10`。

</details>

<details>
<summary><b>打不开中国大陆的网站</b></summary>

多半是服务器开着「拦截发往中国大陆的流量」，早先部署的服务器默认就开着。在这台服务器的「管理」→「面板设置」里，关掉「流量规则」下的这一项；流量经过中转时，路上每台 Mintyx 服务器都要关。

切到「国内直连」也能打开，但这些网站会看到你的真实 IP，电脑上的 AI 助手访问它们时也一样。

</details>

<details>
<summary><b>服务器显示「需要重新配对」</b></summary>

在「服务器」页的「我管理的」里点这台服务器的「重新配对服务器」，再填一次服务器密码。账号、线路和访客都不会变。

</details>

<details>
<summary><b>怎么防止 AI 助手泄露我的真实 IP？</b></summary>

电脑连上 Myntra，再用没有管理员权限的普通账户运行 AI 助手。Claude Code、Codex、Cursor 就算无视代理设置、绑定物理网卡、
自己开 UDP 套接字，不走隧道的流量照样被防火墙拦下。分流要用全局模式：「国内直连」模式下，AI 助手访问中国大陆的网站时也是直连。

</details>

<details>
<summary><b>断线或者核心崩溃了会怎样？</b></summary>

电脑保持断网，不会改用真实 IP。断网保护做在系统防火墙里，不在 App 里，所以核心崩了它还在。

</details>

<details>
<summary><b>Myntra 是 VPN 吗？需要自己的服务器吗？</b></summary>

它不是 VPN 服务，不提供服务器，需要你自己有一台，照[快速开始](#快速开始)部署就行。它接管整台电脑的流量，效果上相当于带断网保护的全局 VPN。

</details>

<details>
<summary><b>和印度的服装电商 Myntra 有关系吗？</b></summary>

没有。这个项目与印度的服装电商 Myntra 没有关系。

</details>

### 删了 Myntra 之后电脑上不了网怎么办？

Myntra 还装着的话，在它的设置里关掉严格模式就行。

<details>
<summary><b>已经删了的，点这里看修复步骤（不用上网）</b></summary>

1. 先关掉正在跑的 AI 助手。修好以后，这台电脑不再受 Myntra 保护，会用真实 IP 直接上网。
2. Myntra 还开着的话，右键点右下角的托盘图标（macOS 是菜单栏图标），选「退出」。只关窗口不算。
3. 用另一台电脑打开这一页，把下面的命令存成文本文件，用 U 盘拷过来，再复制粘贴。只有手机的话，切到英文输入法照着打。

- **Windows 便携版（4.4.0 到 4.4.5）**：删文件夹之前，双击里面的 `Uninstall Myntra.exe`，点“是”，再按回车。如果
  弹出“Windows 已保护你的电脑”，点“更多信息”→“仍要运行”。显示“卸载完成”以后，就可以删掉文件夹。文件夹已经删了的，把
  同一个压缩包重新解压到任意位置，运行里面的这个程序，效果一样。4.3.0 和更早的版本看下一条。
- **Windows**：右键点“开始”按钮，选写着“管理员”的那一项，点“是”。粘贴这一行，按回车：

  ```powershell
  powershell -NoProfile -Command "Set-Variable ErrorActionPreference Stop; cd -LiteralPath (Split-Path ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\MyntraConcordHelper').ImagePath -replace '^\W|\W? --owner-sid.*')); .\MyntraConcordHelper uninstall; .\MyntraConcordHelper --release-kill-switch"
  ```

  手打的话，打这三行就行，每行按一次回车：

  ```powershell
  cd "C:\Program Files\Myntra Concord"
  .\MyntraConcordHelper uninstall
  .\MyntraConcordHelper --release-kill-switch
  ```

  第一行说找不到路径，多半是装在了别的文件夹：执行 `sc.exe qc MyntraConcordHelper`，看 `BINARY_PATH_NAME` 后面是哪个文件夹，
  再把第一行换成它，比如 `pushd "C:\Users\Me\Downloads\Myntra"`。

  什么都没显示就是修好了。出现 `os error 5`，说明窗口不是管理员的，重新打开再来一遍。出现别的报错，先看有没有打错。
  网还是不通的话，用另一台设备下载修复工具 [MyntraRepair-windows-amd64.exe](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-amd64.exe)
  （ARM 电脑用 [arm64 版](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-arm64.exe)），
  拷过来双击，点“是”。弹出“Windows 已保护你的电脑”的话，点“更多信息”→“仍要运行”。
- **macOS**：用管理员账户打开“终端”，粘贴这一行，按回车，再输入开机密码（输入时屏幕上不显示）：

  ```bash
  h='/Library/Application Support/Myntra Concord/MyntraConcordHelper'; sudo "$h" --release-kill-switch && sudo "$h" uninstall
  ```

  输完密码什么都没显示就是修好了。出现 `command not found`、网还是不通的话，用另一台设备下载修复工具
  [MyntraRepair-macos.zip](https://github.com/Link2theWorld/Myntra/releases/download/v2.4.0/MyntraRepair-macos.zip)，
  拷过来解压，双击 `MyntraRepair.command`，输入开机密码。系统说打不开的话，在“终端”里输入 `sudo sh `（末尾有空格），把
  `MyntraRepair.command` 拖进窗口，按回车，再输入开机密码。
- **Linux（Myntra Concord）**：软件还装着时运行：

  ```bash
  sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair
  ```

  文件已经手动删掉的，运行这一行：

  ```bash
  sudo sh -c 'systemctl disable --now myntra-concord-helper.service myntra-concord-bootguard.service 2>/dev/null; rm -f /etc/systemd/system/myntra-concord-helper.service /etc/systemd/system/myntra-concord-bootguard.service; systemctl daemon-reload 2>/dev/null; nft delete table inet myntra_killswitch 2>/dev/null; resolvectl revert myntra0 2>/dev/null; rm -rf /etc/myntra-concord /var/lib/myntra-concord /run/myntra-concord; true'
  ```

还上不了网的话，重启一次电脑。

浏览器还是打不开网页的话，多半是系统代理还开着，指着已经删掉的 Myntra。Windows 在“设置”→“网络和 Internet”→“代理”里
关掉“使用代理服务器”；macOS 在“系统设置”→“网络”→正在用的网络→“详细信息”→“代理”里，把开着的都关掉。

为什么会断网：开着严格模式就删了 Myntra，或者没用卸载程序（Linux 上是包管理器）直接删了文件，断网拦截会留在电脑上，
局域网也拦着，只有加进白名单的设备例外。上面的办法会撤掉拦截、关掉严格模式，在 Windows 上还会还原 WSL 的网络设置。
修复工具的源码在 [`core/cmd/repair`](core/cmd/repair)。

</details>

## 局限

- 有管理员权限的程序能删掉防火墙规则。请用普通账户运行 AI 助手和不可信的工具。
- 不开严格模式时，断开连接、退出，或者没开自动连接时启动 Myntra，流量都会直接连出，直到下次重启。
- 「国内直连」模式下，中国大陆的网站会看到你的真实 IP。介意的话请用全局模式。
- 以你的身份运行的 AI 助手，也能改 Myntra 的服务器、配置和局域网白名单。
- 手机版没有严格模式。不建议在安卓手机上使用 AI 软件，可能会导致封号等问题。

<details>
<summary><b>全部局限，按系统列出</b></summary>

**所有电脑**

- 能点 Myntra 自己按钮的程序，也能让它断开连接，不需要管理员授权。严格模式堵住了这一点：Myntra 连上之前什么都出不去，订阅、更新和测速也要等连上；放行直连要管理员批准，一直到 Myntra 再次连接或启动、或电脑重启为止。
- 打开严格模式不用任何人批准，所以别的程序也能把它打开，让电脑断网。
- AI 助手可以加一台自己控制的服务器，那台服务器就能看到你的真实 IP；也可以放行路由器，任何程序就都能经 UPnP 或 NAT-PMP 向路由器查到你的公网 IP。严格模式下，局域网白名单只能留在打开严格模式时的范围之内。
- 核心只听装在它旁边的 Myntra 应用的指令。这道检查认得出发指令的是哪个程序，认不出程序里跑的是谁的代码，所以以你的身份运行的程序，仍然可以把自己的代码放进 Myntra 里运行，再从那里指挥拥有管理员权限的核心。
- 策略组里 `DIRECT` 成员的健康检查，以及隧道建立前核心下载 geodata，都会直接连出。

**Windows**

- 管理员提示只写 MyntraConcordHelper。不是你自己发起的管理员提示，一律拒绝。
- 只有装在 Program Files 或其他只有管理员能改的文件夹里，TUN 和断网保护才能用，便携版也因此不再提供。
- 从外面连进来并被接受的连接及其回包不拦。
- Windows 沙盒、接在默认交换机上的 Hyper-V 虚拟机、桥接模式的 VMware 或 VirtualBox 虚拟机不在保护范围内。
- 请用卸载程序卸载，它会撤掉拦截、关掉严格模式，并尽量还原 WSL 的设置。直接删掉文件，这些都会留下。要降级到没有 WSL 防护的旧版本，先卸载新版再装旧版。

**macOS**

- 断网保护需要管理员账户，而且应用要放在「应用程序」里运行。
- 核心的那道检查靠应用文件认人，而这些文件你自己就能改，所以不管装在哪里，都挡不住以你的身份运行的程序。
- Intel Mac 停在 3.5.0，那一版会放行 root 拥有的所有连接，以 root 运行的程序能绕过断网保护。
- 拦截生效时，别的设备可能连不上这台 Mac 的文件共享和远程登录，要用就把对方加进局域网白名单。
- 直接删掉应用，拦截和以 root 运行的 Helper 会留下，管理员账户下的程序只要放到应用原来的位置就能指挥它。要删的话，先退出 Myntra，运行[常见问题](#删了-myntra-之后电脑上不了网怎么办)里的那条命令，再删文件。

**Linux**

- 只有 `x86_64` 包，只支持 Fedora、Debian 13 和 Ubuntu 26.04，不提供 AppImage。
- 清空或替换 nftables 规则的操作（如 `firewall-cmd --reload`）会暂时清掉断网保护。Myntra 会自动补上，但中间有一小段空档，此时隧道没连着的话，数据可能直连漏出。
- 没装 AppIndicator 扩展的 GNOME 桌面（如 Fedora Workstation 和 Debian 13）不显示托盘图标。关闭窗口后应用留在后台，从应用启动器再打开一次就能唤回。

**手机**

- iOS 的断网保护靠系统实现，默认打开：隧道意外断开时会自动重连，连上之前流量先被拦住。局域网、电话和推送通知不经过它；你自己断开连接后，流量会直连。见 [iOS 版的说明](ios/README_zh_CN.md#ios-版的不同之处)。
- 安卓的断网保护要自己到系统的 VPN 设置里打开，没打开时，断开或出错后流量会直连。安卓软件能读到手机的语言、时区和 SIM 卡信息，也能看出开着 VPN，这些 Myntra 都改不了。见[安卓版的说明](android/README_zh_CN.md#安卓版的不同之处)。

</details>

## 禁止用途

Myntra 只为个人在自己的电脑上保护隐私而做。以下用途一律禁止：

- 在中国大陆使用。
- 批量注册、养号、囤号，或运营号池。
- 蒸馏 AI 模型，包括批量采集模型的回答，拿去训练别的模型。
- 买卖、出租、共享账号，或者转售、中转 API。
- 规避服务商的封禁或风控，包括被封之后换号、换 IP 继续使用。
- 刷量、刷单、薅羊毛、撞库、恶意爬取等自动化滥用。
- 诈骗、赌博、洗钱、传播违法信息，以及其他违反当地法律的活动。

<details>
<summary><b>不提供帮助，也不接受为这些用途做的功能</b></summary>

对这些用途，本项目不提供任何帮助。相关的 Issue、Pull Request 和咨询一律直接关闭，不作回复。Myntra 也不会为批量和多账号做任何功能：多开、按进程分配不同出口、IP 轮换、命令行版，这类需求一概不接受。把 Myntra 用于上述用途的人，自行承担全部法律责任，与本项目和开发者无关。

官方版本只从[本仓库的发布页](https://github.com/Link2theWorld/Myntra/releases)和安装包自带的软件源提供。别人复刻、修改或重新打包的版本与本项目无关，本项目不为它们提供支持，也反对拿它们做上述任何一种用途。

</details>

## 免责声明

Myntra 是免费的开源工具，按「现状」提供，怎么用、有什么后果都由你自己负责。它能减少真实 IP 暴露的机会，但不保证匿名，也不保证账号不被封。

<details>
<summary><b>展开全文</b></summary>

- Myntra 是免费的开源工具，不提供服务器、节点、订阅或网络接入服务，也和提供这些服务的人没有合作、代理或担保关系。
- 请先确认在你所在的国家或地区使用它是合法的。怎么用、有什么后果，都由你自己负责。
- 它能减少真实 IP 暴露的机会，但不保证匿名，也不保证账号不被封，它管不到的情况见[局限](#局限)。如果身份暴露会危及你的
  人身安全，请不要只依靠它。
- 电脑版会改动系统的网络和防火墙设置。断网保护和严格模式生效时，电脑可能上不了网。卸载之前请先关掉严格模式；删掉之后还
  上不了网，见[常见问题](#删了-myntra-之后电脑上不了网怎么办)。
- 软件按「现状」提供，不附带任何担保。在法律允许的最大范围内，开发者和贡献者不对使用或无法使用它造成的损失负责。
- 开发者不收集你的订阅、节点、访问记录和日志。查询出口 IP、测试网络和检测指纹时会访问第三方网站，对方会看到你当时使用的
  IP 地址；没有连接时，那就是你的真实 IP。

完整内容在应用的「设置」→「免责声明」里，以每个版本附带的为准。本声明不限制 GPL-3.0 授予你的任何权利。

</details>

## 致谢

感谢 [FlClash](https://github.com/chen08209/FlClash) 贡献者提供以 GPL-3.0 发布的原始代码，
感谢 [Concord](https://github.com/concord-net/concord) 提供电脑版的代理内核，
以及 [mihomo](https://github.com/MetaCubeX/mihomo) 提供 iOS 版、安卓版和早期电脑版的内核。
NaiveProxy 支持来自 [NaiveProxy](https://github.com/klzgrad/naiveproxy) 和
[cronet-go](https://github.com/SagerNet/cronet-go)。

## 许可证

Myntra 以 [GPL-3.0 许可证](LICENSE) 发布。

## 联系

用法和功能建议请到[讨论区](https://github.com/Link2theWorld/Myntra/discussions)，软件出错请[提交问题反馈](https://github.com/Link2theWorld/Myntra/issues/new/choose)，
也欢迎 Pull Request；其他事情请发邮件到 [i@fand.dev](mailto:i@fand.dev)。

<p align="center"><a href="https://github.com/Link2theWorld">Link to the World</a></p>

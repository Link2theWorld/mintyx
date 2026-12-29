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

### 遇到问题

- **连上了，网页却打不开。** 登录服务商的网站，找到「安全组」或「防火墙」，放行部署完成时窗口里写的那个 TCP 端口（一般是 443）。
- **打印机、NAS、投屏用不了。** 局域网默认被拦，到「设置」→「常规」的局域网白名单里添加这些设备，见[功能](#功能)。
- **打不开中国大陆的网站。** 多半是服务器开着「拦截发往中国大陆的流量」，早先部署的服务器默认就开着。在这台服务器的「管理」→
  「面板设置」里，关掉「流量规则」下的这一项；流量经过中转时，路上每台 Mintyx 服务器都要关。切到「国内直连」也能打开，
  但这些网站会看到你的真实 IP，电脑上的 AI 助手访问它们时也一样。
- **服务器显示「需要重新配对」。** 在「服务器」页的「我管理的」里点这台服务器的「重新配对服务器」，再填一次服务器密码。账号、线路和访客都不会变。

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

## 功能

### 防泄露

- **防火墙级断网保护（Kill Switch）。** Windows 用 WFP，macOS 用 pf，Linux（Myntra Concord）用
  nftables，拦截 TUN 之外的一切流量（在 Linux 上同时拦截容器和虚拟机的转发流量）。从开机起一直拦到
  Myntra 接手，核心崩溃时拦截照样生效。断开连接或退出会放行到下次重启；暂停保护会彻底撤掉拦截，需要管理员授权。
  除了暂停保护，断开连接或核心没有管理员权限时，首页和托盘图标都会显示红色警告。
  在首页或「设置」→「常规」打开严格模式后，只要 Myntra 没连接就一直拦着，这时只有管理员能放行直连或关掉严格模式。
- **桌面端软路由模式。** 先确认当前网络的默认网关是外部软路由。在首页打开「软路由模式」并确认，Myntra 会断开本地代理，
  流量按系统网络设置发送。Myntra 无法验证实际出口，真实 IP 可能暴露。严格模式下不能启用。关闭开关后仍保持断开，
  点「连接」才会恢复本地代理。退出 Myntra 后此模式结束，原来的启动设置不变。
- **强制 TUN 模式和严格路由。** 没有只开系统代理的退路。
- **禁用 IPv6。** 不给流量留 IPv6 这条出口。
- **DNS 在服务端解析。** 查询进隧道；TCP 连接把域名交给服务端解析，隧道外的 53 端口 DNS 一律拦截。
- **WebRTC 和其他 UDP。** NaiveProxy 不支持 UDP，Myntra 会把 UDP（QUIC、WebRTC、游戏）交给同一台服务器上的
  Hysteria2、TUIC 或 Hysteria 节点，出口 IP 一致。没有这样的节点时，UDP 直接拒绝。
  「国内直连」模式下，软件发往中国大陆的 UDP 会直接连出，浏览器的不会，否则网页能用 WebRTC 看到你的真实地址。
  iOS 不告诉 Myntra 是哪个应用在连接，所以在 iOS 上，浏览器的也会直接连出。
- **局域网默认也拦。** 路由器后台、NAS、打印机、投屏都会被拦下。要用的设备在「设置」→「常规」的局域网白名单里添加。
  要搜到投屏、AirPlay 设备和打印机，还得加 224.0.0.251 和 239.255.255.250，AirDrop 要加 fe80::/10。
- **Windows 上的 WSL 2 也受保护。** 用机器策略把 WSL 2 固定为 VirtioProxy 联网，Linux 程序的连接由 Windows 代发，
  受同样的拦截（WSL 里 ping 不通）；仍以 NAT 启动的 WSL 虚拟机由 Hyper-V 防火墙拦下。装的 WSL 太旧、两样都管不住时，
  Myntra 会提示，运行 `wsl --update` 更新即可。

### 我的指纹

在 Windows x64 和 Apple 芯片的 Mac 上，看看网站和程序能从这台电脑读到什么，和出口对不对得上。一键把系统的时区、语言和地区
改成和出口所在地一致，或者和你选的「角色」（预设好的国家、时区和语言）一致。

「隐私」一组看定位和广告跟踪开没开、电脑叫什么名字、装了哪些输入法，会把打的字传给厂商的输入法标成高危；还会列出后来装进
系统的根证书，说明是谁的、哪个国家的，出口当地的电脑上一般会不会有，不要的可以直接删掉。发现“国际学术资源访问通道”的根证书会标成
高危并在连接时提醒，因为经过那个通道的内容能被对方解密。浏览器检测用的页面由本机提供，只读取，不改浏览器本身。

4.5.0 起多了「网络与代理」一组，检查 hosts 文件、本机开着的端口和代理环境变量。Windows 上还会看 DNS、时间同步和
远程访问，另有「系统与安全」一组，看 Windows 的安全设置、激活状态、开发者模式、管理员账户和虚拟机特征。

5.0.0 起，有一台服务器把流量转给另一台时，这一页会多出「真实延迟」总开关。这种线路上，网站量到的 TCP 延迟是最后一台的，只有
几毫秒，TLS 延迟却是你的，两个一比就知道是代理；打开后两个一致。一个开关管两台，两台都要是 Mintyx 1.1.0 以上，并且在 Myntra 里
配对过，第一跳要用 REALITY 或 Naive 线路。代价是每个新连接多等一个来回。它只管延迟，网站还可能从别的地方认出代理。

### 正在对话

在 Windows 和 macOS 上，首页显示 Claude、Codex、Antigravity 各有几条对话同时在跑，分三档，数字可以自己调。点开能看到还有
哪些软件在连它们：编程软件、看剩余额度的小工具、中转、脚本，以及大约连了几次。只统计和提醒，不拦任何连接，数据来自这台电脑上的
记录；各家都没有公布过多少条算安全。4.5.0 起，在 Windows 上锁屏以后，或者电脑正被远程控制时，还有对话在跑也会提醒。

### 流量和联网记录

电脑版在首页点「流量」卡片，或者打开「设置」里的「流量」，就能看到这一页。4.4.3 起提供，4.4.4 起两部分合成一页。

- **用量。** 按日、周、月、年画图，列出每个软件、每台服务器、每个网站各用了多少。点一个软件，就只看它走了哪些服务器、
  上了哪些网站。默认不记录，点「开始统计」才开始。记录只存在这台电脑上，不进备份，随时可以清空；每小时的明细留 35 天，更早的
  按天合并。
- **联网记录。** 每条都写明是哪个软件发的、去了哪个网站、走了哪台服务器，可以按软件、服务器和状态筛选，也可以搜域名。只留这次打开
  Myntra 以来最近的 2000 条，不写进硬盘。

### 自己的服务器，像桌面一样打开

- **在 Myntra 里管理自己的服务器。** 用 [Mintyx](https://github.com/Link2theWorld/mintyx) 部署并配对的服务器出现在
  「服务器」页的「我管理的」里。概览告诉你服务器是否正常、哪里要修，线路、访客、出口和分流、应用、攻击记录和日志也都在这里管，
  不用另开浏览器。
- **每台服务器一张桌面。** 窗口够宽时，每台服务器是一张像 macOS 的桌面，各项功能和服务器上的应用各开一个窗口，活动监视器画出
  CPU、内存、磁盘和网络的用量。服务器是 Mintyx v0.9.1 或更新的版本时，还能在桌面上开终端，点图标打开装好的软件；
  v1.0.0 或更新的版本，文件、Docker、网站、任务管理、流量统计和测速都有自己的窗口，不用敲命令。
- **在自己的服务器上用 Claude Code、Codex 和 Hermes Agent。** 在服务器的「应用中心」里安装。Claude Code 和 Codex 的登录、
  换模型、更新、选文件夹启动都是按钮，对话本身仍在终端里，账号要自己准备。这些按钮需要 Myntra 4.2.0 或更新的版本，
  服务器上的 Mintyx 要是 v1.0.0 或更新的版本。断网保护只管装了 Myntra 的这台电脑，不管服务器。
- **登录钥匙和备份。** Mac 上可以改用登录钥匙和 Touch ID 登录面板；备份可以带上服务器配对，用备份密码加密，恢复时也可以只恢复服务器。

### 协议和线路

- **内置 NaiveProxy。** 通过 HTTPS（HTTP/2）或 QUIC 连接 NaiveProxy 服务端，底层是经
  [cronet-go](https://github.com/SagerNet/cronet-go) 调用的 Chromium 网络栈。
- **一个开关切两种分流。** 全局（默认）全部走服务器；「国内直连」让中国大陆的目标直接访问（包括微信在中国大陆以外连的腾讯服务器），
  其余走服务器。全局模式下打不开中国大陆的网站，多半是服务器拦了它们（很多服务端会拦 `geosite:cn`，
  早先部署的 Mintyx 也默认拦），在服务器上关掉这项拦截即可，见[遇到问题](#遇到问题)。跑 AI 助手的电脑请用全局模式。
- **一眼看懂的首页。** 世界地图画出流量从这台电脑到出口的线路。链式代理（`dialer-proxy`）的每一跳都画出来，连上后线路会流动。
  下面一个大按钮负责连接和断开，旁边是出口 IP、带网速的「流量」卡片、分流开关和严格模式开关。每台服务器是一面国旗，点一下就换过去，
  也能换协议。点地图上的出口，能看到服务器用什么协议连到它（服务器要已经配对）。粘贴分享链接就能添加服务器。

## 防泄露是怎么做到的

| 程序可能尝试的路径 | Myntra 的处理 |
| --- | --- |
| 无视系统代理 | 所有流量都被 TUN 接管，严格路由保证 TUN 说了算。 |
| 绑定物理网卡或开原始套接字 | 不从 TUN 出去的包都被防火墙拦下。 |
| 去问运营商的 DNS | 隧道外的 53 端口被拦截。TUN 用 fake-ip 应答，真正的解析在服务端完成，或经隧道内的 DoH 完成。 |
| IPv6 | 拒绝。 |
| WebRTC、STUN 等 UDP | 交给同一服务器上配对的 UDP 节点，否则拒绝。 |
| 核心崩溃 | 防火墙规则比核心活得久，机器保持断网，不会裸奔。 |

仍允许在隧道外通行的只有：本机回环、DHCP 和邻居发现、局域网白名单里的设备，以及核心自己的连接（连服务器的，
和[局限](#局限)里列出的几种）。

更多细节见[知识库](docs/README.md)。

## 支持的链接

在首页点「＋」，粘贴订阅链接或分享链接。扫二维码、选文件这些办法在「服务器」页。

```text
naive+https://user:password@example.com:443#东京
naive+quic://user:password@example.com:443#东京
hysteria2://password@example.com:443#东京-UDP
```

Hysteria2（`hy2://`、`hysteria2://`）、TUIC、VLESS、VMess、Trojan、Shadowsocks、AnyTLS 和 SOCKS 链接也都能用。
NaiveProxy 节点和它的 UDP 节点填同一个服务器地址，Myntra 会自动配对。

## 常见问题

### 怎么防止 AI 助手泄露我的真实 IP？

电脑连上 Myntra，再用没有管理员权限的普通账户运行 AI 助手。Claude Code、Codex、Cursor 就算无视代理设置、绑定物理网卡、
自己开 UDP 套接字，不走隧道的流量照样被防火墙拦下。分流要用全局模式：「国内直连」模式下，AI 助手访问中国大陆的网站时也是直连。

### Myntra 能防 DNS 泄露、IPv6 泄露和 WebRTC 泄露吗？

能。隧道外的明文 DNS 被拦截，解析在服务端完成；IPv6 直接拒绝；WebRTC / STUN 走同一服务器上配对的 UDP 节点，
没有就拒绝。细节见[防泄露是怎么做到的](#防泄露是怎么做到的)。

### 断线或者核心崩溃了会怎样？

机器保持断网。断网保护做在 Windows 筛选平台（WFP）、pf 或 nftables 里，不在 App 里，所以核心崩了它还在，从开机一直守到
Myntra 接手。

### 删了 Myntra 之后电脑上不了网怎么办？

Myntra 还装着的话，在它的设置里关掉严格模式就行。已经删了的，照下面做，不用上网：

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

### Myntra 是 VPN 吗？需要自己的服务器吗？

它不是 VPN 服务，不提供服务器，需要你自己有一台。它用 TUN 接管全部流量，效果上相当于带断网保护的全局 VPN。
最省事的办法是用 [Mintyx](https://github.com/Link2theWorld/mintyx) 部署一台，见[快速开始](#快速开始)。用 NaiveProxy 的话，
最好在同一台机器上再开一个 Hysteria2 或 TUIC 节点承载 UDP。

### Myntra 和 Clash 客户端有什么不同？

Myntra 专注于把流量留在隧道内。它不提供系统代理模式：TUN 和严格路由始终开启，防火墙拦截绕过隧道的流量，
默认禁止访问局域网，并内置 NaiveProxy 支持。

### 和印度的服装电商 Myntra 有关系吗？

没有。这个项目与印度的服装电商 Myntra 没有关系。

## 与其他客户端有何不同

| 防护维度 | Myntra | 普通 Clash 客户端 | 常见商业 VPN |
| --- | --- | --- | --- |
| **防火墙级断网保护** | Windows WFP / macOS pf / Linux nftables，核心崩溃或开机前仍生效 | 通常仅靠 TUN 路由，程序绑物理网卡可绕过 | 随厂商实现不一 |
| **NaiveProxy（Chromium 栈）** | 内置 `cronet-go`（HTTP/2 &amp; QUIC） | 通常不内置 | 极少支持 |
| **WebRTC / UDP 防泄露** | 同服务器 Hysteria2 / TUIC 配对承载，无节点则直接拒绝 | 依赖规则与协议配置 | 仅走 VPN 通道 |
| **Windows WSL 2 防护** | 固定 VirtioProxy 策略 + Hyper-V 防火墙拦截 | NAT 模式下容易泄露 | 常需手工配置 |
| **局域网隔离** | 默认拦截，按需加入白名单 | 默认放行 | 实现不一 |
| **配套自建服务端** | [Mintyx](https://github.com/Link2theWorld/mintyx) 部署器一键部署并自动配对，在 Myntra 里管理 | 手动导入订阅 | 封闭服务器 |

## 禁止用途

Myntra 只为个人在自己的电脑上保护隐私而做。以下用途一律禁止：

- 在中国大陆使用。
- 批量注册、养号、囤号，或运营号池。
- 蒸馏 AI 模型，包括批量采集模型的回答，拿去训练别的模型。
- 买卖、出租、共享账号，或者转售、中转 API。
- 规避服务商的封禁或风控，包括被封之后换号、换 IP 继续使用。
- 刷量、刷单、薅羊毛、撞库、恶意爬取等自动化滥用。
- 诈骗、赌博、洗钱、传播违法信息，以及其他违反当地法律的活动。

对这些用途，本项目不提供任何帮助。相关的 Issue、Pull Request 和咨询一律直接关闭，不作回复。Myntra 也不会为批量和多账号做任何功能：多开、按进程分配不同出口、IP 轮换、命令行版，这类需求一概不接受。把 Myntra 用于上述用途的人，自行承担全部法律责任，与本项目和开发者无关。

官方版本只从[本仓库的发布页](https://github.com/Link2theWorld/Myntra/releases)和安装包自带的软件源提供。别人复刻、修改或重新打包的版本与本项目无关，本项目不为它们提供支持，也反对拿它们做上述任何一种用途。

## 免责声明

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

## 下载

### 支持的系统

| 系统 | 支持的版本 | 怎么装 | 更新 |
| --- | --- | --- | --- |
| Windows | Windows 10 及以上，x64 和 ARM64 | 安装包 | x64 持续更新；ARM64 停在 3.5.0 |
| macOS | macOS 12 及以上，Apple 芯片和 Intel | dmg | Apple 芯片持续更新；Intel 停在 3.5.0 |
| Linux（deb 系） | Debian 13、Ubuntu 26.04，x86_64 | `.deb`，自带 apt 软件源 | 持续更新 |
| Linux（rpm 系） | Fedora，x86_64 | `.rpm`，自带 dnf 软件源 | 持续更新 |
| iOS | iOS 15 及以上，iPhone 和 iPad | 不提供安装包，用 Mac 和自己的 Apple 开发者账号编译签名，见 [ios/README_zh_CN.md](ios/README_zh_CN.md) | 自己从源码重新编译 |
| 安卓 | Android 7.0 及以上 | `.apk`（arm64），在[安卓版的发布页](https://github.com/Link2theWorld/Myntra/releases?q=android)下载，见 [android/README_zh_CN.md](android/README_zh_CN.md)。**不建议在安卓手机上使用 AI 软件，可能会被封号** | 有更新，版本号单独计算 |

iOS 和安卓都不让应用自己设防火墙，所以手机版没有严格模式，断网保护靠系统提供：iOS 上默认打开，安卓上要到系统设置里打开，见[局限](#局限)。

### 下载安装包

到 [GitHub Releases](https://github.com/Link2theWorld/Myntra/releases/latest) 下载最新版本。

| 平台 | 文件 |
| --- | --- |
| Windows 10 及以上，x64 | `Myntra-Concord-<版本>-windows-amd64-setup.exe` |
| macOS 12 及以上，Apple 芯片 | `Myntra-Concord-<版本>-macos-arm64.dmg` |
| Linux（Fedora，x86_64） | `Myntra-Concord-<版本>-linux-amd64.rpm` |
| Linux（Debian 13 或 Ubuntu 26.04，x86_64） | `Myntra-Concord-<版本>-linux-amd64.deb` |

下面这些平台停在 Myntra Concord 3.5.0，之后的版本不再提供，请到 [3.5.0 的发布页](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0) 下载。
它们的应用内更新也停在 3.5.0。

| 平台 | 文件 |
| --- | --- |
| Windows 10 及以上，ARM64 | `Myntra-Concord-3.5.0-windows-arm64-setup.exe`，或 `-portable.zip` 便携版 |
| macOS 12 及以上，Intel | `Myntra-Concord-3.5.0-macos-amd64.dmg` |

Windows 便携版到 4.4.5 为止，以后只出安装包，原因见[局限](#局限)。换成安装版：先退出 Myntra，运行便携版文件夹里的
`Uninstall Myntra.exe`，再装安装包。服务器和设置都会留着，严格模式会在这一步关掉，装好后重新打开。每个版本都附带
`SHA256SUMS` 文件和它的签名。

- **macOS：** 打开 dmg，把 Myntra 拖进「应用程序」，再从「应用程序」里打开。直接在 dmg 里打开的话，断网保护不会生效。
- **Windows：** 安装包没有微软的代码签名，系统可能提示「Windows 已保护你的电脑」。点「更多信息」，再点「仍要运行」。
- **Linux（Fedora，Myntra Concord）：** 正式发布的 `.rpm` 包与 `dnf` 软件源元数据均使用 **Myntra Concord rpm signing**
  GPG 密钥签名（指纹 `E229C704ABB90E2264DB55830AA57416EDF040CF`，公钥位于仓库
  [`linux/packaging/rpm/myntra-concord-rpm.asc`](linux/packaging/rpm/myntra-concord-rpm.asc) 与
  `https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc`），同时附带
  `Myntra-Concord-<版本>-SHA256SUMS` 和 `SHA256SUMS.sig`。导入公钥并用 `dnf` 安装：

  ```bash
  sudo rpm --import https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc
  sudo dnf install ./Myntra-Concord-<版本>-linux-amd64.rpm
  ```

  安装后会自动写入 `/etc/yum.repos.d/myntra-concord.repo`（指向 GitHub Pages 上的签名软件源 `rpm/stable/` 与
  `rpm/pre/`，启用 `gpgcheck=1` 和 `repo_gpgcheck=1`），之后可通过 `sudo dnf upgrade`、GNOME 软件中心或
  Myntra Concord 的 Helper 应用内更新自动升级。首次启动时按 polkit 提示完成管理员授权，以注册 Helper 服务并启用
  nftables 断网保护。干净卸载（自动撤掉断网保护、移除 systemd 单元、删除 `inet myntra_killswitch` 表并还原
  `resolvectl` DNS）：

  ```bash
  sudo dnf remove myntra-concord
  ```

- **Linux（Debian 13、Ubuntu 26.04，Myntra Concord）：** 只支持这两个版本。用 `apt` 安装下载的 `.deb`：

  ```bash
  sudo apt install ./Myntra-Concord-<版本>-linux-amd64.deb
  ```

  安装后会自动写入 `/etc/apt/sources.list.d/myntra-concord.sources` 和公钥 `/usr/share/keyrings/myntra-concord.asc`，
  指向 GitHub Pages 上的软件源 `deb/stable/` 与 `deb/pre/`。软件源用上面同一把 **Myntra Concord rpm signing** 密钥签名
  （指纹 `E229C704ABB90E2264DB55830AA57416EDF040CF`），之后可通过 `sudo apt update && sudo apt upgrade`、系统的软件更新器或
  Myntra Concord 的 Helper 应用内更新升级。`.deb` 文件本身不带 GPG 签名，下载后可以用 `Myntra-Concord-<版本>-SHA256SUMS`
  和 `SHA256SUMS.sig` 核对。依赖里有 `systemd-resolved`：Ubuntu 默认就装着；Debian 13 默认没有，安装时会一并装上，
  它会接管 `/etc/resolv.conf`。首次启动时按 polkit 提示完成管理员授权，以注册 Helper 服务并启用 nftables 断网保护。
  干净卸载（撤掉断网保护和 Helper 服务，同时删掉软件源配置）：

  ```bash
  sudo apt purge myntra-concord
  ```

- **iOS：** 不提供安装包，App Store 只允许机构上架 VPN 应用。要在 iPhone 或 iPad 上用，需要一台 Mac 和付费的 Apple
  开发者账号，自己构建、签名，步骤见 [ios/README_zh_CN.md](ios/README_zh_CN.md)。装新版本前先断开 Myntra 的连接。
- **安卓：** 在[安卓版的发布页](https://github.com/Link2theWorld/Myntra/releases?q=android)下载 `.apk`，传到手机上打开，再到系统设置里打开断网保护，
  步骤见 [android/README_zh_CN.md](android/README_zh_CN.md)。不建议在安卓手机上使用 AI 软件
  （比如 Claude、ChatGPT），可能会导致封号等问题：安卓软件能读到手机的语言、时区和 SIM 卡信息，也能看出手机开着 VPN，
  这些 Myntra 都改不了，也遮不住。

## 从源码构建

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

iOS 版不提供下载：App Store 只允许机构上架 VPN 应用。[ios/README_zh_CN.md](ios/README_zh_CN.md) 说明了怎样自己构建
iOS 版，并用自己的 Apple 开发者账号签名。安卓版也能自己构建，见 [android/README_zh_CN.md](android/README_zh_CN.md)。

## 局限

- 安装防火墙规则需要管理员权限，拥有同样权限的进程也能删掉它们。请用普通账户运行 AI 助手和不可信的工具。
- macOS 上，4.1.1 起断网保护只放行 Myntra 自己的核心。Intel Mac 停在 3.5.0，那一版的 pf 规则会放行 root 拥有的所有连接，
  所以在这些 Mac 上，以 root 运行的程序能绕过断网保护。
- macOS 上的断网保护需要管理员账户，而且应用要放在「应用程序」里运行，不能直接从安装包镜像里打开。
- 核心只听装在它旁边的 Myntra 应用的指令（macOS 上是安装它那份管理员副本的应用），靠文件认出这个应用，所以这道检查只和应用文件的权限一样牢。
  会原地自我更新的 macOS 应用，文件你自己就能改。Windows 上这些文件还包括 Helper，它是每次开机都以 SYSTEM 身份启动的服务，
  所以 4.5.0 起，Helper 只从 Program Files 或其他只有管理员能改的文件夹里运行。装在别处，就用不了 TUN 和断网保护，
  便携版也因此不再提供。即便装在 Program Files，这道检查也只认得发指令的是哪个程序，认不出程序里
  跑的是谁的代码，所以以你的身份运行的程序仍然可以把自己的代码放进 Myntra 里运行，再从那里指挥拥有管理员权限的核心。
  macOS 上不管装在哪里，这道检查都挡不住以你的身份运行的程序。
- iOS 不给应用防火墙，所以 iOS 版没有严格模式，断网保护靠系统实现：隧道意外断开时会自动重连，连上之前流量先被拦住。
  局域网、电话和推送通知不经过它；你自己断开连接后，流量会直连。其他不同之处见
  [iOS 版的说明](ios/README_zh_CN.md#ios-版的不同之处)。
- 安卓版的断网保护由系统提供，要自己到系统的 VPN 设置里打开；没打开时，断开或出错后流量会直连。安卓版也没有严格模式。
  安卓软件能读到手机的 SIM 卡、时区等信息，也能看出开着 VPN，所以不建议在安卓手机上使用 AI 软件，可能会导致封号等问题。
  其他不同之处见[安卓版的说明](android/README_zh_CN.md#安卓版的不同之处)。
- 「国内直连」模式下，中国大陆的目标会看到你的真实 IP，这是这个模式本来的设计。介意的话请用全局模式。
- 不开严格模式时，断开连接、退出，或者没开自动连接时启动 Myntra，流量都会直接连出，直到下次重启，而且不需要
  管理员授权。能点 Myntra 自己按钮的程序也能这么做。
- 严格模式（Windows 安装版、macOS 和 Linux / Myntra Concord）堵住了这一点。开着时，Myntra 连上之前什么都出不去，核心自己的连接也一样，
  所以订阅、更新和测速都要等连上。放行直连要管理员批准，一直到 Myntra 再次连接或启动、或电脑重启为止。打开严格
  模式不用任何人批准，所以别的程序也能把它打开，让电脑断网。Windows 的管理员提示只写 MyntraConcordHelper：不是你自己
  发起的管理员提示，一律拒绝。
- 服务器、配置和局域网白名单你能改，以你的身份运行的 AI 助手也能改：它可以加一台自己控制的服务器，那台服务器就能看到
  你的真实 IP；也可以放行路由器，任何程序就都能经 UPnP 或 NAT-PMP 向路由器查到你的公网 IP。严格模式下，局域网白名单
  只能留在打开严格模式时的范围之内。
- Windows 上，从外面连进来并被接受的连接及其回包不拦。macOS 上，4.1.1 起拦截生效时，别的设备可能连不上这台 Mac 的
  文件共享和远程登录，要用就把对方加进局域网白名单。
- 策略组里 `DIRECT` 成员的健康检查，以及隧道建立前核心下载 geodata，都会直接连出。
- **Linux 安装包范围：** **Myntra Concord** 只有 `x86_64` 包：给 Fedora 的 GPG 签名 `.rpm`
  （`Myntra-Concord-<版本>-linux-amd64.rpm`，签名指纹 `E229C704ABB90E2264DB55830AA57416EDF040CF`），和给 Debian 13、
  Ubuntu 26.04 的 `.deb`（`Myntra-Concord-<版本>-linux-amd64.deb`，只支持这两个版本），不提供 AppImage 或 `arm64` 包。排除 AppImage 是因为其 FUSE 挂载带 `nosuid` 且位于用户可写文件内，无法安全安装或运行特权 Helper。
- **Linux 防火墙重载恢复窗口：** 会清空或替换内核 nftables 规则集的操作（如 `firewall-cmd --reload`、
  `systemctl restart nftables` 或 `nft flush ruleset`）会暂时清掉 Myntra 的 `inet myntra_killswitch` 表。Helper 会监测
  规则表移除并自动重新下发，但在清空与重新生效之间存在不可避免的短暂时间窗口——此时如果隧道未连接，数据包可能直连漏出。
  此外，任何具备 root 权限的进程也都可以修改或删除该 nftables 表。
- **未装 AppIndicator 扩展的 GNOME 桌面：** 在默认未安装 AppIndicator / StatusNotifier 扩展的 GNOME 桌面上（如 Fedora
  Workstation 和 Debian 13；Ubuntu 自带这个扩展），系统托盘图标不会显示。关闭窗口后应用会留在后台，再次从应用启动器打开 **Myntra Concord**（或运行 `myntra-concord`）
  即可把窗口唤回前台。
- **Linux 更新方式：** 通过 `.rpm` 安装且特权 Helper 就绪时，应用内更新和回滚会先同时校验 `SHA256SUMS`/`.sig` 与
  固定的 RPM GPG 签名（`E229C704ABB90E2264DB55830AA57416EDF040CF`），再经由 Helper 调用 `dnf` 安装本地 `.rpm`（断网保护
  生效期间同样可用）；也可以直接通过 `/etc/yum.repos.d/myntra-concord.repo` 配置的 GitHub Pages 签名软件源（`rpm/stable/`、
  `rpm/pre/`）用 `dnf upgrade` 或 GNOME 软件中心升级。通过 `.deb` 安装时，Helper 先校验 `SHA256SUMS`/`.sig`，再核对包名、
  架构和版本，然后调用 `apt-get` 安装本地 `.deb`（断网保护生效期间同样可用；Ubuntu 的自动更新占着软件包锁时会等它
  结束）；也可以用 `apt upgrade` 从 `deb/stable/`、`deb/pre/` 升级。Helper 不可用时，应用内更新会回退为打开 GitHub 发布下载页。
- **Linux 卸载与手动删文件恢复：** 用 `sudo dnf remove myntra-concord` 或 `sudo apt purge myntra-concord` 正常卸载会自动撤掉断网保护、删除
  `myntra-concord-helper.service` 与 `myntra-concord-bootguard.service`、`inet myntra_killswitch` 表并还原 `myntra0`
  上的 `resolvectl` DNS。如果开着严格模式却手动删掉了文件，请按[常见问题](#删了-myntra-之后电脑上不了网怎么办)里的 Linux
  应急修复命令恢复网络。
- Windows 沙盒、接在默认交换机上的 Hyper-V 虚拟机、桥接模式的 VMware 或 VirtualBox 虚拟机不在保护范围内。
- Windows 卸载程序会删掉 Helper 服务、撤掉拦截、关掉严格模式，并尽量把 WSL 策略和 WSL 的 Hyper-V 防火墙设置恢复成
  Myntra 改动之前的样子，管理员之后改过的除外。4.4.0 到 4.4.5 便携版里的 `Uninstall Myntra.exe` 也会做这些。
  两样都没用、直接删掉 Myntra，这些都会留下。macOS 上直接
  删掉应用，拦截、以 root 运行的 Helper 和它那份核心也会留下，管理员账户下的程序只要放到应用原来的位置就能指挥这个 Helper。
  要这样删的话，先退出 Myntra，运行[常见问题](#删了-myntra-之后电脑上不了网怎么办)里的那条命令，再删文件；已经删了的，用同一条命令
  清理。降级到没有 WSL 防护的版本，WSL 策略和防火墙设置会留下，而旧版本撤销不了：先卸载新版再装旧版，已经装了的用常见问题里的
  修复工具。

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

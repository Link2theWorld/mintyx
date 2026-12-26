# Frequently Asked Questions · 常见问题

[English](#english) · [普通话](#普通话)

## English

### How do I keep Claude Code or Codex from leaking my real IP address?

Run the agent on a computer where Myntra is connected, under a standard user account, with routing on **Global**.

An agent, or a tool it starts, can ignore proxy settings, bind the physical network adapter, ask the ISP's DNS server or open its own UDP sockets. The system firewall blocks what does not go through the tunnel. [AI agents and your real IP address](AI_AGENT_IP_LEAK.md) covers the setup and the limits.

Myntra lowers the chance of exposing your real IP address. It does not keep your accounts from being banned.

### Claude Code or Codex ignores HTTP_PROXY. What can I do?

Use a TUN. It captures a program's traffic whether or not the program reads proxy variables.

`HTTP_PROXY` and `HTTPS_PROXY` are only requests, and each program decides whether to follow them. If you stay with variables, check two things first: Claude Code [reads them once, at launch, and does not support SOCKS proxies](https://code.claude.com/docs/en/network-config). Users have also reported requests that skipped the proxy in [Claude Code](https://github.com/anthropics/claude-code/issues/15212) and uneven proxy support in [Codex](https://github.com/openai/codex/issues/4242).

Myntra always runs a TUN, so you do not need these variables. If an old one still points to `127.0.0.1:7890`, remove it: since 4.1.0 that port is closed unless you turn it on in **Settings › General › Inbound**.

### Can I run Claude Code or Codex on my own server?

Yes. On Windows x64 and Macs with Apple silicon, Myntra opens a server paired through [Mintyx](https://github.com/Link2theWorld/mintyx) like a desktop, and Claude Code, Codex and Hermes Agent can be installed from there.

Claude Code and Codex have buttons to sign in, change the model, update and start in a chosen folder. The conversation stays in the terminal, and you bring your own accounts. This needs Myntra 4.2.0 or later, and Mintyx 1.0.0 or later on the server. The kill switch protects the computer Myntra runs on, not the server.

### Does Myntra stop DNS, IPv6 and WebRTC leaks?

Yes, on the desktop while it is connected. Plain DNS outside the tunnel is blocked, IPv6 is rejected, and WebRTC goes through a UDP node on the same server or is refused.

### What happens if the core crashes or the computer restarts?

The computer stays offline until Myntra takes over again. The rules live in the system firewall, not in the app, so they outlive a crash and hold from boot. If you disconnect it yourself, the block lifts, unless **Strict mode** is on.

### My computer is offline after removing Myntra. How do I fix it?

On Windows and macOS one command does it, with no network: [Kill switch and recovery](KILL_SWITCH_AND_RECOVERY.md#3-recovering-internet-access-after-removing-myntra) has it, and how to get it onto that computer. The Windows portable version, 4.4.0 and later, has `Uninstall Myntra.exe` in its folder instead. Close any AI agent first, because afterwards the computer connects directly from your real IP address. On Linux, run:

```bash
sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair
```

The firewall block stays when Myntra is removed with strict mode on, or without its uninstaller. The page above has every step and the repair tool for when the command cannot run.

### Can I use Claude or ChatGPT on an Android phone with Myntra?

**Not recommended: your account may be banned.** Android apps can read the phone's language, time zone and SIM, and can tell that a VPN is on. Myntra can't change or hide that. Use a computer instead.

### Does Myntra include a server or a subscription?

No. You rent your own server, and Myntra can deploy Mintyx on it. You can also import share links you already have. Myntra itself is free and open source (GPL-3.0).

### Is this the Myntra shopping app?

No. Myntra (this project) is not affiliated with Myntra, the fashion store in India.

## 普通话

### 怎么避免 Claude Code、Codex 这类 AI 助手露出真实 IP？

在电脑上连接 Myntra，分流选「全局」，再用普通用户身份运行 AI 助手。

AI 助手和它启动的工具，可能不理会代理设置，也可能自己绑定物理网卡、去问运营商的 DNS，或者直接发 UDP。不走隧道的流量，会被系统防火墙拦下。跑 AI 助手的电脑不要选「国内直连」，那样中国大陆的网站会看到你的真实 IP。设置方法和局限见[这篇说明](AI_AGENT_IP_LEAK.md)。

Myntra 能减少真实 IP 暴露的机会，但不保证账号不被封。

### Claude Code 要不要开 TUN 模式？

想让整台电脑的流量都进隧道，就要开。用 Myntra 不用另外设置，它一直是 TUN 模式。

Claude Code 会读 `HTTP_PROXY` 这类环境变量，但[只在启动时读一次，也不支持 SOCKS 代理](https://code.claude.com/docs/en/network-config)。它启动的其他工具读不读，要看各自的写法。TUN 是一块虚拟网卡，不靠程序配合。要注意，Myntra 接管的是整台电脑，不是按程序分流。

如果以前把代理变量设成了 `127.0.0.1:7890`，请删掉。从 4.1.0 起，这个端口默认关闭，要用的话到「设置 › 常规 › 入站」里打开。

### 能在自己的服务器上用 Claude Code 或 Codex 吗？

能。在 Windows x64 和 Apple 芯片的 Mac 上，用 [Mintyx](https://github.com/Link2theWorld/mintyx) 配对过的服务器可以像桌面一样打开，在里面就能装 Claude Code、Codex 和 Hermes Agent。

前两个的登录、换模型、更新和选文件夹启动都是按钮，对话仍在终端里，账号自备。Myntra 要 4.2.0 或更新的版本，服务器上的 Mintyx 要 1.0.0 或更新的版本。断网保护只管装了 Myntra 的这台电脑，不管服务器。

### 删掉 Myntra 后，电脑上不了网怎么办？

Windows 和 macOS 上运行一条命令就行，不用上网，命令和怎么拷到这台电脑上见[断网保护与恢复](KILL_SWITCH_AND_RECOVERY.md#3-recovering-internet-access-after-removing-myntra)。Windows 便携版从 4.4.0 起，双击文件夹里的 `Uninstall Myntra.exe` 就行。先关掉正在跑的 AI 助手，因为修好以后，这台电脑会用真实 IP 直接上网。Linux 运行这条命令：

```bash
sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair
```

开着严格模式删掉软件，或者没用卸载程序直接删文件，系统防火墙的拦截会留下来。那条命令用不了的话，上面那一页里还有修复工具的下载地址和完整步骤。

### 连上以后，打印机、NAS、投屏用不了怎么办？

到「设置 › 常规」的局域网白名单里，添加这些设备的 IP。局域网默认是拦着的。

要搜到投屏、AirPlay 设备和打印机，还要加 `224.0.0.251` 和 `239.255.255.250`。AirDrop 要加 `fe80::/10`。

### 为什么不建议在安卓手机上用 Claude、ChatGPT？

因为可能会导致封号。安卓软件能读到手机的语言、时区和 SIM 卡信息，也能看出手机开着 VPN，这些 Myntra 都改不了，也遮不住。请改用电脑。

### 哪些平台还在更新？

Windows x64、Apple 芯片的 Mac 和安卓。安卓的版本号单独编。

Windows ARM64、Intel Mac 和 Linux（Fedora、Debian 13、Ubuntu 26.04）停在 3.5.0。iOS 要自己在 Mac 上编译和签名，没有断网保护。

### Myntra 提供服务器吗？

不提供，服务器要自己租。租好以后，可以在 Myntra 里用 Mintyx 部署，也可以导入自己已有的分享链接。

### 它和购物软件 Myntra 有关系吗？

没有。这个项目与印度的服装电商 Myntra 没有关系。

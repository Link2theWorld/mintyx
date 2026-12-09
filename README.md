<div align="center">

<img src="docs/brand/mintyx-mark.png" width="128" alt="Mintyx logo">

# Mintyx

</div>

VPS 上的苹果式体验，把运维变简单，专为普通人设计。带一键部署器：在自己的电脑上点几下，就能把面板装到海外服务器上，拿到第一条线路。

Server ops made simple, designed for everyday people. A self-hosted Xray panel, with a desktop deployer that installs it on your server over SSH.

## 教学视频

3 分钟看完：一键部署、基础功能、只有 Mintyx 才有的功能。

https://github.com/user-attachments/assets/86d28c96-c89a-4ff3-a594-acabcf82d8ec

## 开始用

**1. 下载部署器**

| 你的电脑 | 下载 |
|---|---|
| Windows 10 / 11 | [mintyx-deploy-windows.exe](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-windows.exe) |
| macOS（Apple 芯片和 Intel 都能用） | [mintyx-deploy-macos.zip](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-macos.zip) |
| Linux（x86_64） | [mintyx-deploy-linux.tar.gz](https://github.com/Link2theWorld/mintyx/releases/latest/download/mintyx-deploy-linux.tar.gz) |

所有版本和 SHA-256 校验值在 [Releases 页面](https://github.com/Link2theWorld/mintyx/releases)。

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
2. 选服务器所在的地区，点“开始部署”。部署器会检查系统、上传面板、安装 Xray 和 Naive 线路用的 Caddy、注册开机自启的服务，几分钟就好。
3. 部署完，用手机客户端扫二维码，或者复制链接导入。页面下方会写每种系统该装哪个 App。
4. 管理员密码只显示这一次，先存好。
5. 点“打开面板”进管理后台。

服务器要求：使用 systemd 的 64 位 Linux（x86_64 或 arm64），用 root 或能 sudo 的用户登录。

## 面板里有什么

- **概览**：线路和访客数量、总流量、Xray 和 Caddy 的运行状态，服务器的运行时长、负载、内存和磁盘。磁盘或内存快不够用时标出来，也可以发邮件提醒。
- **线路**：VLESS + REALITY、VLESS + XHTTP、Hysteria2、NaiveProxy 四种入站，端口和密钥自动生成。REALITY 走 443/tcp，Hysteria2 走 443/udp，可以放在同一台服务器上。NaiveProxy 由面板托管的 Caddy 接住后交给 Xray，流量统计和限额与其他线路一样。
- **伪装网站**：REALITY 的伪装网站按服务器所在地区自动挑选，每 6 小时复查一次，不合格就自动换一个。开了连通性检测，还会从国内探测点核对候选站点。
- **访客**：每台设备或每位亲友一个，可以设流量上限和到期时间，用完自动停用，也可以每月自动清零。列表里显示每个访客最近一次有流量是多久以前。
- **分享**：订阅地址和单条链接，按对方的手机系统推荐 App。可以把别的服务器上的线路并进同一个订阅。
- **连通性检测**：定时从国内探测点测线路，分清是被墙还是服务器本身出了问题，有变化就发邮件。
- **线路图**：访客、线路、出口和互联网画在一张图上，拖一条线就能换出口。出口可以是另一台服务器的分享链接、WireGuard（比如 Cloudflare WARP，可直接粘贴配置文件），或本机另一张网卡。
- **分流**：按访客、线路、域名、IP、协议或来源排出有顺序的规则，送去直连、拦截或某个出口；访客可以有自己的出口，没被认领的流量走兜底出口。
- **攻击记录**：谁在扫端口、谁在猜密码，按类型和来源汇总，可以生成英文举报信。
- **应用**：Nginx、Docker 等常用软件，点一下安装。
- **Myntra 客户端**：设置里点一下生成连接码，粘贴到 Myntra 客户端，就能在客户端里管理这台服务器。
- 日间、夜间、午夜三套主题，外加和 Myntra 客户端一套的「Myntra 云天」，手机上也能用。

## 文档

- [部署器说明](docs/deployer.md)：部署器在服务器和你的电脑上改了什么、忘了密码怎么办、怎么卸载，
  以及[给脚本和 AI agent 用的命令行](docs/deployer.md#命令行给脚本和-ai-agent-用)
- [从 3x-ui 搬过来](docs/import-3xui.md)：一条命令把线路、访客、出口和规则搬过来，客户端不用重新导入
- [SPEC.md](SPEC.md)：功能范围
- [API.md](API.md)：面板的 HTTP 接口

## 从源码构建

需要 Go 1.27 和 Node 26：

```sh
scripts/build-deployer.sh
```

生成的部署器在 `dist/` 下，里面已经带着两种 CPU 的面板程序。详见[部署器说明](docs/deployer.md#构建)。

Naive 线路用的 Caddy 单独构建和发布，构建可复现，结果应与 `build/caddy-naive/SHA256SUMS` 一致：

```sh
build/caddy-naive/build.sh --check
```

## 反馈与联系

遇到问题或想要新功能，请在 [Issues](https://github.com/Link2theWorld/mintyx/issues) 提出；欢迎提 Pull Request。
其他事情可以发邮件到 [i@fand.dev](mailto:i@fand.dev)。

## 许可证

[GPLv3](LICENSE)。界面里的两款手写字体（Long Cang、Caveat）按 SIL Open Font License 1.1 随附，
许可证在 `web/src/assets/fonts/` 下。部署器另外下载的 Xray-core（MPL 2.0）和 caddy-naive
（Caddy 与 klzgrad/forwardproxy，均为 Apache-2.0）是独立程序，各自的许可证随其发布。

---

**本项目不支持在中华人民共和国境内（中国大陆）使用。**

# 本地部署器 mintyx-deploy

刚买了一台 VPS，不想碰命令行？

- **如果用 Myntra 客户端**：新版 Myntra（`client/`）已经内置了原生 SSH 部署、重新配对、组件升级和重置管理员密码界面——直接在 Myntra 里点「添加服务器 → 部署新服务器」即可，不用另外下载 `mintyx-deploy`。Myntra 会让服务器从 GitHub Releases 下载独立面板程序 `mintyx-linux-amd64` / `mintyx-linux-arm64` 并校验 SHA-256，装好后直接在内存里完成配对。
- **如果用其他客户端、脚本 / AI Agent，或者想在本地网页里独立部署**：在你自己的电脑上运行 `mintyx-deploy`，它会打开一个本地网页：
填入服务器的 IP、SSH 端口、用户名和密码（或粘贴私钥），选好客户端（默认 Myntra，也可选择其他客户端）和服务器所在地区，点“开始部署”。
几分钟后，选 Myntra 的话服务器和线路会自动配对到你电脑上的 Myntra；选其他客户端则会出现一条 VLESS + REALITY 线路的二维码和分享链接。

支持的服务器：使用 systemd 的 64 位 Linux（x86_64 或 arm64）。登录用户需要是 root，或者能用 sudo。

## 下载

在 [Releases 页面](https://github.com/Link2theWorld/mintyx/releases/latest) 按自己电脑的系统下载：

| 你的电脑 / 服务器 | 下载这个文件 | 怎么用 |
|---|---|---|
| Windows 10 / 11 | `mintyx-deploy-windows.exe` | 双击 |
| macOS（Apple 芯片和 Intel 都能用） | `mintyx-deploy-macos.zip` | 双击解压，再双击解压出来的 `mintyx-deploy` |
| Linux（x86_64） | `mintyx-deploy-linux.tar.gz` | 在终端里运行 `tar xzf mintyx-deploy-linux.tar.gz && ./mintyx-deploy` |
| Linux VPS（`x86_64` / `arm64` 独立面板程序） | `mintyx-linux-amd64` / `mintyx-linux-arm64` | 已内嵌 Web 面板前端，供手动部署或 Myntra 内置部署器下载并对照 `SHA256SUMS.txt` 校验 |

打开后先出现一个命令行窗口（macOS 上是“终端”），接着浏览器自动打开部署页面。
部署和使用面板期间别关这个窗口，关掉它部署器就退出了。

第一次打开时系统多半会拦一下，按下一节放行。

## 第一次打开被系统拦住

部署器没有购买微软和苹果的开发者签名，所以浏览器和系统会提示“不常下载”“无法验证开发者”。
按下面的步骤放行一次即可。想先确认文件没被改过，见本节最后的“核对文件”。

### 下载时浏览器拦截

- **Edge**：下载栏提示“通常不会下载”时，把鼠标移到这条下载上，点右边的“…”，选“保留”，
  再点“显示更多”，选“仍然保留”。
- **Chrome**：提示“不常被下载”或“可疑文件”时，在下载列表里点“保留”或“仍然下载”。
- **Safari**：一般不拦截，下载完会自动解压 zip。

### Windows

双击后出现蓝色的“Windows 已保护你的电脑”：

1. 点提示文字里的“更多信息”。
2. 点下面出现的“仍要运行”。

如果杀毒软件把文件删除或隔离了，先按“核对文件”确认它和发布页上的一致，再在杀毒软件里恢复它
（Windows 自带的是“Windows 安全中心 → 病毒和威胁防护 → 保护历史记录”，找到这条记录点“允许”）。

### macOS 15 及以后（Sequoia、Tahoe）

1. 双击 `mintyx-deploy`，提示“Apple 无法验证……”时点“完成”。
2. 打开“系统设置 → 隐私与安全性”，拉到最下面的“安全性”，那里会写着 `mintyx-deploy` 已被阻止，
   点旁边的“仍要打开”。
3. 在弹出的提示里再点“仍要打开”，输入开机密码或用触控 ID 确认。

### macOS 14 及更早

在访达里按住 Control 键点 `mintyx-deploy`（或者用右键点），选“打开”，在提示里再点“打开”。

### 会用终端的话

macOS 上一条命令就能放行，之后直接双击：

```sh
xattr -d com.apple.quarantine ~/Downloads/mintyx-deploy
```

（文件不在“下载”文件夹的话，把路径换成实际位置；也可以输入 `xattr -d com.apple.quarantine `
之后把文件拖进终端窗口。）

### 核对文件

每个版本的 Releases 页面都有 `SHA256SUMS.txt`，列出各个文件的 SHA-256。算出来的值和里面那一行一致，
文件就是发布时的原样：

| 系统 | 命令 |
|---|---|
| Windows（PowerShell） | `Get-FileHash .\mintyx-deploy-windows.exe` |
| macOS | `shasum -a 256 mintyx-deploy-macos.zip` |
| Linux | `sha256sum -c SHA256SUMS.txt --ignore-missing` |

## 它做什么

1. 通过 SSH 登录服务器。第一次连接时记住主机指纹；以后指纹变了会拒绝连接并提示
   （重装系统后属正常，可在页面上点“忘记旧指纹并重新连接”）。
2. 检查系统，上传面板程序，安装 Xray 和 Naive 线路用的 Caddy，注册并启动 `mintyx` 服务。
3. 通过 SSH 隧道调用面板自己的接口：创建管理员、填入服务器地址、新建一条 REALITY 线路和一个访客，
   取回分享链接。创建管理员要用面板的一次性设置密钥，部署器以 root 从 `/var/lib/mintyx/setup-key` 读出。
4. 如果服务器上启用了 ufw 或 firewalld，放行这条线路的 TCP 端口。
5. 如果填了域名（见下面的“用域名再建 Naive 和 Hysteria2 线路”），再建一条 Naive 线路和一条同域名的 Hysteria2 线路。
6. 如果部署前选了 **Myntra**（默认选中），继续在服务器上建受限 SSH 账户 `mintyx-link` 和 API 令牌，端到端验证受限隧道后再把配对包交给本机 Myntra，页面显示“已添加到本机 Myntra”；如果配对失败（比如本机还没装 Myntra），页面会提示原因并退回显示二维码和分享链接，同时提供“重试配对”。
7. 显示结果：Myntra 配对结果（或二维码与链接）、面板管理员密码（只在这时显示，部署器不保存）；选其他客户端时还会提示该装哪个 App。

面板只监听服务器的 `127.0.0.1:8088`，不对公网开放。要打开面板，点页面上的“打开面板”，
部署器会建一条只有本机能用的 SSH 隧道；关掉部署器，隧道就断开。

想在服务器上用反向代理、以自己的域名打开面板时，这个域名如果既不是面板设置里的公网地址，也不是订阅地址的主机名，
要给面板加 `-allowed-hosts <域名>`（多个用逗号隔开）。不加的话浏览器里能看到登录页，但登录和所有改动都会被拒绝。
代理终结 TLS 时还要加 `-trust-proxy`。部署器每次运行都会把 `/etc/systemd/system/mintyx.service` 改回原样，
所以不要直接改这个文件：运行 `sudo systemctl edit mintyx` 写一个覆盖，保存后运行 `sudo systemctl restart mintyx`。

```ini
[Service]
ExecStart=
ExecStart=/usr/local/bin/mintyx -data /var/lib/mintyx -listen 127.0.0.1:8088 -xray /usr/local/lib/mintyx/xray -trust-proxy -allowed-hosts panel.example.com
```

空的 `ExecStart=` 先清掉原来的命令，下一行是原来的命令加上新参数。原来的命令以 `systemctl cat mintyx` 里的
`ExecStart` 为准，上面是默认的那条；部署时用过 `-geo-dir` 的，会多一个 `-geo-dir` 参数。覆盖会一直生效，
以后部署器换了服务的启动参数，要照 `systemctl cat mintyx` 里新的那一行改覆盖。

如果服务器上已经装过并初始化过 Mintyx，部署器只会报告“已部署”，不会去动已有的账号和线路。
例外是这次运行时服务器上还没有面板数据库、面板一启动却已经有了管理员：这说明有人抢在部署器前面设置了面板，
而读得到设置密钥的只有 root。部署器这时报错 `panel_taken`，不把这台服务器当成已部署的交给你；
请先查清是谁、怎么拿到 root 的，最好重装系统后再部署。

勾了“从 3x-ui 搬过来”（命令行是 `-no-line`）时，第 3 步建好管理员、填好服务器地址就结束：
不建线路和访客，第 4、5 步也跳过，结果页上只有管理员密码和接下来要在服务器上运行的命令，见下面的“从 3x-ui 搬过来”。

### 用域名再建 Naive 和 Hysteria2 线路

客户端选 Myntra、连上的服务器还没部署过时，页面上多一个“域名（可选）”（命令行是 `-domain`，不限客户端）。
有一个已经解析到这台服务器的域名时填上，部署器在 REALITY 线路之后再通过面板接口建两条线路：

- 一条 Naive 线路，域名就是填的这个，证书选“自动申请”；
- 一条 Hysteria2 线路，域名和服务器地址都是填的这个，证书同样自动申请，和 Naive 线路共用一张。
  Myntra 按服务器地址把 Naive 节点的 UDP 交给同一台服务器的 Hysteria2 节点，所以服务器地址要和 Naive 的域名一样。

证书由面板自己向 Let's Encrypt 申请：先确认域名解析到了这台服务器，再用 80 端口完成验证，大约半分钟，到期前自动续签
（细节见 [API.md](../API.md) 的“自动申请证书”）。面板会在 ufw / firewalld 里放行 80/tcp 和两条线路的端口；
云服务商控制台里的安全组要自己放行 TCP 80、Naive 的 TCP 端口和 Hysteria2 的 UDP 端口，结果页上写着具体端口。
填域名即表示同意 Let's Encrypt 的订户协议。域名前面不能开 Cloudflare 一类的 CDN 代理，否则验证到不了这台服务器。

申请不到证书不算部署失败：部署照常完成，REALITY 线路和 Myntra 配对都不受影响，结果页写明原因
（域名没有解析记录、解析到了别处、80 端口被别的程序占着、Let's Encrypt 连不上 80 端口、申请太频繁等）。
处理好之后，到面板里用这个域名新建还没有的线路（申请不到证书时两条都没有），证书选“自动申请”即可。
部署中途失败后点“重试”时，已经建好的域名线路会保留，不会重复新建。

已经部署过的服务器不提供这个选项，部署器也不会去动它的线路；命令行对这样的服务器加 `-domain` 时，这一步报告 `skipped`。

“改用密钥登录”的建议只在服务器仍接受密码登录时出现：连接时部署器以 root 运行 `sshd -T` 查看实际配置。
查不出结果时，如果你是用密码连上来的，照样给出建议。

## 忘了面板密码

部署器只在部署完成时显示一次管理员密码。丢了的话，用部署器重新连接服务器，点“部署”（已部署的服务器只会报告“已部署”），
再点“重置管理员密码”。新密码像首次部署时一样显示在页面上，直到你点“我已保存”。
旧密码立即失效，已登录的浏览器会被退出；线路、访客和流量记录都不受影响。

会用命令行的话，也可以在服务器上直接运行：

```sh
sudo mintyx reset-password -data /var/lib/mintyx
```

它会打印用户名和新密码，并在操作记录里留下一条“在服务器上重置密码”。
开了两步验证、手机又丢了的话，加上 `-disable-totp`，会同时关闭两步验证，登录后可以在设置页重新开启。

## 重新配对到 Myntra

Myntra 里的服务器显示“需要重新配对”时，用部署器连上这台服务器，客户端选 Myntra，勾上“只重新配对”，点“开始部署”。
服务器已经部署过，部署器只会报告“已部署”，不动账号和线路；接着只把它重新配对到本机 Myntra，和命令行的 `myntra -no-client` 一样：
照常建受限 SSH 通道和令牌、验证隧道后交给 Myntra，但不复用也不新建访客，Myntra 也不导入线路。
页面最后显示“已重新配对到本机 Myntra”。配对失败时点“重试配对”，也还是只重新配对。

服务器地址和 SSH 端口要和上次配对时填得一样：Myntra 按这两项认出是同一台服务器，写法不同（比如上次用 IP、这次用域名）
就会当成另一台再添加一台。认出是同一台时，新版 Myntra 保留服务器原来的名称；较早的 Myntra 会把名称改成服务器地址。

“只重新配对”只在连上的服务器已经部署过、客户端选了 Myntra 时出现：部署器连接时通过 SSH 隧道问一下面板是否已经有了管理员。
面板服务没在运行时问不到，这个选项也就不出现；这时先选“其他客户端”点一次“开始部署”：已部署的服务器照样不改账号和线路，
部署器会把面板服务启动起来。然后断开、重新连接即可。

不勾的话和以前一样：复用名为 `Myntra` 的访客，没有就新建一个，把它的链接导入 Myntra。

## 从 3x-ui 搬过来

服务器上正跑着 3x-ui、想把线路和访客原样搬到 Mintyx 的话，部署时不要让部署器建第一条线路：
网页上在选地区那里勾上“从 3x-ui 搬过来”，命令行加 `-no-line`。部署器装好面板、建好管理员就结束，
管理员密码照常显示，但不建线路和访客，也不动防火墙，3x-ui 照常运行。之后在服务器上先看会搬成什么样，这一步不写入：

```sh
sudo mintyx import-3xui -db /etc/x-ui/x-ui.db -data /var/lib/mintyx
```

没问题再写进面板、换成 Mintyx。导入失败时 `&&` 后面的不会运行，3x-ui 不会被停掉：

```sh
sudo mintyx import-3xui -db /etc/x-ui/x-ui.db -data /var/lib/mintyx -apply && sudo systemctl stop x-ui && sudo systemctl restart mintyx
```

3x-ui 的分流规则用了自己的 geo 文件的话，部署时再加 `-geo-dir`（只有命令行有）。
每一步的细节、能搬和搬不过来的东西见[从 3x-ui 搬过来](import-3xui.md)。

## 它在服务器上改了什么

| 位置 | 内容 |
|---|---|
| `/usr/local/bin/mintyx` | 面板程序 |
| `/usr/local/lib/mintyx/xray` | Xray，固定版本的 Xray-core 加两个补丁：上游后来的安全修复，和 Mintyx 自己的（[build/xray](../build/xray/README.md)），来自 Mintyx 自己的 `xray-v*` 发布，下载后校验部署器里固定的 SHA-256。已经装着的只要不是这一份（包括同一版本号的官方 Xray）就会换掉，并重启面板服务 |
| `/usr/local/lib/mintyx/geoip.dat`、`geosite.dat` | 来自 XTLS/Xray-core 官方发布的同一版本，下载后校验 SHA-256。目录里已有的不会被覆盖，升级 Xray 也一样；只有加 `-update-geo` 时才换成官方包里的 |
| `/usr/local/lib/mintyx/caddy-naive` | Naive 线路用的 Caddy，来自 Mintyx 自己的 `caddy-naive-v*` 发布，下载后校验部署器里固定的 SHA-256。下载不到时部署照常完成，只是暂时建不了 Naive 线路，重新部署一次即可补上 |
| `/var/lib/mintyx/` | 面板数据（权限 0700） |
| `/var/lib/mintyx/setup-key` | 面板还没有管理员时的一次性设置密钥（权限 0600），设置完成后面板自己删掉 |
| `/etc/systemd/system/mintyx.service` | 开机自启的服务 |
| ufw / firewalld | 仅在已启用时，放行线路的端口（Hysteria2 放 UDP，其余放 TCP）；之后在面板里新建、改端口、删除线路时，面板自己放行或撤掉它加的规则；填了域名时面板还放行 80/tcp 用来申请证书，最后一条自动申请证书的线路删掉时撤掉；从不放行面板端口 |
| `/var/lib/mintyx/certs/` | 仅在填了域名时：面板为它申请的证书和私钥（私钥权限 0600），以及面板的 Let's Encrypt 账户密钥 |
| 缺少时安装的软件包 | `curl`、`unzip`（只有在服务器上没有可用的下载或解压工具时） |

选择“一键改用密钥登录”时还会：

| 位置 | 内容 |
|---|---|
| 登录用户的 `~/.ssh/authorized_keys` | 追加一行新公钥 |
| `/etc/ssh/sshd_config.d/00-mintyx-keylogin.conf` | 关闭密码登录 |

顺序是：生成密钥 → 加到服务器 → **先确认密钥能登录** → 关闭密码登录 → `sshd -t` 校验、
`sshd -T` 确认生效、重载 sshd → **再确认一次密钥能登录**。第二次确认失败会自动删除该配置并重载，
密码登录照常可用。如果服务器上别的配置文件仍然保持着密码登录，部署器会如实告知，不会改动不属于它的文件。

配对到本机 Myntra 时还会：

| 位置 | 内容 |
|---|---|
| 系统账户 `mintyx-link` | 无密码、nologin shell，主目录 `/var/lib/mintyx-link/`（权限 0700） |
| `/var/lib/mintyx-link/.ssh/authorized_keys` | 每台配对的 Myntra 追加一行受限公钥（权限 0600），格式 `restrict,port-forwarding,permitopen="<面板监听地址>" ssh-ed25519 … myntra <名称> <日期>` |
| `/run/mintyx-link.lock` | 增删上面这些公钥的脚本轮流持有的锁（`flock`），免得两台电脑同时配对时，一边删旧公钥的改写冲掉另一边刚加的公钥；重启后自动消失 |
| `/etc/ssh/sshd_config.d/05-mintyx-link.conf` | `/etc/ssh/sshd_config` 包含 `sshd_config.d` 时写入，用 `Match User mintyx-link` 把这个账户固定为 `AllowTcpForwarding local`：全局关了转发时为它打开本地转发，全局默认 `yes` 时把它收窄成只能本地转发（`permitopen` 只限制 `-L`，管不了 `-R` 在服务器上开监听）。写入前校验 `sshd -t` 且确认不影响其他账户，从不改动其他账户的 SSH 设置；没有 `sshd_config.d` 时，只要转发本来就开着，就不动 sshd |
| 面板数据库 | 新建一个名为 `Myntra`（重名依次为 `Myntra 2`、`Myntra 3`…）的读写 API 令牌；复用名为 `Myntra`（或 `-client-name`）的访客，没有则新建（可用全部线路）。命令行加了 `-no-client`、网页上勾了“只重新配对”时只建令牌，不复用也不新建访客 |

### 配对到本机 Myntra 的安全设计与撤销

一键部署出来的面板只监听服务器的回环地址（默认 `127.0.0.1:8088`，配对时会从 `mintyx.service` 实际启动参数读取），不对公网开放，Xray 也会拦截来自访客的本机访问。Myntra 通过 `mintyx-link` 建立一条**受限 SSH 隧道**来管理面板：

- **最小权限**：`mintyx-link` 没有密码、shell 为 `nologin`，公钥带 `restrict,port-forwarding,permitopen="<面板监听地址>"`，sshd 里再把这个账户固定为 `AllowTcpForwarding local`。这把密钥只能向面板监听地址建立 TCP 转发，不能开终端、不能执行命令、不能转发到其他端口或地址，也不能在服务器上开远程监听。部署器不会复用主目录不是 `/var/lib/mintyx-link` 的同名账户，也不会顺着符号链接写文件。
- **交接前自检**：交给 Myntra 之前，部署器会从本机以 `mintyx-link` 和新私钥连接服务器（固定校验本次会话确认过的主机公钥），通过 `direct-tcpip` 隧道携带新令牌调用 `GET /api/status` 确认通畅，并确认命令执行被拒绝；验证失败、Myntra 没收件或拒收时，会删掉刚写入的公钥行并撤销刚建的令牌（`mintyx token revoke`），失败的尝试不会留下能用的凭据，也不会占满 50 个令牌名额。
- **重新配对时收回旧凭据**：同一台电脑再次把同一台服务器配对到同一版 Myntra（SSH 地址加端口相同，主机指纹也没变），并且 Myntra 已经收下新凭据之后，部署器会撤销这台电脑上一次配对留下的令牌（按令牌的 SHA-256 指认，`mintyx token revoke -sha256`，面板数据库重建过也不会撤到别人的令牌），并删掉那次写入的公钥（按公钥本身认，那一行的选项或注释被人改过也照删）。别的电脑的配对、配到另一版 Myntra 的配对都不会被碰到；新的配对失败时什么都不动。面板程序太旧、不能按 SHA-256 撤销时只删公钥，令牌留着，结果里会说明。同一台电脑上同一台服务器同时只能有一次配对，第二次会立即返回 `pairing_in_progress`，不碰服务器：两次交接若同时进行，读到回执的先后未必是 Myntra 收下的先后，可能撤掉 Myntra 正在用的那一套。
- **如何撤销某台电脑的 Myntra 访问权限**：
  1. 在服务器上编辑 `/var/lib/mintyx-link/.ssh/authorized_keys`，删掉对应那台电脑的一行（每行末尾带有 `myntra <名称> <日期>` 便于区分）。
  2. 打开面板的“设置 → API 令牌”，撤销对应的 `Myntra` 令牌。

面板自己开了 HTTPS（`-tls-cert`）时不能走这条隧道配对（隧道里是明文 HTTP），会返回 `panel_tls`；这种面板本来就在公网上，在 Myntra 里用地址加 API 令牌手动添加即可。

### 配对交接约定（v1）

部署器与本机 Myntra 通过「配对收件箱」交接，不在 URL 里传递任何秘密：

- **收件箱目录**：Myntra Concord 版在 Windows 为 `%LOCALAPPDATA%\Myntra Concord\pairing\`，macOS 为 `~/Library/Application Support/Myntra Concord/pairing/`；标准版把其中的 `Myntra Concord` 换成 `Myntra`。仅当前用户可读写，macOS 目录 0700、文件 0600；Linux 暂不支持，返回 `myntra_unsupported_os`。
- **请求文件**：`<id>.json`（`id` 为 32 位小写十六进制随机数），先写成 `<id>.json.tmp` 再原子改名。内容为 v1 UTF-8 JSON，包含 `version`、`id`、`createdAt`、`name`、`ssh`（`host`、`port`、`user`、本次核验过的主机公钥 `hostKey`、新生成的未加密 OpenSSH ed25519 `privateKey`）、`panel`（`address`、`token`）与 `links`（可为空数组）。`links` 为空时（比如面板里还没有线路，或者命令行加了 `-no-client`、网页上勾了“只重新配对”），Myntra 只保存配对，不导入订阅。
- **唤起**：写完后打开无参数的 `myntra-concord://pair`（Concord 版）或 `myntra://pair`（标准版）。先试 Concord 版：Windows 先查注册表 `HKCU`/`HKCR` 下有没有对应的 URL 处理器，macOS 用 `open` 打开，打不开说明没装。没装就删掉请求文件和为它新建的目录，再交给标准版。两版都装了时只交给 Concord 版，Concord 版要 3.1.0 或更新才收配对。两版都没装时返回 `myntra_not_installed`。
- **结果与清理**：Myntra 读入并立即删除 `<id>.json`，将私钥和令牌存入系统凭据库（Windows 凭据管理器 / macOS 钥匙串），随后原子写入不含任何秘密的 `<id>.result.json`（成功含 `serverId`、`importedLinks`，失败含 `error.code` 与 `error.message`）。部署器最多等待 90 秒：读到结果后立即删除结果文件；超时则删除残留的请求文件并返回 `myntra_not_responding`。部署器的 JSON 输出和日志里绝不出现私钥或令牌。

卸载：`systemctl disable --now mintyx`，然后删除上面表格里的文件和目录（如有配对过 Myntra，另删 `mintyx-link` 用户、`/var/lib/mintyx-link` 和 `/etc/ssh/sshd_config.d/05-mintyx-link.conf`）。

## 它在你的电脑上存了什么

| 位置 | 内容 |
|---|---|
| 用户配置目录下的 `mintyx/known_hosts.json` | 连接过的服务器的主机指纹（macOS 在 `~/Library/Application Support`，Windows 在 `%AppData%`，Linux 在 `~/.config`） |
| `mintyx/myntra_pairings.json`（Windows 在 `%LOCALAPPDATA%`，不随漫游配置文件到别的电脑；macOS 在 `~/Library/Application Support`） | 每台服务器最近一次从这台电脑配对到 Myntra 的记录：主机指纹、令牌名称和令牌的 SHA-256、写入的公钥，供下次重新配对时收回旧凭据；Concord 版和标准版分开记，配到一版不会收回另一版在用的凭据；不含私钥和令牌 |
| 同一目录下的 `mintyx/myntra_pairing-<编号>.lock` | 每台服务器一个，配对期间锁住，让同一台服务器同时只有一次配对；程序退出时系统自动放开 |
| `~/.ssh/mintyx_<服务器地址>_ed25519` 和 `.pub` | 只有在改用密钥登录时才生成；已有同名文件时换一个名字，从不覆盖 |
| Myntra 配对收件箱临时文件 | Windows 在 `%LOCALAPPDATA%\Myntra Concord\pairing\` 或 `%LOCALAPPDATA%\Myntra\pairing\`，macOS 在 `~/Library/Application Support/Myntra Concord/pairing/` 或 `~/Library/Application Support/Myntra/pairing/`；仅在配对交接期间短暂存在，读完或超时后立即删除 |

SSH 密码、私钥、面板管理员密码只存在于程序运行期间的内存里，不写入硬盘，也不写入日志。

本地网页只监听 `127.0.0.1` 上的随机端口，每次启动生成一个随机密钥（在地址的 `#` 之后），
没有这个密钥或来自其他站点的请求一律拒绝。页面不加载任何外部资源，用到的两款手写字体也由部署器自己提供，
部署器本身不访问任何第三方；页面上的教程链接只是普通链接，点了才会由浏览器打开。

## 使用

```sh
mintyx-deploy                 # 启动并打开浏览器
mintyx-deploy -no-browser     # 只打印地址，自己复制到浏览器
mintyx-deploy -panel-binary ./mintyx-linux-amd64   # 改用指定的面板程序
mintyx-deploy -release-tag v2.0.0                  # 不带内嵌面板时，让服务器从该 Release 下载 mintyx-linux-<arch> 并校验 SHA-256
```

不想开网页的话，同样的事也能用命令做，见下一节。

## 命令行（给脚本和 AI agent 用）

部署器的每一步都有对应的命令，适合写进脚本，或者交给 Claude Code 这类 AI agent 去部署。
命令不打开浏览器，也不会停下来等人回答；密码只从环境变量或标准输入读，不写在命令行参数里，
免得被同一台电脑上的其他用户从进程列表里看到。

```sh
export MINTYX_SSH_PASSWORD='服务商给的密码'
mintyx-deploy check  -host 203.0.113.7 -json                        # 只检查，不改动服务器
mintyx-deploy deploy -host 203.0.113.7 -region jp -myntra -json     # 部署并配对到本机 Myntra
mintyx-deploy myntra -host 203.0.113.7 -name 东京 -json             # 把已部署的服务器配对到本机 Myntra
mintyx-deploy myntra -host 203.0.113.7 -name 东京 -no-client -json  # 重新配对，地址和名称照旧，不碰访客、不导入链接
```

| 命令 | 做什么 |
|---|---|
| `check` | 登录，确认能以 root 身份操作，报告系统、CPU、是否用 systemd、sshd 是否接受密码登录。不改动服务器 |
| `deploy` | 和页面上的“开始部署”一样。可以重复运行，已经初始化的面板只报告“已部署”，不动账号和线路；加 `-myntra` 在部署完成后直接配对到本机 Myntra |
| `myntra` | 把一台已部署好的服务器配对到本机 Myntra（建受限账户 `mintyx-link`、创建令牌与访客、端到端验证隧道后通过本地收件箱交接，不需要面板管理员密码）；加 `-no-client` 时只配对，不碰访客 |
| `reset-password` | 给面板管理员换一个新密码并打印出来 |
| `tunnel` | 在本机 `127.0.0.1` 上开一个通到面板的端口，打印地址，一直运行到按 Ctrl+C 或收到退出信号 |
| `forget-host` | 忘掉记住的主机指纹，服务器重装之后用 |
| `version` | 版本号，以及能部署到哪几种 CPU |
| `help` | 列出全部命令；`mintyx-deploy <命令> -h` 看某个命令的参数 |

登录用的参数（除 `forget-host` 和 `version` 外每个命令都有）：

| 参数或环境变量 | 含义 |
|---|---|
| `-host` | 服务器的 IP 或域名，必填 |
| `-port` | SSH 端口，默认 22 |
| `-user` | SSH 用户，默认 root。不是 root 的话要能 sudo，sudo 要密码时也用 SSH 密码 |
| `MINTYX_SSH_PASSWORD` | SSH 密码 |
| `-password-stdin` | 改从标准输入的第一行读 SSH 密码 |
| `-key 文件` | 用私钥登录；私钥有口令的话放在 `MINTYX_SSH_PASSPHRASE` |
| `-known-hosts 文件` | 主机指纹存在哪个文件，默认和页面用同一个 |

`deploy` 还有 `-region`（`jp`、`kr`、`hk`、`tw`、`sg`、`us`、`eu`、`other`，不确定就不填）、
`-client-name`（第一个访客的名字，默认 `Device 1`）、`-admin-user`（管理员账号名，默认 `admin`）、
`-panel-binary`、`-release-tag`（配合可选的 `-release-sha256`、`-release-base`，供不含内嵌面板的编译产物让服务器直接从指定 Release 下载 `mintyx-linux-<arch>` 并校验 SHA-256）、`-timeout`（默认 20 分钟），以及：

- `-geo-dir 目录`：服务器上放着自己的 `geoip.dat`、`geosite.dat` 的绝对路径。面板以 `-geo-dir` 启动，
  Xray 从这里读 geo 文件（`XRAY_LOCATION_ASSET`），部署器从不写这个目录。服务单元每次部署都会重写，
  所以以后重新部署时也要带上它，否则会改回读 Xray 旁边的文件。
- `-update-geo`：把 `/usr/local/lib/mintyx/` 里的 geo 文件换成官方包里的。
- `-no-line`：建好管理员就结束，不建线路和访客，也不动防火墙，`-region` 和 `-client-name` 用不上。
  给要从 3x-ui 搬过来的服务器用，见上面的“从 3x-ui 搬过来”。也可以写成 `--no-line`。
- `-myntra`：部署完成后立即把这台服务器配对到本机 Myntra（默认复用或新建名为 `Myntra` 的访客；如果服务器已经部署过，也会直接完成配对而不改动已有账号和线路）。
- `-name 名称`：配合 `-myntra` 使用，在 Myntra 里显示的服务器名称（默认用 `-host`）。
- `-domain 域名`：已经解析到服务器的域名，再建一条 Naive 线路和一条同域名的 Hysteria2 线路，
  见上面的“用域名再建 Naive 和 Hysteria2 线路”。给了它即表示同意 Let's Encrypt 的订户协议。不能和 `-no-line` 一起用。

`myntra` 命令支持登录参数以及：

- `-client-name 名称`：复用或新建哪位访客的分享链接（默认 `Myntra`）。
- `-no-client`：只配对。照常建 SSH 通道（`mintyx-link`）和面板令牌、验证隧道后交给 Myntra，但不复用也不新建访客，也不导入链接，`-client-name` 用不上。
  网页上的“只重新配对”做的是同一件事，见上面的“重新配对到 Myntra”。
  给节点本来就从别的订阅来的服务器用：用它重新配对，面板的访客列表和 Myntra 的订阅列表都不变。
  不带 `-name` 时，部署器把 `-host` 的值当作名称交给 Myntra；新版 Myntra 认出是已有的服务器时保留它原来的名称，
  较早的 Myntra 则会把名称改成 `-host` 的值，这时重新配对要带上原来的 `-name`。带了 `-name` 就换成这个名称。
  `-host`、`-port` 也要和上次配对时写得一样：Myntra 按 SSH 地址和端口认出是同一台服务器，写法不同（比如上次用 IP、这次用域名）就会当成另一台再添加一台，
  原来那一台不会更新，部署器这次也收不回上次配对留下的令牌和公钥。也可以写成 `--no-client`。
- `-name 名称`：在 Myntra 里显示的服务器名称（默认用 `-host`）。
- `-timeout 时长`：超时时间（默认 3 分钟）。

可以同时对几台服务器运行，它们共用同一个指纹文件也不会互相丢记录。

### 输出

加上 `-json`，每个命令都只在标准输出打印一行 JSON。进度写到标准错误，里面不会出现任何密码。
`ok` 表示是否成功；失败时 `error` 里有 `code` 和 `message`，多数还有一句 `hint`，说下一步该做什么。
退出码：0 是成功，1 是执行失败，2 是命令行写错了。

`deploy` 成功时的输出（实际在一行里，这里折开并省略了一部分）：

```json
{"ok":true,
 "server":{"host":"203.0.113.7","port":22,"user":"root","fingerprint":"SHA256:…","firstSeen":true,"root":true},
 "steps":[{"id":"inspect","status":"done","detail":"linux/amd64"}, …],
 "alreadyDeployed":false,"arch":"amd64","adminUser":"admin","adminPassword":"…",
 "link":"vless://…","lineName":"…","port":443,"firewall":"ufw"}
```

加了 `-no-line` 时，`line` 和 `firewall` 两步的 `status` 是 `skipped`，没有 `link`、`lineName`、`port`、`firewall`，
多一个 `"lineSkipped":true`；`ok` 照样是 `true`，退出码 0。

加了 `-domain` 时，`steps` 在 `firewall` 之后多一个 `domain` 步骤，输出里多一个 `domain` 对象：

```json
"domain":{"ok":true,"name":"naive.example.com","naivePort":8443,"hysteria2Port":443}
```

申请不到证书时 `domain.ok` 为 `false`，`domain.error` 的 `code` 是 `certificate`，`field` 说明原因
（`no_address`、`elsewhere`、`port80_busy`、`unreachable`、`wrong_answer`、`rate_limited`、`ca_unreachable`、`ca_refused`），
多数还有 `hint`；整个输出的 `ok` 照样是 `true`，退出码 0。

`myntra -json` 成功时的输出（一行 JSON，**绝不含私钥或 API 令牌**）：

```json
{"ok":true,
 "server":{"host":"203.0.113.7","port":22,"user":"root","fingerprint":"SHA256:…","firstSeen":false,"root":true},
 "name":"东京","serverId":"…","importedLinks":1,"panelAddress":"127.0.0.1:8088",
 "tokenName":"Myntra","visitorName":"Myntra"}
```

`myntra` 加了 `-no-client` 时，没有 `visitorName`，`importedLinks` 为 0，多一个 `"visitorSkipped":true`。

`deploy -myntra -json` 会在原本的输出里多一个 `myntra` 对象（字段同上，同样绝不含私钥或令牌）和 `steps` 末尾的 `myntra` 步骤；如果部署成功但配对失败，`ok` 为 `false`，`adminPassword` 和 `link` 仍会完整输出，不会丢失。

这台电脑上记着同一台服务器的上一次配对（SSH 地址加端口相同，主机指纹也没变）时，`myntra -json` 的输出和 `deploy -myntra -json` 的 `myntra` 对象里还有一个 `previous`，说明上一次配对留下的令牌和公钥收回了没有：

```json
"previous":{"tokenName":"Myntra","tokenRevoked":true,"keyRemoved":true}
```

| 字段 | 意思 |
|---|---|
| `tokenName` | 上一次配对的令牌名称 |
| `tokenRevoked` | 上一次的令牌已撤销，或者本来就不在了。为 `false` 时它仍然能用，要在面板“设置 → API 令牌”里手动撤销 |
| `keyRemoved` | 上一次写入的公钥已从 `/var/lib/mintyx-link/.ssh/authorized_keys` 删掉，或者本来就不在了。为 `false` 时要手动删掉那一行 |
| `problem` | 有东西没收回时的原因，比如面板程序太旧、不能按 SHA-256 撤销令牌；都收回了就没有这个字段 |

`ok` 为 `true` 时也可能有没收回的旧令牌或公钥，脚本要看这两个布尔值。

`code` 和页面用的一样：

| code | 意思 |
|---|---|
| `usage` | 参数不对，`field` 指出是哪个参数或环境变量 |
| `unreachable` | 连不上：地址或端口不对，或者服务器没开 |
| `auth` | 用户名、密码或私钥不对 |
| `host_key_changed` | 主机指纹变了，`known` 和 `presented` 是记住的和这次收到的。确认服务器重装过，再运行 `forget-host` |
| `needs_root` | 这个用户不是 root，也不能 sudo |
| `passphrase_required`、`passphrase_wrong`、`bad_key` | 私钥的问题 |
| `unsupported` | 服务器不是使用 systemd 的 64 位 Linux |
| `no_payload` | 这个部署器里没有服务器那种 CPU 的面板程序 |
| `no_cover_site` | 服务器连不上任何可用的伪装网站 |
| `panel_not_answering` | 面板服务启动了但没有响应，`message` 里附了服务日志的最后几行 |
| `panel_taken` | 面板刚装好就被别人设置了管理员（这次运行前服务器上没有面板数据库）。能做到的人有服务器的 root 权限，先查清原因，最好重装系统再部署 |
| `upload_corrupt` | 上传的文件在路上损坏了，重试即可 |
| `panel` | 面板的接口返回了错误 |
| `not_deployed` | 服务器上没装面板或尚未初始化（`reset-password`、`myntra`） |
| `panel_too_old` | 服务器上的面板版本较旧，缺少 `mintyx token create`；先运行一次 `deploy` 更新面板程序即可 |
| `too_many_tokens` | 面板已有 50 个 API 令牌，请先在面板设置里撤销不用的令牌 |
| `panel_tls` | 面板自己开了 HTTPS（`-tls-cert`），SSH 隧道里走的是明文 HTTP，不能这样配对；在 Myntra 里用面板公网地址和 API 令牌手动添加 |
| `myntra_not_installed` | 本机没有注册 `myntra-concord://` 或 `myntra://` 协议处理器（未安装 Myntra） |
| `myntra_not_responding` | 90 秒内未收到 Myntra 写入的配对结果，已清理请求文件 |
| `myntra_unsupported_os` | 本机系统不支持 Myntra 桌面配对（仅支持 Windows 和 macOS，Linux 请使用分享链接或订阅） |
| `myntra_rejected` | Myntra 读入配对包后返回失败，`message` 里带有 Myntra 报的错误码和说明 |
| `pairing_in_progress` | 这台电脑上已经有一次配对在处理同一台服务器（另一个 `mintyx-deploy` 或本地网页），这次没有碰服务器；等那一次结束（最多等 Myntra 90 秒）再试 |
| `sshd_forwarding_disabled` | 服务器 sshd 关闭了 TCP 转发，且无法通过 `sshd_config.d` 的 `Match User mintyx-link` 安全放行（未改动其他账户配置） |
| `link_verify_failed` | 端到端验证 `mintyx-link` 受限隧道失败（登录、面板接口或拒绝执行命令未通过），未交给 Myntra |
| `timeout`、`canceled` | 超时，或者被 Ctrl+C 打断 |
| `disconnected` | `tunnel` 的 SSH 连接断了 |
| `error` | 其他错误 |

### 管理员密码

管理员密码只在 `deploy` 的输出里出现这一次，部署器不保存，由调用的人或程序自己存好。
部署在设好密码之后才失败的话（比如找不到伪装网站），输出里照样带着 `adminPassword`：
把它放进 `MINTYX_ADMIN_PASSWORD` 再运行一次 `deploy`，就会接着做完（第一次加了 `-no-line` 的，这次也要加，否则会接着建线路）。
对已经部署好的服务器，带上 `MINTYX_ADMIN_PASSWORD` 运行 `deploy` 也能再拿到分享链接：
不加 `-client-name` 时给的是面板里第一个访客的链接，不会新建访客；面板里改过的服务器地址和订阅地址也保持不变。
管理员不叫 `admin` 的话，加上 `-admin-user`。
密码丢了就运行 `reset-password`，它会打印管理员的名字和新密码，再用新密码照上面的办法取链接。

### 打开面板

```sh
mintyx-deploy tunnel -host 203.0.113.7 -json
```

第一行输出里的 `url` 就是面板地址，只有本机能访问。命令会一直运行，结束它隧道就断开；
SSH 连接断掉时，它再打印一行 `code` 为 `disconnected` 的 JSON，以 1 退出。

### 交给 AI agent

> 注意：ChatGPT、Gemini、Claude 的**网页聊天窗口**不能在你的电脑上运行命令；请使用能在本地终端执行命令的 CLI agent，例如 **Claude Code**、**Codex CLI** 或 **Gemini CLI**。

把部署器放进 agent 能运行的目录，先在终端里设置 `MINTYX_SSH_PASSWORD`，然后一句话交给它即可：

> 用 `mintyx-deploy` 把 203.0.113.7 部署好并配对到我电脑上的 Myntra，SSH 密码在 MINTYX_SSH_PASSWORD 里。

如果不需要配对 Myntra、只要分享链接和管理员密码，也可以说：

> 用 `mintyx-deploy` 把 Mintyx 部署到 203.0.113.7，SSH 密码在环境变量 MINTYX_SSH_PASSWORD 里。
> 先运行 `mintyx-deploy check -host 203.0.113.7 -json`，没问题再运行 `deploy`。
> 把输出里的 `link` 和 `adminPassword` 告诉我。

agent 读 `mintyx-deploy help` 就能知道全部命令和参数。

## 构建

需要 Go 和 Node 26。

```sh
scripts/build-deployer.sh
```

脚本依次构建网页前端、交叉编译两种架构的面板（纯 Go，`CGO_ENABLED=0`），把 `mintyx-linux-amd64` 和 `mintyx-linux-arm64` 放进 `dist/`，同时内嵌打包进部署器，
在 `dist/` 下生成 macOS（arm64、amd64）、Windows（amd64）、Linux（amd64）四个版本的部署器。
`dist/` 和内嵌用的临时面板文件都不提交到仓库。

直接 `go build ./cmd/mintyx-deploy` 也能编译：得到的轻量程序里没有内嵌面板文件（内嵌版本在有内嵌面板时始终作为默认），
此时可以用 `-panel-binary` 指定本地 Linux 面板文件，或者用 `-release-tag <标签>`（可再加 `-release-sha256 <SHA256>` 固定摘要，不加则校验同 Release 的 `SHA256SUMS.txt`）让服务器直接下载安装。

在 Mac 上接着运行 `scripts/package-release.sh`，会在 `dist/release/` 下生成发布用的五个文件和
`SHA256SUMS.txt`：Windows 的 `mintyx-deploy-windows.exe`、把两种 CPU 合成一个程序的 `mintyx-deploy-macos.zip`（要用 Xcode 命令行工具里的 `lipo`）、
Linux 的 `mintyx-deploy-linux.tar.gz`，以及两个独立服务端程序 `mintyx-linux-amd64` 和 `mintyx-linux-arm64`。

## 发布

仓库支持三种并存的发布方案：

1. **统一同版本号发布（`v2.0.0+` 标签，`.github/workflows/unified-release.yml`）**：
   推送 `v2.*`（`v[2-9]*`）标签时，工作流先构建服务端面板与部署器，取出 `mintyx-linux-amd64` 和 `mintyx-linux-arm64` 的精确 SHA-256，通过 `--dart-define` 注入 `client/` 客户端打包，在 `Link2theWorld/mintyx` 发布包含服务端、部署器与签名客户端安装包的统一 Release。
2. **独立服务端与部署器发布（`mintyx-v*` / `server-v*` / `v0.*` / `v1.*` 标签或手动触发，`.github/workflows/build.yml`）**：
   跑 Go 与 `web/` 测试，在 macOS 机器上构建并打包 `mintyx-linux-{amd64,arm64}`、`mintyx-deploy-*` 与 `SHA256SUMS.txt`，建一个独立服务端 Release（说明文字取自 `.github/release-notes.md`）。
3. **独立客户端发布与同步（`client-v*` 标签 / 手动触发，`.github/workflows/client.yml` + `sync-client.yml`）**：
   单独构建发布 `client/` 客户端。`client/` 以 `Link2theWorld/Myntra` 的 `main` 为准，`sync-client.yml` 每小时用 `scripts/import-client.sh` 同步一次，直接改 `client/` 的 PR 会被拦下。

```sh
git tag v2.0.0 && git push origin v2.0.0               # 统一发布服务端 + 部署器 + Myntra 客户端
git tag mintyx-v0.11.0 && git push origin mintyx-v0.11.0   # 仅发布独立服务端 + 部署器
git tag client-v2.0.1 && git push origin client-v2.0.1     # 仅发布独立客户端
```

Xray 和 Naive 线路用的 Caddy 单独发布。`build/xray/build.sh` 和 `build/caddy-naive/build.sh` 从固定版本的源码
可复现地构建它们，结果必须和同目录的 `SHA256SUMS` 一致，部署器（`internal/deploy/scripts.go`、`caddy.go`）固定的
也是这些摘要。改动这些文件的 PR 会由 `.github/workflows/xray.yml` 和 `caddy-naive.yml` 重新构建并核对。合并后推
与 `XrayTag`、`CaddyNaiveTag` 同名的 tag，工作流就会各建一个单独的 Release（不标为 latest，不影响部署器的下载链接）：

```sh
git tag xray-v26.11.9-3 && git push origin xray-v26.11.9-3
git tag caddy-naive-v2.11.7-3 && git push origin caddy-naive-v2.11.7-3
```

**先发布这两个，再发布部署器**：Xray 的 Release 出现之前，新的部署器装不了服务器（报下载失败，不改动已有的）；
Caddy 的出现之前只是暂时没有 Naive 线路，重新部署一次即可。Myntra 里的部署器固定同样的标签和摘要，也要
一起改；`internal/deploy/scripts.go` 里装 Xray、装 Caddy 和启动服务那几段脚本改了，那边也要照着改。

不连真服务器也能看部署器的每一步界面：下面的命令在本机起一台假的服务器和部署器页面，
按它打印的地址打开页面，再用它打印的 IP、端口、用户名和密码连接。

```sh
MINTYX_DEPLOY_DEMO=1 go test -v -run TestDemo -timeout 0 ./internal/deploy/localui
```

页面的外观跟面板一致（Flover Diary），配色抄自 `web/src/theme/themes.ts`，改面板配色时一起改；
手写字体就是面板那两个子集文件，加了部署器页面的文字后要重新运行 `node web/scripts/subset-fonts.mjs`。

升级 Xray 版本：按 [build/xray/README.md](../build/xray/README.md) 换源码、重新构建，再改 `internal/deploy/scripts.go`
里的 `XrayVersion`、`XrayTag`、两个程序的 SHA-256，以及取 geo 文件的官方压缩包的 SHA-256。

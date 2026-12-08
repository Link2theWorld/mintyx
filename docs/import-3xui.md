# 从 3x-ui 搬过来

`mintyx import-3xui` 读 3x-ui 的数据库，把入站、客户端、出站和路由规则变成 Mintyx 的线路、访客、出口和分流规则。
UUID、Hysteria2 密码、REALITY 密钥和短 ID 都原样搬过来；太短的订阅 ID 会换成新的订阅令牌。

## 怎么用

在跑着 3x-ui 的那台服务器上搬，3x-ui 一直开着，到最后一步才停。

### 1. 装上 Mintyx，先不建线路

在自己的电脑上用[部署器](deployer.md)装 Mintyx，加上 `-no-line`：

```sh
export MINTYX_SSH_PASSWORD='服务器的 SSH 密码'
mintyx-deploy deploy -host 203.0.113.7 -no-line
```

用部署器网页的话，在选地区那里勾上“从 3x-ui 搬过来”。部署器照常装好面板和 Xray、建好管理员，输出里有管理员密码，
但不建线路和访客，也不动防火墙。`-no-line` 不能省：导入只接受空面板；而且平常部署建的第一条线路要用 443，
面板会把占着 443 的服务停掉并禁止开机启动，这时占着它的多半就是 3x-ui。

3x-ui 的分流规则用到了官方 geo 文件里没有的东西（换过 `geoip.dat`、`geosite.dat`，或者有 `ext:` 开头的条件）的话，
再加上 `-geo-dir 目录`，让 Mintyx 的 Xray 从这个目录读 geo 文件。最好先把这些文件复制到一个自己的目录
（比如 `/usr/local/share/xray`），以后删掉 3x-ui 时不会跟着没了。`-geo-dir` 只有命令行有，网页上没有。

### 2. 先看会搬成什么样

在服务器上：

```sh
sudo mintyx import-3xui -db /etc/x-ui/x-ui.db -data /var/lib/mintyx -xray /usr/local/lib/mintyx/xray
```

这一步只读不写：它打印会建哪些线路、访客、出口和规则，以及哪些东西搬不过来、或者搬过来以后和原来不一样。
`-xray` 可以省略；给了就先用这个 Xray 检查一遍生成的配置（证书文件是否存在也会检查），`/usr/local/lib/mintyx/xray`
是部署器装的那个。第 1 步加了 `-geo-dir` 的话，命令改成 `sudo XRAY_LOCATION_ASSET=那个目录 mintyx import-3xui …`，
检查才会用那里的 geo 文件。

### 3. 写进面板，换下 3x-ui

确认没问题后加 `-apply` 写进面板，再停掉 3x-ui、重启 Mintyx。三步用 `&&` 连起来，导入失败时 3x-ui 不会被停掉：

```sh
sudo mintyx import-3xui -db /etc/x-ui/x-ui.db -data /var/lib/mintyx -apply && sudo systemctl stop x-ui && sudo systemctl restart mintyx
```

- 只能导入到空面板：已经有线路、访客、出口或规则时拒绝，什么都不写。
- 写之前把面板数据库复制一份，放在 `mintyx.db.before-import-<时间>`；中途出错会把已经写进去的全部撤回。
- x-ui.db 只读打开，3x-ui 那边不会有任何改动；想退回去，停掉 Mintyx、重新启动 3x-ui 即可。

## 搬什么

| 3x-ui | Mintyx |
|---|---|
| VLESS + REALITY（TCP）入站 | REALITY 线路：端口、私钥（公钥由它算出）、全部 serverName 和 shortId、target |
| VLESS + XHTTP（TLS 或不加密）入站 | XHTTP 线路：端口、路径、域名、证书文件 |
| Hysteria2 入站 | Hysteria2 线路：端口、域名、证书文件、salamander 混淆密码 |
| dokodemo-door（tunnel）入站 | 转发线路：端口、目标地址和端口、启用状态。原来同时转 TCP 和 UDP 的只转 TCP（会提示，需要 UDP 时自己再建一条）；目标是本机回环的不导入 |
| 入站里的客户端 | 访客：UUID、Hysteria2 密码、流量上限、到期时间、已用流量、停用状态、订阅 ID |
| 出站（VLESS、Trojan、Shadowsocks、SOCKS、Hysteria2、WireGuard、带参数的 freedom） | 出口；`dialerProxy` 变成出口链；`sockopt` 里的 `tcpFastOpen`、`tcpKeepAliveIdle`、`tcpKeepAliveInterval`、`tcpcongestion` 变成出口的 TCP 选项；freedom 的 `domainStrategy` 写在 `settings` 或 `sockopt` 里都认（两处都有时以 `sockopt` 为准） |
| 路由规则 | 分流规则，顺序不变；第一个出站变成兜底 |

同一个人的几个客户端合成一个访客：订阅 ID 相同、邮箱相同（`name@host` 和 `name-hy2@host` 算同一个），
或者 UUID 相同。VLESS 的 UUID 成为访客的 `secret`；Hysteria2 的密码和 UUID 不同时，存成访客单独的 Hysteria2 密码。
只在 Hysteria2 上有的人，面板给他新生成一个 UUID。

3x-ui 里一个客户端只属于一个入站。导入后访客只能用他原来所在入站变成的线路（“可用线路”）；
原来在每个入站上都有的人，在 Mintyx 里能用所有线路，以后新建的也算。入站只监听某个 IP 地址（`listen`）的，线路照样只监听它。

符合 Mintyx 格式且至少有 16 个字符的订阅 ID 可以保留为访客的订阅令牌；不足 16 个字符的会生成随机令牌，访客需要换用新的订阅链接。
保留下来的订阅 ID 仍可通过 `/sub/<订阅 ID>` 使用。域名、端口和路径前缀是 Mintyx 的
（面板设置里的订阅地址），和 3x-ui 的订阅服务不一样时，要在反向代理上把原来的地址转到 Mintyx，或者让大家换一次订阅地址。

## 搬不过来、或者不一样的

导入时会一条条列出来，常见的有：

- VMess、Trojan、Shadowsocks 等其他入站，XHTTP + REALITY，带 fallbacks 的入站，证书直接粘贴在面板里（而不是文件）的入站。
- 透明代理式的 dokodemo-door 入站（`followRedirect`）。路由规则里指向转发入站的条件不导入：转发线路的流量总是直接出网。
- 只监听 Unix 套接字或域名（而不是 IP 地址）的入站。
- REALITY 客户端没有 `xtls-rprx-vision` flow 的：Mintyx 的 REALITY 线路要求它，需要在设备上补上。
- 设备 IP 数限制（limitIp）、每 N 天重置流量（Mintyx 是每月某一天）。
- “首次使用后 N 天到期”：Mintyx 从导入那天开始算 N 天。
- 同一个人多个客户端的流量上限或到期时间不同：取大的、取晚的。
- 带 port、sourcePort、attrs 等条件的路由规则，负载均衡，DNS 出站，没有规则用到的出站。
  3x-ui 默认的“拦截私有地址”规则不需要搬：Mintyx 本来就拦。
- 第一个出站是 blackhole（没匹配的流量全拦）：Mintyx 的兜底只能是直连或出口，会改成直连。
- 出站的 `tcpcongestion` 不是 bbr、cubic、reno 之一，或 keepalive 是负数：交给系统默认。
- 模板里的 `policy`（`connIdle`、`handshake`）不搬，导入后在面板设置的“连接超时”里改。

另外，访客的「最近活跃」从搬过来以后才开始记（导入时不另外提示）：导入的访客在访客列表里都显示「从未」，
直到第一次有流量。已用流量照常搬。

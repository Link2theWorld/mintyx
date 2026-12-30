# HTTP 接口约定

后端与前端都以本文件为准。JSON 字段一律 camelCase，时间为 RFC 3339 UTC 字符串，
字节数为整数。面板只有一个管理员。

## 通用规则

- 管理接口都在 `/api/` 下，除 `setup`、`login`、`login/totp`、`login/key/challenge`、`login/key` 外都需要登录。
- 登录态是一个 `HttpOnly`、`SameSite=Strict` 的 cookie；HTTPS 下带 `Secure`。
- 脚本可以不登录，改用 API 令牌：请求头 `Authorization: Bearer <令牌>`（见下文「API 令牌」）。
  带了这个请求头就只看令牌，令牌无效时 401，不会退回去看 cookie。别的认证方式（比如反向代理
  的 `Basic`）不算令牌，照旧看 cookie。
- 所有会改动状态的请求（非 GET）必须带请求头 `X-Mintyx: 1`（带 Bearer 令牌的请求不用），且 `Origin` 存在时
  必须与 `Host` 同源（协议、主机、端口都一致），否则 403。面板放在终结 TLS 的反向
  代理后面时，必须加 `-trust-proxy` 启动，并让代理传 `X-Forwarded-Proto: https`；
  否则面板认为自己是 HTTP，浏览器发来的 `https://` Origin 会被判为跨源。
- `-trust-proxy` 只认从本机回环地址（`127.0.0.0/8`、`::1`）直接连进来的请求带的 `X-Forwarded-*`，
  也就是和面板装在同一台机器上的代理。代理在别的机器或容器里时，用
  `-trusted-proxies 10.0.0.2,172.17.0.0/16` 写明它连过来的地址（地址或网段，逗号分隔；给了它就不用再加
  `-trust-proxy`）。别的来源带的这些请求头一律不看，第一次遇到时记一条日志。请求的来源 IP 取
  `X-Forwarded-For` 最右边的一项，也就是代理自己加上的那一项。
  面板也可以自己提供 HTTPS：`-tls-cert`、`-tls-key` 给出证书（完整链）和私钥文件，这时不需要
  `-trust-proxy`。证书文件续签后一分钟内自动换上，收到 SIGHUP（`systemctl reload mintyx`）时立即换；
  新文件读不出来就继续用旧证书并记日志。换证书不重启面板，也不重启 Xray。
- 带 `Origin` 的改动请求（也就是浏览器发来的）还要看 `Origin` 里的主机名是不是面板认的名字：
  IP 地址、`localhost`、设置里的 `publicHost`、`subscriptionBaseUrl` 的主机名、`-tls-cert` 证书里的域名，
  以及启动参数 `-allowed-hosts` 列出的名字（逗号分隔；`*.example.com` 代表 example.com 下任意一级名字）。
  国际化域名按浏览器发送的 ASCII 形式（`xn--…`）比较，设置和参数里写成 Unicode 也认得。
  别的名字一律 403 `forbidden`，`field` 为 `host`。这一条挡的是 DNS 重绑定：别的网站把自己的域名临时解析到
  127.0.0.1，浏览器就会把它的页面当成经 SSH 隧道打开的面板，替它带上 `X-Mintyx`，同源检查也拦不住。
  不带 `Origin` 的请求（部署器、Myntra、脚本）和 GET 请求不看主机名。面板放在反向代理后面、
  用的域名又不在上面这些里时，启动时要用 `-allowed-hosts` 加上这个域名，否则浏览器里只能看、不能改，也登录不了。
- 错误响应：`{"error": {"code": "<机器可读>", "message": "<英文说明>", "field": "<可选>"}}`。
  code 取值：`unauthorized`(401) `forbidden`(403) `not_found`(404) `conflict`(409，
  `field` 为 `port`/`name`/`secret`/`subToken`，应用接口另有 `job`/`state`/`host`) `invalid`(400，`field` 为出错字段)
  `rate_limited`(429) `engine`(502，配置已保存但引擎应用失败) `agent`(502，Hermes Agent 自己的命令失败，见「Hermes Agent」) `tool`(502，服务器上的软件自己的命令失败，见「桌面软件」) `internal`(500)
  `certificate`(409，面板没能为线路申请到证书，`field` 是原因，见下面「自动申请证书」)。
- `/api/` 下没有的接口（方法加路径对不上，包括老版本面板还没有的接口）一律 404 `not_found`，`message`
  固定为 `no such endpoint`，不带 `field`，也不检查登录或令牌（非 GET 请求仍先过上面的 `X-Mintyx`、同源检查）。
  面板从第一个版本起就这样回答，所以它也带上面的错误结构；路径里的 id 找不到时 `message` 是 `not found`。
  客户端要分辨「面板太旧、没有这个接口」和「对象不存在」时看 `message`。
- 改动线路或访客后，后端重建 Xray 配置并应用。保存成功但引擎应用失败时返回
  502 `engine`，数据保持已保存状态。例外：新建或修改线路、改走向（`PUT /api/routing`）、
  替换出口链接时，如果是 Xray 自己拒绝了新配置（`xray run -test` 不通过），这次改动会被撤回，
  返回 400 `invalid`（`field` 为 `line`、`routing` 或 `link`），数据库里不会留下 Xray 不接受的配置；
  否则下次启动时整个 Xray 都起不来。但如果改动之前的配置本来就被 Xray 拒绝（比如证书文件不见了），
  分不清是哪次改动的问题，撤回只会挡住管理员修复（比如停用出问题的线路），这时改动照常保存，返回 502。
  Xray 缺失、启动失败等其他故障也按 502 处理。

## 初始化与登录

| 方法 | 路径 | 请求 | 响应 |
|---|---|---|---|
| GET | `/api/session` | | `{"needsSetup": bool, "username": string \| null}` |
| POST | `/api/setup` | `{"username","password","setupKey"}` | 204，同时登录。`setupKey` 缺失或不对时 400 `invalid`（`field` 为 `setupKey`，先于其他字段检查）；已有管理员时 409 |
| POST | `/api/login` | `{"username","password"}` | 204。失败 401；失败过多 429（见「登录限流」）。开了两步验证时密码对了返回 200 `{"totpRequired": true, "challenge": "..."}`，还没有登录 |
| POST | `/api/login/totp` | `{"challenge","code"}` | 204，登录。验证码错 401（`field` 为 `code`）；`challenge` 过期或用完 401（`field` 为 `challenge`，要重新输密码）；429 同上 |
| POST | `/api/logout` | | 204 |
| PUT | `/api/password` | `{"current","new"}` | 204，其余会话全部失效；用登录钥匙登录的会话改的，它自己也失效 |

密码至少 10 个字符。

设置密钥：面板启动时如果还没有管理员，会生成一把一次性的设置密钥（26 位以上，由大写字母和数字 2–7 组成），
写进数据目录里的 `setup-key` 文件（权限 0600，面板以 root 运行，所以只有 root 能读），并在日志里写出文件位置。
`POST /api/setup` 必须带上它，这样第一个摸到面板的人（面板开在公网时的任何人、和部署器抢 127.0.0.1 的
服务器其他用户、浏览器里的恶意网页）都设置不了。重启面板不换密钥；设置成功后文件删除，之后面板也不再生成。
比较时忽略首尾空白和大小写。密钥不对不限流：部署器和服务器上的其他用户共用 127.0.0.1，限流会让别人把部署器
挡在外面；密钥有 128 位以上，猜不中。部署器以 root 读这个文件；手动安装的人用
`sudo cat /var/lib/mintyx/setup-key`（数据目录不同就换成自己的）查看后填进设置页。

### 登录限流

- 输错密码都算一次登录失败：登录、两步登录的验证码、改密码、开启和关闭两步验证，以及建 API 令牌、登记登录钥匙时
  确认的密码。请求里干脆没有密码（不认识这个字段的老客户端）返回 400，不算失败。
- 一个来源失败 5 次（相邻两次相隔不超过 15 分钟）后锁 15 分钟，期间这些接口返回 429，带 `Retry-After`（秒）。
  IPv4 按单个地址算；IPv6 按所在的 `/64` 算，因为拿到一个 `/64` 的人通常能用其中所有地址；IPv4 映射的
  IPv6 地址按 IPv4 算。密码对了清零这个来源的失败次数。
- 所有来源合起来 15 分钟内最多失败 50 次，到了之后新的尝试一律 429，直到最早的那次失败过了 15 分钟。
- 每次尝试从开始检查起就先算作失败，检查出是对的再退回。
- 用密码登录成功（包括初始化）的浏览器会收到 cookie `mintyx_device`（`HttpOnly`、`SameSite=Strict`，
  HTTPS 下带 `Secure`，一年有效），内容是随机编号加面板的 HMAC，伪造的不算数。带着它的尝试只按这个浏览器
  自己的失败次数算（同样 5 次锁 15 分钟），不受上面的总数和同一地址上别人的失败影响：有人在别处大量试密码，
  或经 SSH 隧道和你共用 127.0.0.1、经同机代理伪造你的 `X-Forwarded-For` 时，用惯的浏览器仍然能登录。
  它不是登录凭据，只决定失败记在谁头上。代价是被攻击期间，没有这个 cookie 的新浏览器和用密码登录的
  Myntra 可能要等最多 15 分钟；登录钥匙不受影响。
- 登录钥匙的失败另有一套计数，规则相同，见「登录钥匙」。

### 两步验证（TOTP）

| 方法 | 路径 | 请求 | 响应 |
|---|---|---|---|
| GET | `/api/totp` | | `{"enabled": bool}` |
| POST | `/api/totp/setup` | | `{"secret": "BASE32", "uri": "otpauth://totp/..."}`，新密钥，10 分钟内有效。已开启时 409 |
| POST | `/api/totp/enable` | `{"password","code"}` | 204，开启；其余会话全部失效。没带密码 400（`field` 为 `password`），不计入限流；密码错 400（`field` 为 `password`），按登录失败计入限流；验证码错 400（`field` 为 `code`）；没有待确认的密钥或已过期 409 |
| POST | `/api/totp/disable` | `{"password","code"}` | 204，关闭。密码错 400（`field` 为 `password`），验证码错 400（`field` 为 `code`），两者都按登录失败计入限流；已关闭 409 |

- 验证码是 6 位、30 秒一换的标准 TOTP（SHA-1），兼容常见验证器 App；前后各容许一个时间段的时钟误差。
  同一个验证码（以及更早的）只能用一次。
- 登录分两步：`/api/login` 给出 `challenge`，5 分钟内有效，最多试 3 次验证码。验证码错误和密码错误
  一起计入同一来源的失败次数（见「登录限流」），密码对了也不清零，要两步都通过才清零。
- 改密码、关闭两步验证或在服务器上重置密码后，没走完的两步登录作废。
- 手机丢了：在服务器上运行 `mintyx reset-password -disable-totp`，重置密码的同时关闭两步验证。
- 登录钥匙登录（见下文「登录钥匙」）不要验证码。
- 以上接口和 `PUT /api/password` 只接受登录会话，用 API 令牌调用一律 403。

### API 令牌

| 方法 | 路径 | 请求 | 响应 |
|---|---|---|---|
| GET | `/api/tokens` | | `[{"id","name","scope","pairing","createdAt","lastUsedAt"}]` |
| POST | `/api/tokens` | `{"name","scope","pairing","password"}` | 201，同上并多一个 `"token": "mtx_..."`。令牌只在这里出现一次。`pairing` 可省略，规则见下。没有 `password` 400（`field` 为 `password`），不计入限流；密码错 400（同上），按登录失败计入限流 |
| DELETE | `/api/tokens/{id}` | | 204，撤销，之后用它的请求 401 |

- `scope` 为 `read`（只读：只能发 GET）或 `write`（读写：和登录后一样）。只读令牌发改动请求返回 403。
- 建令牌要管理员当前的密码（`password`）：令牌可以长期用，开着没退出的浏览器、丢失设备上的读写登录钥匙
  不能拿它的会话给自己建一个。
- 面板只存令牌的 SHA-256。名称不能重复（409，`field` 为 `name`），最多 50 个。
- `pairing` 为 `true` 的是配对令牌：给一台设备配对用，可以换成登录钥匙（见下文「登录钥匙」）。
  省略 `pairing` 时为 `false`，例外是名称正好为 `Myntra` 或 `Myntra N`（规则同下面的升级）的读写令牌，算配对令牌：
  不认识这个字段的旧版 Myntra（「连接其他设备」）和升级前就打开的设置页（「Myntra 客户端」）建令牌时不带它，
  这样它们配对的设备也能换成登录钥匙。面板自己的设置页总是带上 `pairing`；用接口给脚本建令牌时请明确写
  `"pairing": false`。
- 令牌不能管理令牌、两步验证和密码（403）。例外是配对令牌：它能换成登录钥匙，用读写钥匙登录的会话可以做这些。
- 用令牌发起的改动都记进审计日志，`actor` 为 `token:名称`；接口本身不记日志的改动记一条 `api.call`
  （`target` 为 `方法 路径`，`detail` 为状态码）。被拒绝的调用，以及因为请求本身不对而失败（4xx）的调用，
  记 `token.refused`（后者 `detail` 为状态码），`target` 是路由（如 `PUT /api/clients/{id}`），每个令牌
  15 分钟内最多记 20 条，之后照样拒绝，只是不再记。只读的调用不记日志，只更新 `lastUsedAt`（最多每分钟写一次）。
- 也可以在服务器上以 root 运行 `mintyx token create [-data DIR] [-name NAME] [-scope read|write] [-json]`
  直接建令牌（重名自动追加 ` 2`、` 3`…），记进审计日志的 `actor` 为 `cli`。它建的都是配对令牌（部署器用它给
  Myntra 配对）：拿到它的人可以换成登录钥匙，用钥匙登录后能管理整个面板，包括令牌、两步验证和登录钥匙。
  所以它只用来给设备配对，给脚本用的令牌请在面板设置页的「API 令牌」里建。
- 撤销同理：`mintyx token revoke [-data DIR] -id ID`，也可以用 `-sha256 HEX` 按令牌的 SHA-256 指定
  （部署器收回同一台电脑上次配对的令牌时用它），审计记录的操作者是 `cli`。
- 升级前建的令牌，下面两种算配对令牌，其余都不是：
  - 审计日志里同名的最后一次 `token.create` 由 `cli` 记下的；
  - 名称正好是 `Myntra` 或 `Myntra N`（N 是不小于 2 的十进制数，不带前导 0）的读写令牌。设置页「Myntra 客户端」
    和 Myntra 的「连接其他设备」建令牌固定用这些名字，审计记录的 `actor` 为空，单看审计日志认不出来。
    代价是管理员自己恰好起了这些名字的读写令牌也会成为配对令牌，泄露后可以换成登录钥匙；
    不想这样就撤销它，换个名字重建。升级后不带 `pairing` 建的同名令牌按上面的例外处理，代价相同。

### 登录钥匙

一台设备可以用自己的密钥对代替密码登录：面板只存公钥，私钥不离开设备。Myntra 客户端用它在
「公私钥登录」下登录，不用记密码。

| 方法 | 路径 | 请求 | 响应 |
|---|---|---|---|
| POST | `/api/login/key/challenge` | | `{"challenge": "..."}`，5 分钟内有效，只能登录一次。不限流：面板不保存发出的挑战，没有总数上限，有人大量领取也不影响别人登录 |
| POST | `/api/login/key` | `{"publicKey","challenge","signature"}` | 200 `{"scope": "read"\|"write", "expiresAt": "..."}`，同时登录。挑战不是这个面板发的、过期或已经登录过 401（`field` 为 `challenge`，要重新取）；不认识的公钥或签名不对 401，挑战还能再用。这种失败单独计数，规则同「登录限流」：超过后同样的失败 429、不再记审计，但签名对的钥匙照常登录，密码输错也不影响钥匙登录。这把钥匙 5 分钟内已经登录过 20 次时也 429（带 `Retry-After`，挑战没过期就还能用） |
| GET | `/api/login-keys` | | `[{"id","name","algorithm","hardware","scope","publicKey","createdAt","lastUsedAt"}]` |
| POST | `/api/login-keys` | `{"name","algorithm","hardware","scope","publicKey","password"}` | 201，同上的一项。`password` 是管理员当前的密码，规则同建 API 令牌 |
| POST | `/api/login-keys/exchange` | `{"keys": [同上, ...]}` | 201，同上的列表。只接受读写的配对令牌：登记这些钥匙并作废调用它的令牌。不是配对令牌 403（`field` 为 `pairing`） |
| PUT | `/api/login-keys/{id}` | `{"scope"}` | 200，同上的一项；这把钥匙已登录的会话全部失效 |
| DELETE | `/api/login-keys/{id}` | | 204，删除；这把钥匙已登录的会话全部失效 |

- 签名的内容是 `mintyx login key\n` 后面接挑战原文（UTF-8）。`signature` 是签名的标准 base64。
- 钥匙登录成功不清零密码的失败次数（见「登录限流」），只读的钥匙也就不能用来抹掉猜错的密码。
- `algorithm`：`ed25519`（`publicKey` 是 32 字节公钥的标准 base64，签名 64 字节）或 `p256`（ECDSA P-256 +
  SHA-256，`publicKey` 是 65 字节非压缩点，签名是 ASN.1 DER），比如 Mac 安全芯片里的密钥。
- 返回的 `publicKey` 是面板存下的样子：把登记时解码出的字节重新编码成带 `=` 填充的标准 base64。
  设备按它认出哪些钥匙是自己的。
- `hardware`：设备登记时自报的「私钥导不出来、每次签名要本人确认」。面板无法验证，只用来决定会话时长：
  硬件钥匙登录的会话 5 分钟后失效，其他钥匙 24 小时。
- 一把钥匙同时最多留 8 个会话：再登录一次，它最早的会话就结束，别的钥匙和密码的会话不受影响。
- 一把钥匙 5 分钟内最多登录成功 20 次，再登录返回 429，`Retry-After` 是要等的秒数。这不算登录失败，不计入
  登录限流，也不影响别的钥匙和密码登录。Myntra 每个会话只登录一次，钥匙的权限改动结束会话后再登录一次，
  碰不到这个上限；被盗的钥匙反复登录时，每把钥匙每 5 分钟最多记 20 次 `login.ok`。
- `scope`：`read` 的钥匙登录后只能发 GET，改动一律 403（`field` 为 `scope`）；`write` 和密码登录一样，
  也能管理令牌和登录钥匙。建令牌、登记钥匙、改密码、关闭两步验证仍要密码。
- 一台设备可以登记两把：无感登录用的 `read` 钥匙，加一把需要指纹的 `write` 硬件钥匙。这样查看不打扰，
  改动要按指纹。
- 登记要已登录并输入密码（`POST /api/login-keys`，读写会话），或者用配对令牌换（`exchange`，最多 4 把；
  配对令牌是输入密码后建的，换的时候不再要密码）。
  换成功后那个令牌立刻失效；换失败时什么都不变，令牌照常可用。
- 公钥不能重复（409，`field` 为 `publicKey`），最多 20 把。名称规则同令牌，但可以重名。
- 审计日志：登录记 `login.ok`（`detail` 为 `login key: 名称`），失败记 `login.fail`；登记、交换、改权限、删除分别记
  `loginkey.add`、`loginkey.exchange`、`loginkey.update`、`loginkey.revoke`。钥匙的登录、退出和用它的会话做的改动，
  `actor` 都是 `key:名称`，和用密码登录的管理员（`actor` 为空）分得开。
- 改密码或在服务器上重置密码后，钥匙登录的会话也全部失效，但钥匙本身还能再登录。设备丢了：在别的设备上删掉它的钥匙，
  或在服务器上运行 `mintyx reset-password -remove-login-keys`，重置密码的同时删除全部登录钥匙。两者在同一个
  事务里写入，失败时密码和钥匙都不变。重置不撤销 API 令牌：丢失的设备或拿到它会话的人建过的令牌要在面板里撤销。
- 这些接口（`exchange` 除外）只接受登录会话，用 API 令牌调用一律 403。

### 面板证书

| 方法 | 路径 | 响应 |
|---|---|---|
| GET | `/api/tls` | `{"fingerprint": string \| null}` |

`fingerprint` 是面板自己提供 HTTPS（`-tls-cert`）时，当前叶子证书 DER 的 SHA-256，64 位小写十六进制、不带冒号；
证书续签换上后跟着变。以下情况为 null，因为客户端看到的证书不是面板的：

- 面板没有证书（明文 HTTP，或放在终结 TLS 的反向代理后面）；
- 这个请求不是经面板自己的 TLS 到达的；
- 请求带着 `Forwarded`、`X-Forwarded-For`、`X-Forwarded-Proto` 或 `X-Forwarded-Host`。不论有没有 `-trust-proxy`
  都算：重新加密再转发的代理出示的是它自己的证书。

需要登录，只读令牌也能调用。

### Myntra 客户端连接码

设置页「Myntra 客户端」输入当前密码后生成连接码，粘贴到 Myntra 客户端（Link2theWorld/Myntra）里即可添加这台服务器：

```
myntra://panel?url=<面板地址>&token=<mtx_...>&name=<服务器名>[&fp=<证书指纹>]
```

- 每个值都按 `encodeURIComponent` 做百分号编码（空格是 `%20`，不用 `+`）。
- `url`：浏览器当前访问面板用的地址，即 origin 加前端所在的路径前缀，不带末尾的 `/`。客户端在它后面接 `/api/...`。
- `token`：为此新建的读写（`write`）配对令牌（`"pairing": true`），客户端可以拿它换成登录钥匙。名称是 `Myntra`，
  已被占用时依次用 `Myntra 2`、`Myntra 3`……它和别的令牌一样只出现这一次；撤销它（`DELETE /api/tokens/{id}`）
  后客户端就连不上了。设置页「API 令牌」里建的令牌不是配对令牌。
- `name`：设置里的 `publicHost`，为空时用浏览器地址栏里的主机名。
- `fp`：只在 `GET /api/tls` 给出指纹时才有，值与它相同。

前端先读设置和 `GET /api/tls`，再建令牌，读不到时不会留下没用上的令牌。

## 线路

```jsonc
// Line
{
  "id": 1, "name": "东京直连", "protocol": "vless-reality", // | "vless-xhttp" | "hysteria2" | "naive" | "shadowsocks" | "socks" | "forward"
  "port": 443, "enabled": true, "host": "", "createdAt": "…",
  "listen": "",    // 只监听的本机地址；"" 表示所有地址（IPv4 和 IPv6）
  "reality":   {"publicKey","shortIds","serverNames","shortId","serverName","target","targetLineId"}, // 不返回私钥
  "xhttp":     {"path","domain","security","certFile","keyFile"},  // security: "tls" | "none"
  "hysteria2": {"domain","certFile","keyFile","autoCert","obfsPassword","certExpiresAt","certProblem"},
  "naive":     {"domain","certFile","keyFile","autoCert","cover","frontLineId","certExpiresAt","certProblem"}, // cover: "builtin"、""、"https://域名" 或本机网站 "https://127.0.0.1:端口"
  "forward":   {"host","port","network","sources"},                // 转发目标；network: "tcp" | "udp"
  "shadowsocks": {"method","matchRtt"},                          // 不返回服务器密钥 key
  "socks":     {},
  "exitId": null   // 只读：线路经过的第一个出口，null 表示从本机直接出网；改走向用 PUT /api/routing
}
```
七个参数块只出现与 `protocol` 对应的那一个。

`listen` 写入时可选：一个 IP 地址（IPv6 可带方括号，IPv4 映射地址按 IPv4 存），必须是服务器某块网卡上的地址
（在 NAT 后面的云主机上是网卡的内网地址，不是公网地址），否则 400 `invalid`，`field` 为 `listen`。
`0.0.0.0` 和 `::` 在 Xray 里同样会监听 IPv6，所以不收，想监听所有地址留空。Naive 线路的 `listen` 给 Caddy，
Xray 的中转端口仍然只在 127.0.0.1。PUT 不带 `listen` 等于留空。

REALITY 线路：
- `serverNames`、`shortIds` 是客户端可以用的全部伪装域名和短 ID，各最多 16 个；`serverName`、`shortId`
  总是等于两个列表的第一项，分享链接和订阅用的就是它们。写入时带了列表就以列表为准（去空格、去重，短 ID
  转小写），没带列表时用单个字段，兼容旧客户端。`shortIds` 为空等于 `[""]`，即客户端不带短 ID；列表里
  有 `""` 时也接受不带短 ID 的客户端。不合格 400 `invalid`，`field` 为 `reality.serverNames` /
  `reality.shortIds`（只发了单个字段时为 `reality.serverName` / `reality.shortId`）。
- `privateKey` 只写不读：填了就用这把私钥（`xray x25519` 打印的 base64，标准或 URL 安全写法都行），
  公钥由它算出，用于从别的面板原样搬线路；格式不对 400 `invalid`，`field` 为 `reality.privateKey`。
  不填时 `publicKey` 原样带回沿用现有密钥对，留空重新生成。
- `targetLineId` 可选，是本机一条 Naive 线路的 id：REALITY 认不出的连接不再转给 `target`，而是交给这条
  Naive 线路，两条线路共用 REALITY 的端口（通常 443）。这时 `target` 不用填，面板按 Naive 线路当前的
  监听地址和端口填成 `127.0.0.1:<端口>`（Naive 线路自己设了 `listen` 时用那个地址），之后 Naive 线路改端口
  或地址，Xray 的配置跟着改。省略或 0 时照旧用 `target`。不是本机的 Naive 线路、或这条 REALITY 线路启用而
  Naive 线路停用时 400 `invalid`，`field` 为 `reality.targetLineId`；`serverNames` 必须包含 Naive 线路的
  `domain`（不分大小写，探测者看到的是它的证书），否则 400 `invalid`，`field` 为 `reality.serverNames`。
  只要有这样的 REALITY 线路启用，所有 REALITY 线路认不出的连接都不再记作探测（`line_probe`）：Naive 访客的
  连接也在其中，而 Xray 的日志分不出连接来自哪条线路。

自动申请证书（Naive 和 Hysteria2 线路）：
- `autoCert: true` 时面板自己向 Let's Encrypt 申请 `domain` 的证书、到期前自动续签，写入时不看 `certFile`、
  `keyFile`，读出时它们是面板存放证书的位置（数据目录下的 `certs/<域名>/fullchain.pem`、`privkey.pem`）。
  同一个域名的几条线路共用一份证书。Hysteria2 线路这时也必须填 `domain`，否则 400 `invalid`，`field` 为
  `hysteria2.domain`。面板没有数据目录（只有测试里会这样）时 400 `invalid`，`field` 为 `<块>.autoCert`。
  新建时省略为 `false`，即照旧使用服务器上的证书文件；修改（`PUT`）时省略则沿用线路原来的设置，因为不认识
  这个字段的老客户端会把线路的其他字段原样送回，要改用证书文件得明确传 `false`。新建草稿
  （`POST /api/lines/draft`）默认为 `true`。
- 新建或保存时，先按其他规则检查线路，再申请证书，最后才保存，所以请求可能要等半分钟左右。已有一份离到期
  还有 30 天以上的证书时直接沿用，不再申请。申请前面板确认域名解析到本机：解析结果是本机网卡上的地址、
  设置里的 `publicHost`（或它解析出的地址），或者对 `http://域名/.well-known/acme-challenge/…` 的请求
  回到了面板自己（NAT 后面的云主机）。验证用 HTTP-01：申请期间面板在 80/tcp 上临时监听，只回答验证请求；
  服务器开着 ufw 或 firewalld 时面板放行 80/tcp 并记为自己加的规则，最后一条自动申请证书的线路删掉或改用
  证书文件、又没有线路占用 80/tcp 时撤掉。443 通常被 REALITY 占着，所以不用 TLS-ALPN-01；也不做 DNS-01。
- 申请失败时线路不保存，409 `certificate`，`message` 是英文说明（带上解析结果或 Let's Encrypt 的原话），
  `field` 是原因：`no_address`（域名没有解析记录）、`elsewhere`（解析到了别处，或前面有 CDN 代理）、
  `port80_busy`（本机 80 端口被别的程序占着）、`unreachable`（Let's Encrypt 连不上 80 端口，多半是云服务商
  的安全组没放行）、`wrong_answer`（80 端口上回答的不是面板）、`rate_limited`（申请太频繁）、
  `ca_unreachable`（面板连不上 Let's Encrypt）、`ca_refused`（其他原因，如 CAA 记录不允许）。
- `certExpiresAt`、`certProblem` 只读，只在线路列表里、只对 `autoCert` 线路出现：证书何时到期，最近一次
  自动续签失败的原因（续签成功后消失）。面板每小时看一次，离到期不足 30 天就续签，失败后 6 小时再试；
  续签成功后 Caddy 重新加载，Xray 自己会重读证书。每次申请和续签在审计日志记一条（`cert.issue`、
  `cert.issue.fail`、`cert.renew`、`cert.renew.fail`，`target` 为域名）。

Naive 线路：
- `host` 必须为空（客户端按 `domain` 连接），否则 400 `invalid`，`field` 为 `host`。`domain` 必填；
  不是 `autoCert` 时 `certFile`、`keyFile` 也必填，缺了 400 `invalid`，`field` 为 `naive.<字段>`。
- `cover` 是没带正确账号的连接看到的网站，留空时这类连接得到空页面。可以是：
  - `builtin`：面板自带的小网站，由 Caddy 直接提供，每条线路各不相同（草稿的默认值）。网页在服务器的
    `<数据目录>/caddy/sites/line-<id>/`，可以换成自己的，面板不会覆盖。
  - 外部网站：`https://` 加域名（也可只写域名），不能带路径、端口、IP 或账号，不能是线路自己的 `domain`。
    保存后统一写成 `https://域名`。
  - 本机网站：`https://` 或 `http://` 加回环地址（`127.0.0.0/8` 或 `[::1]`）和端口，如 `https://127.0.0.1:9443`、
    `http://[::1]:8080`，不能带路径。端口不能是本机任何一条 TCP 线路的端口（包括这条线路自己和它前面的
    REALITY 线路）、任何 Naive 线路的中转端口或面板自己的端口，否则会绕回来。保存后写成
    `https://127.0.0.1:9443` 这样。
  - 其他 IP（包括内网地址）一律不收。不合格 400 `invalid`，`field` 为 `naive.cover`，`message` 说明原因和能填什么。
  - 反过来，把 TCP 线路放到某条 Naive 线路本机伪装网站的端口上，409 `conflict`，`field` 为 `port`。
- 反代本机网站时，请求原样转过去：`Host`、路径、查询串不变，不加 `Via` 和 `X-Forwarded-*`；`https://` 时
  TLS 的 SNI 用线路的 `domain`，不校验证书。响应原样返回（不改 `Server`，不删 CDN 响应头），只去掉 Caddy
  自己加的 `Via`。面板不请求本机网站，响应里也没有 `coverCdn`。
- 反代外部伪装网站时，Caddy 去掉 CDN 加的响应头（所有 `Cf-*`、`Alt-Svc`、`Nel`、`Report-To`、`Via`、
  `Cache-Status`、`X-Cache*`、`X-Served-By`、`X-Amz-Cf-*` 等），`Server` 统一为 `Caddy`。新建或改了 `cover` 时，面板请求
  一次它的首页（只连公网地址）：发现在 CDN 后面，响应里多一个只读字段 `coverCdn`，为 CDN 的名称（如 `"Cloudflare"`），
  认不出是哪家时为 `""`；不在 CDN 后面、连不上或没改 `cover`、或 `cover` 为 `builtin` 时没有这个字段。
- 面板给每条 Naive 线路在 127.0.0.1 上挑一个 20000–29999 的中转端口，供 Caddy 把流量交给 Xray。
  这个端口不在接口里出现，但任何 TCP 线路（包括这条线路自己）都不能用它作端口（409 `conflict`，`field` 为 `port`）。
- 服务器上没有 Caddy（`GET /api/engine` 的 `naive` 为 null 或 `binaryFound` 为 false）时，新建 Naive 线路、
  或把停用的 Naive 线路改为启用，返回 409 `conflict`，`field` 为 `protocol`。
- 有 REALITY 线路的 `targetLineId` 指向它时（不论那条 REALITY 线路是否启用），这条 Naive 线路在 `listen`
  为空时只监听 127.0.0.1，面板关掉它自己开的防火墙规则；不再被指向时恢复监听所有地址并重新放行。访客的
  分享链接和订阅用 Naive 的 `domain` 加 REALITY 线路的端口（有几条时用启用的、id 最小的那条）；这些 REALITY
  线路都停用时，这条 Naive 线路连不上，不进链接和订阅（分享接口的 `omitted` 里注明）。
  - `frontLineId` 只读，只在线路列表里出现：指向它的 REALITY 线路的 id（规则同上），没有时省略；这时
    `firewall` 也省略。
  - 被指向的 Naive 线路不能删除（409 `conflict`，`field` 为 `line`），有启用的 REALITY 线路指向它时不能停用
    （409 `conflict`，`field` 为 `enabled`），也不能把 `domain` 改成指向它的 REALITY 线路 `serverNames` 里
    没有的名字（409 `conflict`，`field` 为 `naive.domain`）。先改 REALITY 线路。
  - 删除或改掉最后一条指向它的 REALITY 线路时，`listen` 为空的 Naive 线路要回到所有地址上监听；这时若有
    别的程序在 127.0.0.1 以外的地址上占着它的端口，Caddy 绑不上、所有 Naive 线路都会断，所以拒绝：
    删除时 409 `conflict`，`field` 为 `line`；修改时 409 `conflict`，`field` 为 `reality.targetLineId`。
    什么都不改，防火墙也不动。
  - 只能用这条 Naive 线路、不能用 REALITY 线路的访客，分享链接同样走 REALITY 线路的端口。

转发线路（`forward`）：
- 把这个端口收到的流量原样转给 `forward.host:forward.port`（Xray 的 `tunnel` 入口，即 dokodemo-door），
  用来从这台服务器的公网 IP 访问另一台不对外开放的服务。它没有访客：不进订阅和分享链接，不做连通性检测，
  线路图上也没有它。
- `host` 必须为空，否则 400 `invalid`，`field` 为 `host`。
- `forward.host` 是域名或 IP（IPv6 可带方括号）。不能是本机回环（127.0.0.0/8、::1、localhost）或
  0.0.0.0、`::`：那等于把只在本机监听的服务（比如 Xray API）开到公网。不合格 400 `invalid`，`field` 为
  `forward.host`。`forward.port` 为 1–65535，否则 `field` 为 `forward.port`。
- `forward.network` 只能是 `"tcp"` 或 `"udp"`，一条线路一种；两种都要就建两条，端口号可以相同。
  否则 400 `invalid`，`field` 为 `forward.network`。
- `forward.sources` 是放行的来源 IP 或网段（如 `203.0.113.0/24`），最多 64 个，去空格、去重，网段按掩码
  规范化，IPv4 映射地址按 IPv4 存。为空表示任何来源都能用；不在列表里的来源连上后被直接断开。
  不合格 400 `invalid`，`field` 为 `forward.sources`。总是数组，没有来源限制时为 `[]`。
- 转发线路的流量从本机直接出网：不经过出口，分流规则、内网地址拦截都不作用于它（目标可以是服务器所在
  内网里的机器）。它走自己的 `forward` 出站，连接时若目标解析到本机（127.0.0.0/8、::1、0.0.0.0/8、`::`）
  照样拦下，域名也一样。`GET /api/routing` 不列转发线路，`PUT /api/routing` 给它设出口 400 `invalid`，
  `field` 为 `lines[i].exitId`。访客和分流规则的 `lineIds` 不能含转发线路（400 `invalid`，`field` 为 `lineIds`）。
- 审计 `line.create` 的详情写明目标，如 `forward port 13389/tcp → 198.51.100.7:3389 from 203.0.113.0/24`；
  改了目标、传输层或来源时 `line.update` 带上新的详情。

Shadowsocks 2022（`shadowsocks`）与 SOCKS5（`socks`）线路：
- 给另一台服务器当出口用：那台服务器在本机是一位访客，它的分享链接（见「订阅与分享」）粘贴到那台服务器的
  出口里。Shadowsocks 2022 在线路端口上收 TCP 和 UDP；SOCKS5 的线路端口只收 TCP，UDP ASSOCIATE 由 Xray 另开
  一个系统分配的 UDP 端口、回给对方 TCP 连接的本机地址，服务器开着防火墙或在 NAT 后面时 UDP 不通。
  它们不进任何订阅格式（分享接口的 `omitted` 里注明），
  不做连通性检测；分享接口的 `links` 里有它们的链接。
- `shadowsocks.method` 为 `2022-blake3-aes-128-gcm` 或 `2022-blake3-aes-256-gcm`，省略时取前者；
  其他值（包括单用户的 `2022-blake3-chacha20-poly1305`）400 `invalid`，`field` 为 `shadowsocks.method`。
- `shadowsocks.key` 只写不读，是服务器密钥（标准或 URL 安全的 base64，带不带 `=` 都行，长度 16 或 32 字节，
  与 `method` 对应）：填了就用它，存成标准 base64；不合格 400 `invalid`，`field` 为 `shadowsocks.key`。不填时
  新线路生成一把，已有线路 `method` 不变就沿用原来的，改了 `method` 就换一把新的（之前给出的链接随之失效）。
- `shadowsocks.matchRtt` 为 true 时，网站从这条线路的访客那里量到的 TCP 延迟和 TLS 延迟一致，都是访客到网站的
  （SPEC §9「真实延迟」）。要中转机上连这条线路的出口也打开 `sockopt.sendRtt`，本机和中转机的 Xray 都是 Mintyx
  构建的，本机是 Linux 6.1 以上；缺了哪样线路照常能用，见 `GET /api/engine` 的 `rtt`。默认 false；修改时省略
  表示保留原值。改这个开关会重启 Xray。
- 每位访客的 Shadowsocks 密钥和 SOCKS5 密码由访客的 `secret` 派生（SHA-256），不另存；访客换密钥后旧链接失效。
  SOCKS5 的用户名是访客的统计标签（`c<id>`）。
- 没有任何可用访客时这条线路照样监听，但谁也连不上：Shadowsocks 2022 多用户入口没有用户时只认服务器密钥，
  所以放一个占位用户，密钥由面板每次启动时随机生成的种子派生，同一次运行内不变；SOCKS5 没有账号时拒绝所有连接。
- `socks` 是空对象，没有可设的字段；`socks` 和 `shadowsocks` 缺了或放错线路都按参数块不符处理（400 `invalid`）。
- `host` 是链接里写的连接地址，留空用设置里的公共地址。

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/lines` | `{"lines": [Line], "firewall": "ufw" \| "firewalld" \| ""}`。列表里的每条 Line 多一个 `firewall`：`open`（防火墙放行了这个端口）、`closed`（ufw/firewalld 开着但没放行）、`unknown`（面板认不出防火墙）。顶层 `firewall` 为空表示没有开着的 ufw 或 firewalld |
| POST | `/api/lines/draft` | 请求 `{"protocol","region"}`，返回一个未保存、已填好默认值的 Line（含建议端口，无 `id`）。端口：REALITY 取 443，已有线路占用 443/tcp 时取随机高位空闲端口（443 只被别的程序占用时仍给 443，保存时腾出来）；XHTTP 取 8443、2053、2083、2087、2096 里第一个空闲的；Hysteria2 取 443/udp（空闲时），与 REALITY 的 443/tcp 互不影响；Naive 取 8443、9443 里第一个空闲的，不用 443；都被占用时取随机高位端口；转发、Shadowsocks 2022、SOCKS5 线路直接取随机高位空闲端口（Shadowsocks 2022 要求 TCP 和 UDP 都空闲），`forward.network` 默认 `tcp`，`shadowsocks.method` 默认 `2022-blake3-aes-128-gcm`，名称为 `SS2022 <端口>` / `SOCKS5 <端口>`。端口是否空闲按「端口号 + 传输层」判断，既不能被别的线路占用，也不能正被服务器上别的程序占用。REALITY 的 `publicKey` 留空，密钥对在保存时生成。`region` 可省略，是服务器所在地区：`jp` `kr` `hk` `tw` `sg` `us` `eu` `other`，REALITY 的 `serverName`/`target` 从该地区的合格站点（TLS 1.3、HTTP/2、X25519、证书有效且覆盖该域名、首页不跳转）里挑：握手延迟不超过最快者 1.5 倍的几个中随机取一个，当地都不可用时退回全球站点及其他地区的站点（`other` 直接在这些站点里挑）；热门伪装站（微软、苹果、Cloudflare 系、lovelive-anime.jp、speedtest.net、Discord）和放在公共 CDN 上的站点不会被选中；候选还要通过 Globalping 的大陆 DNS / HTTPS 校验（规则见 SPEC §2，结论缓存 3 天，这个请求最多为此多等 30 秒，整个请求不到一分钟）；省略时用设置里的 `serverRegion`，那也没有时按各地区站点的握手延迟判断最近的地区；Naive 的 `cover` 默认 `builtin`；一个可用站点都没有时两项留空。未知地区 400 `invalid`，`field` 为 `region` |
| POST | `/api/lines` | 请求为 Line（无 `id`）。REALITY 省略 `publicKey` 时后端生成一对密钥 |
| PUT | `/api/lines/{id}` | 整体更新。不能改 `protocol` |
| DELETE | `/api/lines/{id}` | 204 |
| POST | `/api/lines/{id}/enable` | 无请求体，启用线路，204。只改 `enabled`，不用先读出整条线路再 `PUT` 回去，不会盖掉别人同时做的修改；检查、应用 Xray 配置、Xray 拒绝时撤回（400 `field: line`）、502 都和只改了 `enabled` 的 `PUT` 一样，如没有 Caddy 时启用 Naive 线路 409 `field: protocol`、指向的 Naive 线路停用时启用 REALITY 线路 400 `field: reality.targetLineId`。已经启用时什么都不做（不重建配置，不记审计），仍 204。线路不存在 404 `not_found`（`message` 为 `not found`）。审计 `line.enable`。需要登录或可写令牌，只读令牌 403 |
| POST | `/api/lines/{id}/disable` | 停用线路，规则同上，审计 `line.disable`。有启用的 REALITY 线路指向这条 Naive 线路时 409 `conflict`，`field` 为 `enabled` |

线路端口的规则：
- 端口按「端口号 + 传输层」计：REALITY、XHTTP、Naive 用 TCP，Hysteria2 用 UDP，转发线路按它的 `forward.network`，Shadowsocks 2022 同时占 TCP 和 UDP，SOCKS5 只占 TCP。同一传输层上两条线路不能用同一个端口，否则 409 `conflict`，`field` 为 `port`；REALITY 在 443/tcp、Hysteria2 在 443/udp 可以并存。面板自身和 Xray API 的保留端口只占 TCP。
- 保存启用的线路时，端口若正被服务器上别的程序占用（按这条线路的传输层），409 `conflict`，
  `field` 为 `port`，`message` 写明是哪个端口；这条线路之前已在用的端口除外（那是面板自己的 Xray
  或 Caddy）。停用的线路不占端口，不检查。443 上的 REALITY 线路不做这项检查，按下面的规则腾出 443/tcp。
- REALITY 线路默认用 443，也可以用别的端口；一台服务器可以有多条 REALITY 线路，端口不同即可。
  在 443 以外的端口上跑一个冒充大网站的 TLS 服务比较显眼，更容易被识别，前端在“高级”里提示这一点。
- 保存后处于启用状态、端口为 443 的 REALITY 线路，在交给 Xray 之前先腾出 443/tcp：除面板自己
  和它的 Xray 以外，监听 443/tcp 的程序都会被停掉。属于 systemd 系统服务的执行
  `systemctl disable --now`（停止并取消开机自启），其他进程先发 SIGTERM，几秒内不退出再发 SIGKILL。
  停了什么记一条审计 `port.free`（对象 `443/tcp`，详情列出服务名或「进程名 (pid N)」）。
- 443/tcp 腾不出来时（占用者是 sshd 或 systemd 自己监听的套接字单元、看不到占用者、停止失败或
  停了仍被占用）不保存这次改动，返回 409 `conflict`，`field` 为 `port`，`message` 说明原因。

服务器防火墙：
- 新建或保存线路后，服务器上开着 ufw 或 firewalld 时，面板按线路的传输层放行它的端口（Hysteria2 和
  UDP 转发线路放 udp，Shadowsocks 2022 tcp、udp 各放一条，其余 tcp；SOCKS5 的 UDP 端口每次不同，面板不放行）：ufw 用 `ufw allow 端口/协议 comment mintyx`，firewalld 运行时和永久配置各加一次 `--add-port`。
  防火墙原本就放行了这个端口（比如管理员自己加过规则）时什么都不做。放行成功记审计 `firewall.open`
  （详情如 `8443/udp (ufw)`），失败记 `firewall.open.fail`，线路照常保存。
- 面板记下哪些规则是自己加的。改了端口（或转发线路改了传输层）、删掉线路时，只撤掉面板当初为它加的规则（`firewall.close`），
  管理员自己的规则不动。
- 两者都没开（比如用的是自己写的 nftables 规则，或者没有防火墙）时面板不碰防火墙，线路的 `firewall` 为
  `unknown`，前端在线路页提示「请自己放行 端口/协议」。
- 列表里的防火墙状态最多一分钟查一次。

## 访客

```jsonc
// Client
{
  "id": 1, "name": "我的手机", "disabled": "", // "" | "manual" | "quota" | "expired"
  "quotaBytes": 0, "expiresAt": null, "usedUp": 0, "usedDown": 0, "createdAt": "…",
  "quotaResetDay": 0,    // 0 = 流量不循环；1–31 = 每月这一天的 0 点清零（没有这一天的月份按月底）
  "nextResetAt": null,   // 下次清零的时刻；不循环时为 null
  "exitId": null,        // 这个访客自己的出口：在每条线路上都先于线路的出口；null 表示跟线路走
  "hasHy2Secret": false, // true：Hysteria2 线路用这个访客单独的密码，而不是 secret
  "lineIds": null,       // 可用线路：null 表示所有线路（包括以后新建的）；[] 表示这些线路都被删了，哪条也不能用
  "lastActiveAt": null   // 只读：最近一次统计到这个访客有流量的时刻；还没统计到过为 null（见下）
}
```
`secret`、单独的 Hysteria2 密码与订阅令牌不出现在列表里，只通过 share 接口的链接给出。

凭据（用于从别的面板原样搬访客，客户端不用重新导入）：
- `secret` 是访客的 UUID：VLESS 的 id，没有单独密码时也是 Hysteria2 / Naive 的密码。写入时可选：必须是
  UUID（统一存成小写），空着时新建随机生成、编辑保持不变。和别的访客重复 409 `conflict`，`field` 为 `secret`。
- `hy2Secret` 是 Hysteria2 单独的密码：不带或 `null` 保持不变，`""` 删掉（改回用 `secret`），其他值设成它；
  最多 128 个字符，不能有空白和控制字符，否则 400。和 `secret` 相同时按没有单独密码存。Hysteria2 只靠密码
  区分访客，所以任何两个访客在 Hysteria2 上实际用的密码不能相同，冲突 409 `conflict`，`field` 为
  `hy2Secret`（只改 `secret` 引起的冲突为 `secret`）。

可用线路：`lineIds` 不为 null 时，访客只出现在这些线路的入口里，分享链接和订阅也只有这些线路，其他线路
不出现在“缺少的线路”里。写入时 `[]` 和不存在的线路 id 是 400 `invalid`，`field` 为 `lineIds`；id 会去重并
排序。线路被删时从列表里去掉，列表删空了访客就哪条线路也用不了（不会变成所有线路）。远程线路（remote-lines）
本来就属于单个访客，不受这个列表影响。

按月循环：每月清零按设置里的 `timeZone` 计算 0 点。清零时用量归零，因超量停用的访客随即恢复，
审计日志记一条 `client.cycle-reset`（来源 IP 为空）。新设或改动重置日只确定周期起点，不会立刻清零。

最近活跃：面板每次统计流量（默认每 30 秒一次）时，上行或下行有增加的访客，`lastActiveAt` 更新为这次统计的
时刻，精度就是一次统计的间隔；写库失败、稍后重试时，记的仍是统计的时刻。手动清零流量前面板也会统计一次，
被清掉的那部分流量同样算作活跃。平时它和用量在同一次写库里更新，不额外写库；不看访问日志，也不记来源 IP。
`null` 表示面板还没统计到这个访客有过流量，不一定是从没用过：升级到有这个字段的版本之前就有的访客，和从
3x-ui 导入的访客一样，一开始都是 `null`，之后第一次有流量才开始记。清零流量、每月清零、停用、恢复和换密钥
都不会把它清空。这个字段只读，POST、PUT 里带了也会被忽略；只读令牌也能读到。老版本的面板没有这个字段。

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/clients` | `{"clients": [Client]}` |
| POST | `/api/clients` | 请求 `{"name","quotaBytes","expiresAt","quotaResetDay","exitId","lineIds","secret","hy2Secret"}`（`lineIds` 和后两项可省略，见上），后端生成订阅令牌，没给 `secret` 时也生成密钥。`exitId` 不存在或出口链有问题为 400（`field` 为 `exitId`）；Xray 拒绝这个出口时不保存，同样 400 |
| PUT | `/api/clients/{id}` | 请求同上，整体替换：不带 `exitId`、`lineIds` 等于设为 `null`（`lineIds` 为 null 就是所有线路）；不带 `secret`、`hy2Secret` 则保持不变 |
| DELETE | `/api/clients/{id}` | 204 |
| POST | `/api/clients/{id}/disable` | 手动停用 |
| POST | `/api/clients/{id}/enable` | 解除手动停用。超限或到期的停用由续期、重置流量自动解除 |
| POST | `/api/clients/{id}/reset-traffic` | 用量清零 |
| POST | `/api/clients/{id}/rotate` | 换新密钥和订阅令牌，并删掉单独的 Hysteria2 密码，旧链接立即失效 |
| GET | `/api/clients/{id}/share` | 见下 |

```jsonc
// GET /api/clients/{id}/share
{
  "subscriptions": [
    {"format": "links",  "url": "https://host/sub/<token>",
     "omitted": [{"lineId": 2, "lineName": "…", "reason": "…"}]},
    {"format": "mihomo", "url": "https://host/sub/<token>?format=mihomo",
     "omitted": [{"lineId": 2, "lineName": "…", "reason": "…"}]},
    {"format": "myntra", "url": "https://host/sub/<token>?format=myntra", "omitted": []}
  ],
  "links": [{"lineId": 1, "lineName": "东京直连", "uri": "vless://…"}]
}
```
二维码由前端根据 `uri` 与 `url` 生成。

### 合并其他服务器的线路

访客在其他服务器上的线路，用那台服务器给这位访客的分享链接添加，之后出现在这位访客的订阅里
（本机线路在前）。只改订阅，不改 Xray 配置，不会重启 Xray；面板不连接这些服务器。

```jsonc
// RemoteLine
{
  "id": 7, "name": "首尔", "createdAt": "…",
  "summary": { /* 同 Exit 的 summary，不含任何密钥 */ }
}
```

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/clients/{id}/remote-lines` | `{"remoteLines": [RemoteLine]}`，按添加顺序。访客不存在时 404 |
| POST | `/api/clients/{id}/remote-lines` | 请求 `{"name","link"}`，201 RemoteLine。`name` 为空时取链接 `#` 后的备注，再没有就用“协议 地址”。只接受 `vless://`（`type=raw`/`tcp` 配 `security=reality`，或 `type=xhttp` 配 `security=tls`，`encryption=none`）和 `hysteria2://`；证书指纹（`pcs`、`vcn`、`pinSHA256`）、`pqv`、`xtls-rprx-vision-udp443` 不是每种订阅格式都能表达，一律拒绝。错误为 400 `invalid`，`field` 为 `link.<部分>`（如 `link.scheme`、`link.pcs`）；链接其实是本面板自己的线路时 `field` 为 `link`。每位访客最多 32 条 |
| PUT | `/api/clients/{id}/remote-lines/{rid}` | 请求同上；`link` 为空表示保留原链接 |
| DELETE | `/api/clients/{id}/remote-lines/{rid}` | 204 |

`{rid}` 不属于这位访客时 404。删除访客时一并删除。更换访客密钥（rotate）不影响这些链接，
那边的服务器换了密钥要删掉重加。审计动作为 `client.remote-line.create` / `update` / `delete`，
`target` 是访客名，`detail` 是线路名、协议与地址。

## 出口与走向

出口是另一台代理服务器，线路的流量可以经它（或一串出口）出网：线路 → 出口 A → 出口 B → 互联网。出口有三种来源：分享链接（也可以是整段 WireGuard 配置文件）、手填的 WireGuard，以及 freedom（不经别的服务器，从本机另一张网卡或另一个地址出去）。三种都能接在出口链里，也都能在分流规则和访客出口里选。

```jsonc
// Exit
{
  "id": 3, "name": "首尔落地", "region": "kr",   // region: "" 或地区代码
  "nextId": null,                                 // 下一跳出口，null 表示从这里出网
  "createdAt": "…",
  "summary": {                                    // 从链接读出的概要，不含任何密钥
    "protocol": "vless",       // vless | trojan | shadowsocks | socks | hysteria2 | wireguard | freedom
    "host": "198.51.100.8", "port": 443,   // freedom 为 "" 和 0
    "network": "raw",          // vless/trojan：raw | xhttp | ws | grpc；其余为空
    "security": "reality",     // none | tls | reality
    "serverName": "www.samsung.com", "flow": "xtls-rprx-vision", "method": "",
    "auth": false,             // socks 带用户名
    "obfs": false,             // hysteria2 salamander
    "pinned": false,           // 固定了证书指纹
    "plaintext": false,        // 本机到出口之间不加密
    "udp": false,              // 走 UDP（hysteria2、wireguard）
    // 只有 wireguard 出口有：
    "wireguard": { "addresses": ["172.16.0.2/32"], "peerPublicKey": "…", "preSharedKey": false,
                   "reserved": [1, 2, 3], "mtu": 1280, "keepAlive": 0,
                   "endpointName": "engage.cloudflareclient.com" },  // 填的是域名时保留原名，host 是保存时解析出的 IP
    // 只有 freedom 出口有：
    "freedom": { "sendThrough": "", "interface": "warp0", "domainStrategy": "UseIPv4" }
  },
  // 本机连这个出口时的 TCP 选项，全为 0 / false / "" 表示交给 Xray 和系统
  "sockopt": { "tcpFastOpen": false, "keepAliveIdle": 0, "keepAliveInterval": 0, "congestion": "", "sendRtt": false }
}
```

创建和修改出口的请求：

```jsonc
{
  "name": "", "region": "",
  // 下面三项最多给一项；创建时必须给一项，修改时都不给表示保留原参数
  "link": "vless://…",          // 分享链接（vless/trojan/ss/socks5/hysteria2/wireguard），或以 [Interface] 开头的 WireGuard 配置文件
  "wireguard": {
    "privateKey": "…",          // 修改 WireGuard 出口时 "" 表示保留原私钥
    "preSharedKey": "…",        // 可选；修改时不给（或 null）表示保留，"" 表示去掉
    "addresses": ["172.16.0.2/32"],  // 只填 IPv4 也可以；不带前缀的地址按 /32、/128
    "peerPublicKey": "…",
    "endpoint": "162.159.192.1:2408",  // 域名会在保存时解析成 IP 存下（优先 IPv4），解析不了为 400
    "reserved": [1, 2, 3],      // 可选，连 Cloudflare WARP 时需要
    "mtu": 0, "keepAlive": 0    // 0 表示 Xray 默认（MTU 1420）/ 不发保活
  },
  "freedom": { "interface": "warp0", "sendThrough": "", "domainStrategy": "" },  // 都可选；domainStrategy 取 Xray freedom 的值（AsIs、UseIPv4、ForceIPv4…）
  // 可选，调优用；不给（或 null）表示保留原值（创建时为全默认）
  "sockopt": {
    "tcpFastOpen": true,
    "keepAliveIdle": 30,        // 秒，0 表示系统默认，最大 32767
    "keepAliveInterval": 10,    // 同上
    "congestion": "bbr",        // "" | bbr | cubic | reno；内核没有这个算法时连这个出口会全部失败
    "sendRtt": true             // 告诉它访客有多远，只有 Shadowsocks 2022 出口能开；省略表示保留原值
  }
}
```

`sockopt` 只在本机直接用 TCP 连这个出口时写进 Xray 的 `streamSettings.sockopt`（`tcpFastOpen`、
`tcpKeepAliveIdle`、`tcpKeepAliveInterval`、`tcpcongestion`）。hysteria2 和 wireguard 走 UDP，给了非默认值为
400 `invalid`，`field` 为 `sockopt`；换成这两种链接时原有的选项被清掉。出口作为链里的后一跳时，连接走前一个出口，
Xray 不看这些选项，所以只在它被直接连时生效。值不对为 400，`field` 为 `sockopt.<字段>`。

`sockopt.sendRtt` 和那台服务器上线路的 `shadowsocks.matchRtt` 是一对：打开后，本机把每个访客的延迟放进发给它的
请求里，协议不变，不认识的服务器会跳过，所以只在它是自己的服务器时才有用。只有加密方式以 `2022-` 开头的
shadowsocks 出口能开，给别的出口为 400 `invalid`，`field` 为 `sockopt.sendRtt`；换成别的链接时自动关掉。
从 REALITY 和 Naive 线路进来的访客带得上，从 Hysteria2 和 XHTTP 线路进来的带不上。出口后面还接着别的出口，或者它
自己是后一跳时，开着也不带。

WireGuard 出口在 Xray 里是 `wireguard` outbound，带 `noKernelTun: true`（不改本机路由），对端 `allowedIPs` 固定为全部地址；本机地址全是 IPv4 时 `domainStrategy` 为 `ForceIPv4`。开着“只用 IPv4”时，没选 `domainStrategy` 的 freedom 出口和所有 WireGuard 出口都用 `ForceIPv4`。freedom（包括 `direct`）的 `domainStrategy` 写在 `streamSettings.sockopt` 里：Xray 已弃用 freedom 的 `settings.domainStrategy`。

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/exits` | `{"exits": [Exit]}` |
| POST | `/api/exits/parse` | 请求 `{"link"}`（链接或 WireGuard 配置文件），返回 `{"name","summary"}`：只预览，不保存，也不解析域名 |
| POST | `/api/exits` | 请求见上，201 Exit。`name` 为空时取链接 `#` 后的备注，再没有就用“协议 地址”（freedom 用网卡名或源地址，都没有为 `FREEDOM direct`）。链接错误为 400 `invalid`，`field` 为 `link.<部分>`（如 `link.pbk`、`link.scheme`，配置文件里的错误如 `link.publicKey`）；手填的错误为 `wireguard.<字段>` 或 `freedom.<字段>`；三项给了不止一项或一项都没给时 `field` 为 `link`；指向本面板自己的线路时 `field` 为给的那一项。新出口不接线，不会重启 Xray |
| PUT | `/api/exits/{id}` | 请求同上；三项都不给表示保留原参数。Xray 拒绝新参数或新的 `sockopt` 时整次修改回滚，400 的 `field` 为给的那一项（只改了 `sockopt` 时为 `sockopt`） |
| POST | `/api/exits/{id}/copy` | 在服务器端复制一份（含密钥），名称加“ (2)”，不接线。同一台服务器既当终点又当中间跳时用 |
| DELETE | `/api/exits/{id}` | 204。还有线路、出口、访客、分流规则或兜底出口用它时 409 `conflict`（`field` 为 `exit`，`message` 列出引用者），带 `?unlink=1` 才删除：线路和出口改为直接出网，访客改为跟线路走，兜底改回直连，指向它的规则被**停用**并改成直连（而不是让它的流量悄悄直连出去） |
| GET | `/api/routing` | `{"lines":[{"id","exitId"}],"exits":[{"id","nextId"}]}` |
| PUT | `/api/routing` | 请求同上，只需列出要改的项，`null` 表示直接出网；一次请求只重启一次 Xray，返回全部走向。未知 id、同一项列两次、成环（`message` 写出环路）或超过 4 跳为 400 `invalid`，`field` 如 `exits[0].nextId` |
| GET | `/api/exits/latency` | `{"refreshing": bool, "exits": [{"id","rttMs","measuredAt","unmeasured","error"}]}`。立即返回缓存（60 秒有效），过期时在后台刷新。`rttMs` 是从本机到出口的 TCP 握手时间；`unmeasured` 为 `udp`（hysteria2、wireguard）、`local`（freedom，从本机直接出去）或 `inner`（只在别的出口后面用到，本机不直接连它），这几种不测 |
| POST | `/api/exits/latency` | 立即重测，同上；两次之间至少隔 30 秒，否则 429 |
| GET | `/api/graph/layout` | `{"positions": {"<节点 id>": {"x","y"}}}`：线路图上的节点位置 |
| PUT | `/api/graph/layout` | 请求同上，204 |

生成的 Xray 配置：每个不同的出口路径前缀一个出站（标签 `via-3`、`via-3-7`），后一跳用
`streamSettings.sockopt.dialerProxy` 经前一跳连接；每条接了出口的线路一条路由规则，排在内网地址
拦截规则之后。有接线的出口时路由改用 `IPOnDemand`，让拦截规则先解析域名，指向内网地址的域名也在本机入口处拦下。路由规则看的是访客请求的域名或嗅探到的域名，和真正连接的地址可能不同，所以 `direct` 和访客从本机出网的 freedom 出口还用 `finalRules` 在连接时按真实地址再拦一次内网地址。只有接在启用线路上的出口会写进配置，所以没接线的出口增删改都不会重启 Xray。
出口不通时流量直接失败，不会改走直连。

### 分流规则

规则按顺序决定流量去哪，第一条全部条件都满足的规则生效。整体顺序：Xray API → 内网地址拦截 →
[流量规则](#流量规则)里的拦截（大陆、BT、IPv6）→ 分流规则（按 `position`）→ 访客自己的出口 →
线路的出口 → 兜底出口。

```jsonc
// Rule
{
  "id": 1, "name": "AI 网站", "enabled": true,
  "clientIds": null,          // null = 所有访客；[3, 5] = 只限这些访客；[] = 限定的访客都已删除，不匹配任何人
  "lineIds": null,            // 同上，按流量进来的线路
  "domains": ["geosite:openai", "domain:claude.ai"], // geosite: | domain:（含子域名）| full: | regexp:；只写域名按 domain: 存
  "ips": ["geoip:telegram", "203.0.113.0/24"],     // 目标：IP、CIDR、geoip:（可写 geoip:!cn）
  "network": "",              // "" | "tcp" | "udp" | "tcp,udp"
  "protocols": [],            // 嗅探到的协议：http | tls | quic | bittorrent
  "sources": [],              // 访客的来源 IP 或 CIDR；Naive 线路上来源总是 127.0.0.1
  "action": "exit",           // direct | block | exit
  "exitId": 3,                // action 为 exit 时的第一个出口，其余为 null
  "createdAt": "…"
}
```

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/rules` | `{"rules": [Rule], "fallbackExitId": null}`，按生效顺序 |
| POST | `/api/rules` | 请求 Rule 去掉 `id`、`createdAt`，201 Rule，排在最后。`enabled` 不带默认开。至少要有一个条件（`clientIds`、`lineIds` 不为 null 也算），否则 400 `field: match`；`clientIds`/`lineIds` 传 `[]`、写了不存在的 id、域名/IP 格式错（含正则编译不过）、每个列表超过 1000 条，都是 400，`field` 为对应字段。条目会去空白、去重、小写化，CIDR 规整成网络地址 |
| PUT | `/api/rules/{id}` | 请求同上，整体替换；`enabled` 不带表示不变 |
| DELETE | `/api/rules/{id}` | 204 |
| PUT | `/api/rules/order` | 请求 `{"ids": [3, 1, 2]}`，必须恰好列出每条规则一次，否则 400 `field: ids`；返回同 GET |
| PUT | `/api/rules/fallback` | 请求 `{"exitId": 3}` 或 `{"exitId": null}`（直连）；返回同 GET。没被规则、访客、线路认领的流量走它 |

保存规则、调整顺序、改兜底出口和访客出口时，Xray 先用 `xray run -test` 检查新配置；Xray 拒绝时
store 回到原样，返回 400 `invalid`（规则为 `field: rule`，顺序为 `ids`，兜底和访客为 `exitId`），`message` 带 Xray 的原话。

生成的 Xray 配置：规则的条件写在同一条路由规则里（同时满足）；访客限定用 `user`（访客的统计标签
`c<id>`），线路限定用 `inboundTag`（`line-<id>`），来源用 `source`；去向是 `direct`、`block` 或出口链
`via-…`。访客出口是 `{"user": ["c<id>"], "outboundTag": "via-…"}`，兜底是 `{"network": "tcp,udp", "outboundTag": "via-…"}`。
只要有任何规则、访客出口、线路出口或兜底，路由就用 `IPOnDemand`，内网拦截对域名同样有效。

## 订阅（公开，不需登录）

`GET /sub/{token}`，可选 `?format=links|mihomo|myntra`，默认 `links`。
响应带 `Subscription-Userinfo` 头。令牌不存在时 404，响应体为空。

内容是本机已启用且可用的线路，后面接着这位访客合并的其他服务器线路（见上）。停用的访客得到一份空订阅。

- Shadowsocks 2022 和 SOCKS5 线路不进任何格式的订阅，只在分享接口的 `links` 里：
  `ss://<method>:<百分号编码的 服务器密钥:访客密钥>@<host>:<port>#<名称>`（SIP002，用户信息不做 base64），
  `socks5://<统计标签>:<密码>@<host>:<port>#<名称>`。两种都能直接粘贴成出口（见「出口与走向」）。
- `links`：每条线路一个分享链接，换行分隔后整体 base64。Naive 线路的链接是 `naive+https://<统计标签>:<密钥>@<domain>:<port>#<名称>`。其他服务器的线路按存下的参数重新生成链接，名称用面板里的名称。
- `mihomo`：`proxies` 列出全部线路（Naive 线路除外，mihomo 不支持它；分享接口的 `omitted` 里注明），名称重复时加 “ (2)”。代理组 `Proxy`（`select`）列出全部线路和 `DIRECT`，
  规则只有 `MATCH,Proxy`。合并了其他服务器的线路、且总共不止一条时，再加一个组：

  ```yaml
  - name: Load Balance
    type: load-balance
    strategy: consistent-hashing   # 同一目标（域名按主域）固定走同一条线路
    url: https://www.gstatic.com/generate_204   # 健康检查由客户端发起
    interval: 300
    proxies: [全部线路]
  ```
  并把 `Load Balance` 放在 `Proxy` 组的第一项，客户端默认就用它。
- `myntra`：给 [Myntra](https://github.com/Link2theWorld/Myntra)（内核支持 `type: naive`）用，和 `mihomo` 相同，
  只是 Naive 线路也列出来：

  ```yaml
  - name: 东京 Naive
    type: naive
    server: 203.0.113.7    # 和本机一条能配对的 Hysteria2 线路的 server 相同；没有时为 Naive 的域名
    port: 8443
    username: c7           # 访客的统计标签
    password: <访客密钥>
    sni: n.example.com     # Naive 线路的域名
  ```
  Myntra 把同一个 `server`、名字里有相同词的 Hysteria2 节点配给 Naive 节点承载 UDP，所以 Naive 节点的
  `server` 写成这位访客能用的本机 Hysteria2 线路的地址（都是 IP 或都是域名），证书校验靠 `sni`。只挑确定
  也能连到这条 Naive 线路的 Hysteria2 线路：Naive 线路 `listen` 为空（监听所有地址）时取第一条；Naive 线路
  只监听一个地址时，只取 `listen` 与它相同的 Hysteria2 线路，没有就用 Naive 的域名、不配对。
  Naive 节点没有 `udp` 字段。Myntra 自己会建名为 `Myntra` 的组、用内置节点替换名为 `Myntra UDP` 的节点，
  所以这个格式里叫这两个名字的线路也加 “ (2)”。分享接口只在这位访客有启用的 Naive 线路时列出这个格式。

## 引擎与状态

| 方法 | 路径 | 响应 |
|---|---|---|
| GET | `/api/engine` | `{"running": bool, "pid": int, "startedAt": string \| null, "lastExit": string, "restarts": int, "recentRestarts": int, "version": string, "binaryFound": bool, "naive": Naive \| null, "rtt": Rtt}`。`naive` 是承接 Naive 线路的 Caddy，字段与外层相同（不含 `naive`）；它只在有启用的 Naive 线路时运行，所以 `running: false` 是常态。面板不带 Caddy 运行时为 null |
| POST | `/api/engine/restart` | 204 |
| GET | `/api/engine/logs` | `{"lines": [string]}`，最近若干行 |
| GET | `/api/status` | `{"panelStartedAt", "lineCount", "clientCount", "activeClientCount", "totalUp", "totalDown"}` |

`restarts` 是面板启动以来意外退出后自动重启的次数，手动重启和改配置引起的重启不算；`recentRestarts` 是其中
最近 60 分钟内的次数，`naive` 里两个字段的含义相同。进程一直起不来时 `restarts` 会越积越多，`recentRestarts`
能分清是正在反复崩溃还是很久以前出过事：Myntra 客户端在它达到 3 时显示为「频繁重启」。服务器本身的资源见「主机检查」。

`rtt` 说明 `shadowsocks.matchRtt` 和 `sockopt.sendRtt` 在这台服务器上能不能起作用：

```jsonc
// Rtt
{
  "xray": true,            // 本机的 Xray 是会这个的（Mintyx 构建的）；false 时两个开关都不起作用
  "caddy": true,           // Caddy 也是；false 时从 Naive 线路进来的访客带不上
  "wanted": true,          // 有启用的线路开着 matchRtt；下面几项只在这时有内容
  "interfaces": ["eth0"],  // 内核里的那部分装在哪些网卡上
  "problem": "",           // "" | "unsupported"（要 Linux 6.1 以上）| "interface"（去有些网站不走以太网卡）|
                           // "conflict"（别的程序也在管网卡，比如限速的，挡住了它；或者网站的回应从另一块网卡进来）| "refused"（内核没有接受）
  "detail": "",            // 系统给出的原文，排查用
  "connections": 128       // 打开以来对齐了多少条连接
}
```
`problem` 不为空而 `interfaces` 也不为空时，从列出的网卡去的网站正常，只有别的网站照旧。

## 连通性检测与告警

从中国大陆境内的 Globalping 探测点检查服务器 IP 与各线路端口是否可达，状态变化时
用管理员自己的 SMTP 服务器发邮件。默认关闭。开启后面板只主动连接
`api.globalping.io` 和所填的 SMTP 服务器。挑选 REALITY 伪装站时的大陆校验也连接
`api.globalping.io`，不受这个开关影响。

```jsonc
// ReachConfig
{
  "enabled": false,
  "intervalMinutes": 30,   // 10–1440。线路多时实际间隔会自动拉长，见下
  "confirmRounds": 2,      // 1–10，异常和恢复都要连续几轮才算数
  "smtp": {
    "host": "", "port": 587, "security": "starttls", // "starttls" | "tls" | "none"
    "username": "",          // 空表示不登录
    "password": "",          // 只写：响应里没有这个字段
    "passwordSet": false,    // 只读：是否已存有密码
    "from": "", "to": ""     // to 可用逗号分隔多个地址
  },
  "hostAlerts": false      // 主机资源提醒，见「主机检查」；与 enabled 互不影响
}
```
`smtp.host` 为空表示不发邮件，此时 `from`、`to` 可以留空。两种提醒共用这份 SMTP 设置。

```jsonc
// ReachStatus
{
  "enabled": true,
  "configured": true,      // false：有已启用的线路没有可测的地址，需要先填「公共地址」
  "running": false,        // 是否正有一轮检测在进行
  "lastCheckAt": "…",      // 可为 null
  "nextCheckAt": "…",      // 可为 null（未开启或没有可测线路）
  "lastError": "",         // "" | "rate_limited" | "too_many_lines" | "probe_failed"
  "lastErrorDetail": "",   // 英文原始错误，仅供排查
  "alertError": "",        // 最近一次告警邮件的 SMTP 错误；发出后清空
  "targets": [{
    "lineId": 1, "lineName": "东京直连", "protocol": "vless-reality",
    "host": "vps.example.com", "port": 443,
    "ipOnly": false,       // true：UDP 线路，只测了 IP，没测端口
    "verdict": "ok",       // 已确认的结论："ok" | "port_blocked" | "ip_blocked" | "down" | "unknown"
    "since": "…",          // 该结论确认的时间，可为 null
    "lastResult": "ok",    // 最近一轮单独的结论，取值同 verdict；从未检测过为 ""
    "chinaReached": 5, "chinaAnswered": 5,     // 大陆探测点：连上的 / 有结果的
    "controlReached": 3, "controlAnswered": 3  // 对照探测点（大陆以外）
  }]
}
```
`targets` 只含已启用且有地址可测的线路；测的是分享链接里的那个地址和端口。

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/reach/config` | ReachConfig |
| PUT | `/api/reach/config` | 整体更新，返回 ReachConfig。省略 `hostAlerts` 表示保留已存的值（不认识它的旧客户端只发其余字段）；`smtp.password` 为空表示保留已存的密码；`username` 为空则清除密码；改了 `host` 或 `username` 必须重新填写密码，否则 400 `invalid`（`field` 为 `smtp.password`）。出错字段形如 `intervalMinutes`、`smtp.host` |
| GET | `/api/reach/status` | ReachStatus |
| POST | `/api/reach/check` | 立即检测一轮，结束后返回 ReachStatus（可能要等几十秒）。未开启、没有可测线路或已有一轮在进行时 409 `conflict`；距上一轮不足 1 分钟或 Globalping 的限流尚未重置时 429 `rate_limited`，并带 `Retry-After`（秒） |
| POST | `/api/reach/test-email` | 请求为 ReachConfig 里的 `smtp` 对象，用它发一封测试邮件，不保存。密码规则同上。返回 `{"sent": bool, "error": "SMTP 报错原文，成功时为空"}`，发信失败也是 200 |

结论的判定：每轮对每个地址做一次 ICMP ping，对每个 TCP 端口做一次 TCP ping，
都由同一批探测点执行（5 个大陆探测点加日本、美国、德国各 1 个对照点）。一组探测点
至少 2 个有结果、且严格过半一致才算数，否则该组视为没有结论。

- `ok`：大陆探测点能连上该端口。
- `port_blocked`：大陆连不上该端口，对照点能连上，且不足以认定整个 IP 不通。
- `ip_blocked`：大陆连不上该端口，对照点能连上，并且大陆没有任何一种测法能通，
  同时 ping 也被挡住（对照点 ping 得通、大陆 ping 不通），或者至少两个端口都是
  这种情况。单独一个端口不通不会判成 IP 被墙，因为只封端口的情况确实存在。
- `down`：对照点也连不上该端口。
- `unknown`：以上都无法确定，包括接口报错和被限流。

UDP 线路（Hysteria2）只按 IP 判定：大陆有任一种测法能通即 `ok`，按上面的条件
认定 IP 不通即 `ip_blocked`；同一地址的 TCP 线路在对照点全都不通、ping 也不通时为 `down`。
服务器不回应 ping 且没有 TCP 线路可参照时为 `unknown`。

Globalping 对匿名调用按来源 IP 限制每小时 250 次测试，一次测量每个探测点算一次，
即每次测量 8 次。一轮的测量数是「地址数 + TCP 端口数」，最多 12 次测量（96 次测试），
超出的线路本轮为 `unknown`，`lastError` 为 `too_many_lines`。定时检测每小时最多用
100 次测试，间隔太短时自动拉长到满足这个预算为止，其余额度留给手动检测。
收到限流响应后，下一轮不早于接口给出的重置时间。

`action` 取值：`reach.configure`（`detail` 是改动的字段名，如 `enabled, smtp.password`；开关主机资源提醒时有 `hostAlerts`）、
`reach.check`、`reach.test_email`。

## 攻击记录

面板从本机日志里认出针对服务器的攻击，按来源 IP 汇总：sshd 的日志（经 systemd journal
读取）和 Xray 的输出。只读本机日志，不联网。通过密钥登录成功过的 IP 视为管理员自己，
不记录。来源在最后一次出现 30 天后删除；另外最多保留最近出现的 10000 个来源（管理员自己的地址不算在内），
超出时删掉最久没出现的，不让轮换地址的扫描把数据库撑大；打开数据库时（包括从旧版本升级）也先裁到这个数。
每天的次数统计（`daily`）不受影响。

攻击类型 `kind`：`ssh_login`（对存在的账号尝试登录）、`ssh_invalid_user`（用不存在的
用户名尝试登录）、`ssh_scan`（连上 SSH 端口但没到登录这一步）、`line_probe`（连到线路
端口但握手不对）、`line_bad_auth`（协议正确但凭证无效）。sshd 对同一条连接会写多行日志，
一条连接只算一次。

归属地查询默认关闭。开启后面板用 RDAP 向 IANA（`data.iana.org`）和各地区互联网注册
机构查询每个来源 IP 的注册国家、网络名称和举报邮箱，对方会看到被查询的 IP。

```jsonc
// AttackSummary
{
  "sources": 87, "hits": 34000, "retentionDays": 30,
  "kinds":     [{"kind": "ssh_login", "hits": 6728, "sources": 35}],
  "countries": [{"country": "NL", "sources": 15, "hits": 4180}],   // 只统计已查到归属的来源，最多 12 项
  "networks":  [{"network": "Example B.V.", "country": "NL", "abuseEmail": "abuse@example.nl", "sources": 15, "hits": 4180}], // 最多 10 项
  "daily":     [{"day": "2026-11-21", "hits": {"ssh_login": 120}}], // 最近 14 个 UTC 日期，从早到晚，没有攻击的日期也在
  "lookup": {
    "enabled": false, "lookedUp": 0, "pending": 87,
    "error": "",          // 最近一次查询的英文错误，成功后清空
    "pausedUntil": null   // 被注册机构限流时，暂停到这个时间
  },
  "sshLog": "ok"          // "starting"（还没读过）| "ok" | "unavailable"（本机没有 systemd journal）| "error"
}

// Attacker
{
  "ip": "203.0.113.5", "firstAt": "…", "lastAt": "…", "hits": 12,
  "kinds": [{"kind": "ssh_login", "hits": 12, "firstAt": "…", "lastAt": "…"}],
  "lookedUp": true,       // false：还没查，或没查到
  "lookupError": "",      // "" | "not_found" | "error"
  "country": "NL",        // 注册地，不一定是机器所在地。两位国家代码；注册机构只给了文字时为原文；可为 ""
  "network": "Example B.V.", "netRange": "203.0.113.0/24",
  "abuseEmail": "abuse@example.nl", "registry": "RIPE NCC"
}
```

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/attacks/summary` | AttackSummary |
| GET | `/api/attacks?kind=&country=&limit=&offset=` | `{"attackers": [Attacker], "total": n}`，最近出现的在前。`kind`、`country` 可省略；`limit` 1–200，默认 50。未知的 `kind` 400 `invalid` |
| GET | `/api/attacks/{ip}/report` | 给该来源所属网络的举报信草稿：`{"ip","to","network","subject","body"}`，英文。`to` 是举报邮箱，没查到时为 `""`。面板不发信，由管理员用自己的邮箱发出。没有这个来源时 404 |
| DELETE | `/api/attacks` | 清空全部记录，204 |
| GET | `/api/attacks/config` | `{"lookup": bool}` |
| PUT | `/api/attacks/config` | 请求与响应同上 |

## 审计日志

`GET /api/audit?limit=50&before=<id>` → `{"entries": [{"id","at","action","target","detail","remoteIp","actor","count","lastAt"}]}`，新的在前。
`actor` 是谁做的：`""` 为用密码登录面板的管理员，`key:名称` 为用这把登录钥匙登录的会话，`token:名称` 为用这个
API 令牌的脚本。

- 连续几条一模一样的记录（`action`、`target`、`detail`、`remoteIp`、`actor` 都相同）只存一条：`count` 是次数，
  `at` 是第一次，`lastAt` 是最后一次。从第一次起超过 1 小时再出现就另起一条。只出现一次的 `count` 为 1，
  `lastAt` 等于 `at`。
- 日志有上限：登录失败和被拒绝的令牌调用（`login.fail`、`token.refused`）保留最新的 10000 条，其余记录另外
  保留最新的 100000 条，超出时删掉最旧的；打开数据库时（包括从旧版本升级）也先裁到这个数。两者分开算，
  外人大量试密码也挤不掉管理员做过的改动。

每个改动状态的管理请求、每次登录成功与失败都记一条。`action` 是稳定的英文标识
（如 `line.create`、`line.enable`、`line.disable`、`client.rotate`、`login.fail`、`exit.create`、`routing.update`、`settings.traffic`、
`rule.create`、`rule.update`、`rule.delete`、`rule.reorder`、`rule.fallback`、`totp.enable`、`totp.disable`、
`token.create`、`token.revoke`、`token.refused`、`api.call`、`firewall.open`、`firewall.close`），`target` 是对象名称，
面板自己做的改动来源 IP 为空，如 `line.cover-switch`（定期复查后自动更换 REALITY 伪装站，`detail` 形如 `旧站 → 新站: 原因`），

前端负责把 `action` 翻译成界面语言。密码、密钥、令牌不得写入 `detail`。`login.fail` 的 `target` 只在输入的用户名
就是管理员的用户名时才是它，否则为空、`detail` 为 `unknown user name`：输错框的密码不会进日志。

## 设置

`GET /api/settings` / `PUT /api/settings`：
`{"publicHost": "客户端连接用的域名或 IP", "subscriptionBaseUrl": "订阅地址前缀，空则按请求推断", "timeZone": "Asia/Seoul", "serverRegion": ""}`

`timeZone` 是 IANA 时区名，默认 `Asia/Seoul`，决定按月清零流量的 0 点。PUT 时可以不带这个字段，
不带就保留原值。改时区时，所有按月循环的访客把周期起点移到新时区的 0 点，不额外清零。

`serverRegion` 是本机所在地区（`""` 或地区代码），显示在线路图上，也是新建线路草稿的默认地区。
PUT 时同样可以不带。

### 流量规则

`GET /api/settings/traffic` / `PUT /api/settings/traffic`：

```json
{"blockChina": false, "blockBitTorrent": true, "blockIPv6": true, "ipv4Only": true,
 "dnsServers": ["https+local://1.1.1.1/dns-query", "https+local://8.8.8.8/dns-query"],
 "defaultDnsServers": ["https+local://1.1.1.1/dns-query", "https+local://8.8.8.8/dns-query"]}
```

对所有线路生效。从没保存过时 GET 返回上面的默认值：除了 `blockChina` 全开。
这一版之前已经在用、又没保存过流量规则的面板，升级时会把原来的默认值（`blockChina` 也开着）存下来，行为不变。PUT 整体替换，`defaultDnsServers` 只读、PUT 时忽略。

- `blockChina`：拦截 `geosite:cn`、`geoip:cn`（两条规则），需要 Xray 读得到 geo 文件（见面板的 `-geo-dir`）。
- `blockBitTorrent`：拦截嗅探出的 BitTorrent。
- `blockIPv6`：拦截所有 IPv6 目标（`::/0`）。
- `ipv4Only`：`direct` 和所有出口用 `ForceIPv4`，并生成 `dns` 段（`dnsServers`，`queryStrategy: UseIPv4`）。
  开着时 `dnsServers` 至少一个。

`dnsServers` 每项是 IP 地址、`localhost`，或 `https://`、`https+local://`、`tcp://`、`tcp+local://`、`quic+local://`
开头的地址；空白项去掉，最多 8 个，不能重复，否则 400 `invalid`，`field` 为 `dnsServers`。
Xray 不接受新规则时（例如缺 geo 文件）不保存，400 `invalid`，`field` 为 `traffic`。

所有线路的入站都开着流量嗅探（`http`、`tls`、`quic`，`routeOnly`），拦截规则排在私有地址拦截之后、线路出口之前。

### 连接超时

`GET /api/settings/connection` / `PUT /api/settings/connection`：

```json
{"connIdle": 0, "handshake": 0, "defaultConnIdle": 180, "defaultHandshake": 4}
```

写进 Xray 的 `policy.levels.0`，对所有线路生效。`0` 表示用旁边的默认值；`default*` 只读、PUT 时忽略。

- `connIdle`：连接空闲多少秒后断开。`0`，或 10–86400。
- `handshake`：新连接要在多少秒内完成握手。`0`，或 1–60；为 `0` 时配置里不写这一项，用 Xray 自己的默认值。

超出范围为 400 `invalid`，`field` 为该字段。保存后 Xray 重启一次；Xray 不接受时不保存，400 `invalid`，
`field` 为 `connection`。审计动作为 `settings.connection`，`detail` 写出改前改后的值。

## 主机检查

`GET /api/host/ssh` → `{"passwordLogin": "on" | "off" | "unknown"}`

面板所在服务器的 sshd 是否还接受密码登录。后端执行 `sshd -T` 读取生效配置：
`PasswordAuthentication` 为 yes，或 `KbdInteractiveAuthentication` 为 yes 且启用了 PAM，
即为 `on`。不是 Linux、找不到 sshd、无权执行或输出无法识别时为 `unknown`。
结果缓存一分钟；sshd 的原始输出不会返回给前端。前端只在 `on` 时提醒改用密钥登录。

`GET /api/host/health` → HostHealth

```jsonc
// HostHealth
{
  "uptimeSec": 1234567,              // 开机以来的秒数
  "load": [0.12, 0.08, 0.05],        // 1、5、15 分钟平均负载
  "cpus": 2,                         // 面板进程能用的 CPU 数
  "memTotal": 2062204928,            // 字节，下同
  "memAvailable": 915570688,         // 内核估算的可用内存（/proc/meminfo 的 MemAvailable）
  "swapTotal": 0, "swapFree": 0,     // 没有交换分区时都是 0
  "disks": [{"mount": "/", "total": 21474836480, "free": 2684354560}],
  "level": "warn",                   // "ok" | "warn" | "danger"：issues 里最差的一项，没有 issue 时为 "ok"
  "issues": [
    {"kind": "disk", "level": "warn", "target": "/"} // kind: "disk" | "memory" | "load"；只有 disk 有 target，是挂载点
  ],
  "alertError": "…"                  // 可选：主机资源提醒开着时，最近一次提醒邮件的 SMTP 错误
}
```

面板所在服务器的运行时长、负载、内存和磁盘。数据来自 `/proc/uptime`、`/proc/loadavg`、`/proc/meminfo`，
磁盘用 `statfs` 读；不联网，也不运行别的程序，每次请求都重新读。

- `disks` 列根分区 `/`；面板数据目录（`-data`）在另一个文件系统上时再列一项，`mount` 是那个文件系统的挂载点，
  在同一个文件系统上时只列一项。Btrfs 的子卷各有设备号，但共用一份空间：内核给出的数据目录所在挂载（`statx` 的挂载 ID，
  对照 `/proc/self/mountinfo`）和根分区来自同一块设备时，也只列根分区。内核早于 5.8 没有挂载 ID，这时两项都列。
  `free` 是普通程序还能写的空间，不含留给 root 的部分。
- 读不到的字段没有这个字段，例如容器里没有 `/proc/meminfo` 时没有 `memTotal` 等四项，内核早于 3.14 时
  没有 `memAvailable`；读到的 0 照样给出。`issues` 总是数组。接口总是返回 200，带上读得到的部分。
- 判定（阈值固定，没有设置项；单位是 1024 进制；都是严格小于或大于）：
  - 磁盘：剩余不到 15% 或不到 2 GiB 为 `warn`，不到 5% 或不到 500 MiB 为 `danger`。
  - 内存：`memAvailable` 不到 `memTotal` 的 15% 为 `warn`，不到 5% 为 `danger`。没有 `memAvailable` 时不判定内存。
  - 负载：15 分钟平均负载超过 `cpus` 的 2 倍为 `warn`，不会到 `danger`。
  - 交换分区只显示，不判定。

需要登录，只读令牌也能调用。

主机资源提醒（ReachConfig 的 `hostAlerts`，默认关闭）在打开且填了 `smtp.host` 时，用所填的 SMTP 服务器发邮件，
不连接其他任何地方：

- 面板每 5 分钟检查一次。每个磁盘（按挂载点）和内存各自计数：连续 2 次 `danger` 发一封告警，之后一直 `danger`
  不再发；告警过的项连续 2 次不是 `danger`（降到 `warn` 也算，邮件里注明仍然偏少）发一封恢复邮件。负载不发邮件。
- 连续指相邻的两次检查：两次检查相隔超过 15 分钟（例如面板停过），或者中间有一次读不到这一项，都重新计数。
  告警过的项读不到时仍算告警中，再读到 `danger` 也不重发。根分区读得到、某个磁盘却不再列出时（例如数据目录换到了
  别的文件系统），不再跟踪这个磁盘，也不发恢复邮件；它以后再出现时重新计数。
- 同一次检查里的变化合成一封中英双语邮件，主题写明是哪台服务器（`publicHost`，没填时用主机名），以及哪一项快用完了
  或已恢复；发信失败后攒在一起的变化按每一项最后的状态写。恢复邮件只说哪一项恢复了，不说整台服务器正常。
  告警里附处理办法：磁盘写清理系统日志（`journalctl --vacuum-size=200M`）和软件包缓存（`apt-get clean`），
  内存写用「应用」里的 htop 找占用大的进程、考虑加交换分区。
- 提醒的状态存在设置表（键 `health.state`），重启面板不会重发。磁盘满了写不进时以内存里的状态为准，同样不重发。
- 发信失败时保留没发出的变化，下次检查重发，错误见 `alertError`。保存关掉 `hostAlerts` 或清空 `smtp.host` 的设置时
  立即清空状态，再打开时重新计数，即使中间没有检查过。

## 应用

在面板所在的服务器上安装、卸载、启停内置清单里的软件。清单固定在后端，接口不接受
清单之外的标识。

`GET /api/apps` →

```jsonc
{
  "supported": true,
  "reason": "",          // 不支持时的原因：os（不是 Linux）| root（面板不是 root）| systemd | apt
  "apps": [{
    "id": "nginx", "category": "web",   // web | container | tools | ai
    "open": {"kind": "web", "port": 80}, // 未安装或没有打开方式时为 null；cli 另带 command
    "ports": [80],                       // 装好后立即占用的 TCP 端口
    "service": true,                     // 有后台服务，可以启动、停止、重启
    "installed": false, "version": "",
    "status": "",                        // running | stopped | failed；未安装或没有服务时为 ""
    "others": [{"account": "hermes", "version": "0.21.5"}] // 别的账户自己装的副本，见下文；没有时为 []
  }],
  "job": null            // 正在执行或最近一次结束的操作
  // {"app","action","target","state": "running" | "done" | "failed","startedAt","endedAt": string | null,
  //  "error": "失败的那一步","log": ["命令及其输出，最多 200 行"]}
  // target 是 Hermes Agent 网关操作的服务名（见「Hermes Agent」），应用本身的操作为 ""
}
```

`supported` 为 false 时 `apps` 仍列出清单，但不检查主机，各项都是未安装。

`ai` 类是 AI 智能体（`claude-code` `codex` `hermes-agent`），只能安装和卸载：
`service` 为 false，`ports` 为空，`status` 为 `""`。它的命令在约定位置能运行 `--version`
就算已安装，`version` 取自这条命令的输出。命令文件没变时这个输出最多沿用 10 分钟，
不必每次请求都启动一遍；`--version` 10 秒内没结束（比如 Hermes Agent 在慢网络上检查更新）
也算已安装，`version` 为空。卸载后命令仍能运行（用别的方式另装过一份），
操作算失败，`error` 写明那一份在哪。

`installed` 只指 root 的那一份，也就是面板能装能卸的那一份。别的普通账户（`/etc/passwd` 里 uid 1000
到 65533、家目录是绝对路径的账户）按厂商安装脚本的默认位置在自己家目录里装的，列在 `others`：
都看 `~/.local/bin/<命令>`。
面板检查这一份时以那个账户的身份（`runuser`，环境只带它自己的 `HOME`、`USER`、`PATH`）运行
`--version`，从不以 root 运行别的账户的程序：那个账户能改自己的文件，root 运行它就等于把 root 交给它。
`version` 的规则同上。面板不卸载 `others` 里的副本，`installed` 为 false 时仍可以给 root 装一份。

`open` 只给安装后的主要使用方式：`{"kind":"web","port":80}` 表示经下面的应用隧道打开这个端口；
`{"kind":"cli","command":"claude"}` 表示在终端里运行这条命令。目前 web 类应用是前者，
AI 智能体、htop 和 fail2ban（`fail2ban-client status sshd`，列出被挡住的 IP）是后者；
没有合适入口的应用（如 docker、vnstat）为 `null`。

`POST /api/apps/{id}/{action}`，`action` 为 `install` `remove` `start` `stop` `restart`。
接受后立即返回 202，操作在后台执行，进度与结果从 `GET /api/apps` 的 `job` 读取。

| 情况 | 响应 |
|---|---|
| 应用或动作不存在 | 404 `not_found` |
| 另一个操作还在执行 | 409 `conflict`，`field` 为 `job` |
| 安装时所需端口已被占用 | 409 `conflict`，`field` 为 `port` |
| 动作与当前状态不符（重复安装、卸载未安装的、启动没有服务的应用） | 409 `conflict`，`field` 为 `state` |
| 这台服务器不能管理应用 | 409 `conflict`，`field` 为 `host` |

`start` 执行 `systemctl enable --now`，`stop` 执行 `systemctl disable --now`。
审计动作为 `app.<action>`，对象是应用标识；后台操作失败时再记一条 `app.<action>.fail`。

`GET /api/apps/{id}/tunnel` 升级为 WebSocket，把一条 TCP 连接接到这个应用 `open` 给出的
`127.0.0.1` 端口，二进制帧双向都是这条连接的字节，任一端关闭另一端也关闭。端口只取
`open`，调用方不能指定。Myntra 的配对账号只能转发到面板自己的端口，网页类应用要经这里打开；
浏览器每开一条连接就开一个隧道，所以不记审计。

| 情况 | 响应 |
|---|---|
| 只读登录密钥或只读 API 令牌 | 403 `forbidden`，`field` 为 `scope` |
| 应用不存在 | 404 `not_found` |
| 应用未安装，或 `open` 不是 `web` | 409 `conflict`，`field` 为 `state` |
| 握手后端口连不上 | WebSocket 以 1013 关闭，原因写明端口 |

## Hermes Agent

面板找到的每个 Hermes Agent（root 的那一份，以及「应用」里 `others` 列出的）都可以在这里看网关、
急停、换默认模型、改人设。这些都是给一个人管自己的服务器用的：面板不替它登录服务商，不读写 API 密钥，
不给它发消息，也不提供让脚本驱动它的入口。改动都调用 Hermes 自己的命令，以它所在账户的身份、
带上 `HERMES_HOME=<家目录>/.hermes` 运行，由 Hermes 自己去改它的配置文件；只有人设文件由面板直接写。

`GET /api/hermes` →

```jsonc
{
  "supported": true, "reason": "",   // 同 GET /api/apps
  "agents": [{
    "account": "hermes",              // 所在账户，root 的那一份是 "root"
    "home": "/home/hermes/.hermes",   // HERMES_HOME，固定是家目录下的 .hermes
    "version": "0.21.5",
    "model": "grok-4.7", "provider": "xai-oauth", // config.yaml 的 model.default、model.provider；读不到为 ""
    "paused": false, "pauseReason": "", "pausedAt": null, // 急停：HERMES_HOME 下有 ESTOP 文件就算急停
    "soul": true,                     // 人设文件 SOUL.md 在不在
    "gateways": [{
      "unit": "hermes-gateway.service", "description": "…",
      "status": "running",            // running | stopped | failed
      "enabled": true,                // 开机启动
      "since": "2026-12-14T14:21:37Z" // 这次启动的时间；没在运行或 systemd 早于 251 时为 null
    }]
  }],
  "job": null                         // 同 GET /api/apps 的 job
}
```

网关是 `/etc/systemd/system` 下的系统服务（不认模板服务、被屏蔽的服务），满足三条才算这个 Hermes 的：
服务的 `User=` 是它所在的账户（没写算 root），`ExecStart=` 启动的是它的 `hermes` 命令或它
`HERMES_HOME` 里的程序，参数里有 `gateway`。`hermes gateway install` 和管理员手写的服务都在这个目录；
`systemctl --user` 的用户级服务不在这里列出，要 SSH 登录管理。

| 方法 | 路径 | 请求 | 响应 |
|---|---|---|---|
| POST | `/api/hermes/{account}/pause` | `{"reason": ""}` | 200，返回这个 Hermes（结构同上）。运行 `hermes pause [--reason …]`：定时任务、看板和网关的新对话先停下，正在进行的不打断。`reason` 最多 200 字、不能换行，否则 400 `invalid`（`field` 为 `reason`） |
| POST | `/api/hermes/{account}/resume` | | 200，同上。运行 `hermes resume` |
| PUT | `/api/hermes/{account}/model` | `{"model": "grok-4.7"}` | 200，同上。运行 `hermes config set model.default <model>`；服务商不变，换服务商要先登录它，在 SSH 里用 `hermes model`。`model` 只能是字母、数字和 `. _ : / @ + -`，以字母或数字开头，最多 128 字符，否则 400 `invalid`（`field` 为 `model`） |
| GET | `/api/hermes/{account}/soul` | | `{"text": "…", "exists": bool}`，文件不在时 `text` 为 `""` |
| PUT | `/api/hermes/{account}/soul` | `{"text": "…"}` | 204。整份替换 `SOUL.md`，最多 48 KiB 的 UTF-8 文本，否则 400 `invalid`（`field` 为 `text`） |
| POST | `/api/hermes/{account}/gateways/{unit}/{action}` | | 202，`action` 为 `start` `stop` `restart`，在后台执行，进度看 `job` |
| GET | `/api/hermes/{account}/gateways/{unit}/log` | | `{"lines": ["…"]}`，这个服务最近 200 行日志（`journalctl -o short-iso`），每行最多 400 字符 |

- 人设和模型的改动，Hermes 在新对话（`/new`）或网关重启后才用上。
- 写 `SOUL.md` 时先写同目录的临时文件再换名，新文件沿用原文件的属主和权限（比如有人把它交给 root、
  只给 Hermes 读，那就还是这样）；原来没有时属于那个账户，权限 0600。面板读写都限定在那个账户的家目录里，
  不跟随指向家目录外的链接：`SOUL.md` 本身是链接、不是普通文件、超过 48 KiB，或 `.hermes` 不是目录时
  返回 409 `conflict`（`field` 为 `state`），不改任何东西。
- 网关的 `start` 执行 `systemctl enable --now`，`stop` 执行 `systemctl disable --now`（停下后开机也不再启动），
  `restart` 执行 `systemctl restart`。和应用的操作共用一个任务位：有任务在执行时 409 `conflict`（`field` 为 `job`）。
- 日志里有人发给 Hermes 的内容，只读登录钥匙和只读 API 令牌读不了：403 `forbidden`（`field` 为 `scope`）。
  `GET /api/hermes` 和读人设只读的也能调用；其余改动和应用接口一样要可写的登录。
- `account` 不是面板找到的 Hermes、`unit` 不是它的网关、`action` 不对时 404 `not_found`。
  服务器不能管理应用时 409 `conflict`（`field` 为 `host`）。Hermes 的命令执行失败（退出码不是 0，
  或 60 秒没结束）时 502 `agent`，`message` 是它输出的最后几行。

审计动作：`hermes.pause`、`hermes.resume`、`hermes.model`（`detail` 是新模型）、`hermes.soul`，对象是账户；
`hermes.gateway.<action>`，对象是 `账户/服务名`，后台失败时再记一条 `hermes.gateway.<action>.fail`。

## 桌面软件

服务器桌面（Myntra 的服务器窗口）里各软件窗口用的接口。都是给一个人看着窗口管自己这台服务器用的：
没有批量操作，没有执行任意命令的入口，面板以 root 运行的命令由代码里的固定参数拼出，请求里的值只能当作
其中一个参数，先校验再用，而且不经过 shell。

共同约定：

- 带 `supported`、`reason`、`installed`、`running` 的响应，含义同 `GET /api/apps`。软件没装或没在运行时照样返回 200，
  列表为空；这时调用改动接口为 409 `conflict`，`field` 为 `state`。服务器不能管理应用时为 409，`field` 为 `host`。
- 标「可写」的 GET 会给出日志、文件内容或命令行，只读登录钥匙和只读 API 令牌调用时为 403 `forbidden`，`field` 为 `scope`。
- 值不对为 400 `invalid`，`field` 为出错的字段；对象不存在为 404 `not_found`。
- 软件自己的命令失败为 502 `tool`，`message` 是它输出的最后几行（最多 20 行、2000 字符）。
- 每次改动记一条审计，动作名见各节；日志、文件内容和密钥不写进审计。

### Docker

`GET /api/docker` →

```jsonc
{
  "supported": true, "reason": "", "installed": true, "running": true, "version": "26.1.5",
  "containers": [{
    "id": "<64 位十六进制>", "name": "blog", "image": "nginx:alpine",
    "state": "running",            // created | running | paused | restarting | removing | exited | dead
    "status": "Up 3 hours",        // Docker 的英文原话，已停止的带退出码，如 "Exited (3) 5 seconds ago"
    "health": "",                  // healthy | unhealthy | starting | ""
    "ports": [{"address": "0.0.0.0", "host": 8080, "container": 80, "proto": "tcp"}], // 只列对外开的
    "project": "blog",             // compose 项目名，没有时为 ""
    "createdAt": "…"
  }],
  "images": [{"id": "sha256:…", "name": "nginx:alpine", "size": 52428800, "createdAt": "…", "containers": 1}], // createdAt 可能为 null
  "usage": [{"kind": "images", "size": 0, "reclaimable": 0}] // images | containers | volumes | cache
}
```

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/docker/stats` | `{"containers":[{"id","cpuPercent","memUsed","memLimit","netRx","netTx"}]}`，只有在运行的；要等 Docker 采样 1 到 2 秒。`cpuPercent` 一个核满载为 100；`netRx`、`netTx` 是启动以来的字节数；没设内存上限时 `memLimit` 是整台服务器的内存 |
| GET | `/api/docker/containers/{id}/log` | 可写。`{"lines":["…"]}`，最近 200 行，去掉了终端颜色，过长的行截断 |
| POST | `/api/docker/containers/{id}/{action}` | 204。`start` `stop` `restart`。对暂停的容器 `start` 是让它继续。停止和重启要等容器自己退出，一般 10 秒内 |
| DELETE | `/api/docker/containers/{id}` | 204。还在运行或暂停时 409 `state`；不删它的数据卷 |
| DELETE | `/api/docker/images/{id}` | 204，它的所有名字一起删。有容器（停着的也算）在用、或别的镜像是在它上面做出来的，409 `state` |
| POST | `/api/docker/prune` | `{"freed": 字节}`。清理没有容器在用的镜像（停着的容器也算在用）和构建缓存，不碰容器和数据卷；镜像多时要等一会儿 |

- 别的来源装的 Docker（比如它的官方安装包）也算 `installed`，虽然 `GET /api/apps` 只认 Debian 的 `docker.io`。
  只停了服务、systemd 还守着套接字时算没在运行，查看不会把它叫起来。
- 同一个端口在所有 IPv4 和所有 IPv6 地址上都开时只列 `0.0.0.0` 那一条。
- 镜像有几个标签时 `name` 用 `, ` 连起来；标签被新版本拿走后只剩仓库名（`nginx`），什么名字都没有时为 `""`。
- `usage` 最多一分钟算一次，删除和清理后重新算；数据卷很大、3 秒内算不完时先给上次的结果，第一次或刚删除过则为空数组，
  算完后再读就有。
  `images` 的 `reclaimable` 只算肯定能腾出来的，实际可能更多；只有 `images` 和 `cache` 能用 `prune` 清理。

审计：`docker.start` `docker.stop` `docker.restart` `docker.remove` `docker.image.remove` `docker.prune`。

### 网站

`{server}` 是 `nginx` 或 `caddy`，指「应用」里装的那个，不是 Naive 线路用的、由面板自己管的 Caddy。

`GET /api/sites/{server}` →

```jsonc
{
  "supported": true, "reason": "", "installed": true, "running": true,
  "configOk": true, "configError": "",    // 配置检查的结果，不通过时附输出
  "sites": [{
    "id": "blog.example.com-80",          // 面板建的才有，别的为 ""
    "domains": ["blog.example.com"],      // 空数组表示什么域名都接
    "ports": [80], "https": false,
    "kind": "proxy",                      // proxy | static | other
    "target": "http://127.0.0.1:3000",    // proxy 是上游地址，static 是目录，other 为 ""
    "managed": true,                      // 面板建的，可以改和删；别的只显示
    "file": "/etc/nginx/conf.d/mintyx-blog.example.com-80.conf" // Caddy 说不出在哪个文件时为 ""
  }]
}
```

软件停着时也照样检查配置、列出站点：线路占用端口会把 nginx 停掉（见「线路」），这时要能看到是哪个站点挡路。
检查不通过时软件不一定还列得出站点，至少会有面板建的那些。

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/api/sites/{server}` | `{"domain","port","kind","target","https"}`，201 返回这个站点。`https` 只有 caddy 支持，由 Caddy 自己申请证书 |
| PUT | `/api/sites/{server}/{id}` | 请求同上，200 返回改好的站点，域名或端口变了 `id` 也跟着变。只能改 `managed` 的 |
| DELETE | `/api/sites/{server}/{id}` | 204。只能删 `managed` 的，不删网站目录。软件停着时也能删 |
| POST | `/api/sites/{server}/reload` | 204。检查通过才平滑重载 |
| GET | `/api/sites/{server}/log` | 可写。`{"lines":["…"]}`，最近 200 行：nginx 是访问和出错两份日志按时间合在一起，caddy 是它的服务日志 |

请求里的值：

- `domain`：一个域名或 IPv4 地址，不接受通配符；中文域名写成 `xn--` 形式。`https` 为 true 时要是公网能解析的域名。
- `port`：不填或 0 时，`https` 为 443，否则为 80。`https` 也可以用别的端口（例如 443 给了 REALITY 线路时用 8443），
  但不能是 80；不开 `https` 时不能是 443。
- `target`：`proxy` 是 `http://` 或 `https://` 加主机加端口，不带路径，不能指向这个站点自己；`static` 是已经存在、
  软件的账户读得了的目录，`/`、`/etc`、`/root`、整个家目录、隐藏目录这类不行。
  目录里以 `.` 开头的文件（`/.well-known/` 除外）访客打不开。

写入前先检查：同一个软件里这个域名和端口已经有站点时 409 `conflict`，`field` 为 `domain`；端口被线路（停用的也算）
或别的程序占着时 409 `conflict`，`field` 为 `port`，`message` 写明端口和占用者，例如
`port 443/tcp belongs to the line "东京"`。`https` 站点要占自己的端口（TCP 和 UDP）以及 80/tcp，有一个被占就拒绝。
写好后运行软件自己的配置检查，不通过就撤回改动，返回 400 `invalid`，`field` 为 `config`，`message` 是检查的输出；
原来的配置本来就有错时也是这样。检查通过但重载失败时同样撤回，返回 502 `tool`。

nginx 站点各是 `/etc/nginx/conf.d/` 里的一个 `mintyx-<id>.conf`，caddy 站点各是 `/etc/caddy/mintyx/` 里的一个
`<id>.caddy`，第一次建时在 `/etc/caddy/Caddyfile` 末尾加一行 `import`，原有内容不动。
Caddy 的配置里用了环境变量（`{$…}`）时只能看，`configError` 会说明原因：变量只有服务自己有，面板代为重载会丢掉它们。

审计：`site.create` `site.update` `site.delete` `site.reload`，对象是 `软件/站点 id`，重载是 `软件`。

### 文件

全部要可写的登录。`path` 是绝对路径，先整理成最简形式再判断。

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/files?path=` | `{"path","entries":[{"name","kind","size","mode","owner","modifiedAt","target","targetKind"}],"truncated","free"}`，文件夹在前、按名字排。`kind`：`dir` `file` `link` `other`；`size` 只有文件才有；`mode` 如 `0644`；`target` 是链接指向，`targetKind` 是那里的种类（取值同 `kind`，断了的链接为空）；最多 5000 项。`free` 是这个文件夹所在磁盘还能放多少字节，读不到时为 `null`。不是文件夹时 409 `state` |
| GET | `/api/files/text?path=` | `{"text","revision"}`。不是普通文件、不是 UTF-8 文本或超过 1 MiB 时 409 `state` |
| PUT | `/api/files/text` | `{"path","text","revision"}` → `{"revision"}`。`revision` 和现在的不一致（别处改过）时 409，`field` 为 `revision`。`revision` 为空表示新建，已有同名文件时也是 409 `revision`。`text` 超过 1 MiB 或含空字符时 400 `text` |
| GET | `/api/files/content?path=` | 下载，正文是文件本身，带 `Content-Length`，支持 `Range` |
| PUT | `/api/files/content?path=&overwrite=` | 上传，正文是文件本身，201。已有同名文件又没带 `overwrite=1` 时 409，`field` 为 `exists`；最多 2 GiB，超过时 400 `size`；传到一半断开不留下半个文件。不等正文传完就可能回绝并断开连接，客户端传之前先用列表看有没有同名文件、`free` 够不够放 |
| POST | `/api/files/folder` | `{"path"}`，201 |
| POST | `/api/files/move` | `{"from","to"}`，204。`to` 已存在时 409 `exists`，文件夹移进自己里面时 400 `to`。跨磁盘时先复制再删原来的，很大的文件夹要等很久，客户端断开也会做完 |
| DELETE | `/api/files?path=&recursive=` | 204。目录不空又没带 `recursive=1` 时 409，`field` 为 `notEmpty` |

保存和上传都先写同目录的临时文件再换名，沿用原文件的属主和权限；新建的文件和文件夹归所在文件夹的属主，权限 `0644`、`0755`。
保存或上传到链接时改它指向的文件，删除和改名动的是链接本身。`/proc`、`/sys`、`/dev`、`/run` 只能看不能改；
系统目录（`/`、`/etc`、`/usr`、`/bin`、`/lib*`、`/sbin`、`/boot`、`/var`、`/home`、`/root` 等顶层目录本身，`/usr` 下一层的
目录，以及 `/var/lib`、`/var/log`、`/var/cache`、`/var/spool`）不能删、不能改名；面板自己的程序和数据目录（连同里面的文件）
不能改、不能删、不能改名，装着它们的上级目录不能删、不能改名：403 `forbidden`，`field` 为 `path`。都按去掉链接后的真实路径判断。
系统自己拒绝（只读的磁盘、锁定的文件）时 403，`field` 为 `denied`；磁盘满时 409，`field` 为 `space`；里面挂着别的磁盘的
文件夹不能整个删，409 `state`。

Linux 的文件名可以是任意字节。名字不是 UTF-8 时，每个坏字节写成 U+EF80–U+EFFF 里的一个字（依次对应字节 `0x80`–`0xFF`）；
客户端把收到的名字原样拼回 `path` 就能找到原文件，显示时可以换成 `�`。

审计：`file.save` `file.upload` `file.download` `file.folder` `file.move` `file.delete`，对象是路径，`file.move` 的 `detail` 是新路径。
删到一半失败时记 `file.delete.fail`、`file.move.fail`。

### Fail2Ban

`GET /api/fail2ban` →

```jsonc
{
  "supported": true, "reason": "", "installed": true, "running": true,
  "bannedNow": 2, "bannedTotal": 31, "failedNow": 4, "failedTotal": 512,
  "addresses": [{"ip": "203.0.113.7", "since": "…", "until": "…"}], // 读不到时间时都为 null；永久封禁时只有 until 为 null
  "days": [{"date": "2026-12-23", "bans": 5}],                      // 最近 14 天，按服务器时区，从旧到新，没有封禁的日子为 0
  "settings": {
    "maxRetry": 5, "findTimeSec": 600, "banTimeSec": 600, "ignore": ["198.51.100.4"], "port": "22",
    "editable": true                                                 // mintyx.local 不是面板写的那种样子时为 false
  }
}
```

`running` 为真表示服务在跑，而且 sshd 规则开着；为假时下面各项都是空的或 0，`editable` 为假。
次数从 sshd 规则上次启动算起，`days` 数的是 Fail2Ban 日志里的封禁。

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/api/fail2ban/unban` | `{"ip"}`，204。已经不在封禁中也算成功 |
| PUT | `/api/fail2ban/settings` | 除 `editable` 外的 `settings`，200 返回整个 `GET` 的内容。只改 `mintyx.local` 里 `[sshd]` 有变化的那几项，其余原样保留，再重启 sshd 规则（只重新加载时，新端口不会换到防火墙规则上），封禁中的 IP 会接着封，已经到期的不会因为时间改长又被封上；启动失败就撤回，为 502 `tool`。`editable` 为假时 409 `state` |

`maxRetry` 为 1–1000；`findTimeSec`、`banTimeSec` 为 1 秒到 10 年，`banTimeSec` 为 -1 表示永久；`ignore` 是 IP 或 CIDR，最多 100 个；
`port` 是逗号分开的端口或范围，如 `22,2222`、`2000:2100`，最多 15 个，一个范围算两个。没有变化的项不检查。

审计：`fail2ban.unban` `fail2ban.settings`。

### vnStat

`GET /api/vnstat` → `{"supported","reason","installed","running","interfaces":[{"name","rx","tx","hours":[Slot],"days":[Slot],"months":[Slot]}]}`，
`Slot` 是 `{"at": "2026-12-23T08:00:00-08:00", "rx": 字节, "tx": 字节}`，从旧到新，最近 24 小时、31 天、12 个月，没有流量的可能缺；
`at` 是这一小时、这一天或这个月的开头，带服务器自己的时区。网卡按总流量从大到小；刚装好还没有数据时为空。
服务停着时仍给出已经记下的数据。

### iPerf3

测这台服务器和另一台机器之间的带宽。一台等着（`listen`），另一台去连（`run`）。

| 方法 | 路径 | 说明 |
|---|---|---|
| GET | `/api/iperf3` | `{"supported","reason","installed","listening": null 或 {"host","port","until"}}` |
| POST | `/api/iperf3/listen` | 200，返回 `listening`。在 20000–32767 里一个空闲的 TCP 端口上临时等一次测速，最多 60 秒（含测速本身），测完或超时就停；防火墙开着时临时放行这个端口，停下时撤掉。已经在等时返回正在等的那个 |
| DELETE | `/api/iperf3/listen` | 204。没有在等也算成功 |
| POST | `/api/iperf3/run` | `{"host","port","reverse"}` → `{"bitsPerSecond","retransmits","samples":[{"second","bitsPerSecond"}]}`，测 10 秒。`reverse` 为真时由对方发给本机。`bitsPerSecond` 是接收方收到的速度。连不上、25 秒内没有结果或域名解析不了时 502 `tool`；同一时间只跑一个，否则 409 `job`。`host` 是本机的地址时为 400 |

`listening.host` 是设置里的 `publicHost`，没填时为 `""`，由客户端换成自己连服务器用的地址。
iPerf3 以 `nobody` 运行，面板停下或被杀时内核随之结束它；放行的端口先记在数据库里再放行，面板来不及撤掉的，下次启动时撤。

审计：`iperf3.listen`，对象是端口；`iperf3.run`，对象是对方地址。

### 进程

`GET /api/host/processes`，可写 → `{"processes":[{"pid","started","name","command","user","cpuPercent","memory","role"}]}`。
只读 `/proc`；`cpuPercent` 是两次读取之间的占用，一个核满载为 100；`started` 是开机以来的时钟滴答，用来认准是同一个进程；
`role` 是 `system`（1 号进程、内核线程、systemd 自己的服务、D-Bus、`dhclient` 这类给服务器领网络地址的程序）、`panel`、`xray`、`caddy`（跑 Naive 线路的那个）、`ssh` 或 `""`，
看的是程序文件在哪，不看它自称的名字。按 `cpuPercent` 从高到低排，一样时内存大的在前。`memory` 是占用的内存，字节；
`command` 最多 1000 字，内核线程为 `""`；`user` 没有对应账户时是数字。已经结束、还没被收走的进程不列。
第一次请求要等约 0.4 秒读两次，15 秒内再请求就和上一次比，不用等。读不了 `/proc` 时 409，`field` 为 `host`。

`POST /api/host/processes/{pid}/end`，`{"started","force"}` → 204。`force` 为假发 SIGTERM，为真发 SIGKILL。
`started` 从列表里原样带回，缺了为 400；进程已经不在为 404，`started` 对不上（编号换了别的进程）为 409 `state`。
`role` 不是 `""` 的为 403 `forbidden`，`field` 为 `pid`。204 只表示信号已发出：不理会 SIGTERM 的进程要再读列表才看得出来。
审计：`process.end`，对象是进程名，`detail` 是编号和是否强制。

### 端口放行和网络加速

`GET /api/host/network` →

```jsonc
{
  "firewall": {
    "backend": "ufw",                 // ufw | firewalld | ""（没有认得的防火墙，或没打开）
    "ports": [{"from": 443, "to": 443, "proto": "tcp", "line": "首尔", "locked": true, "lockedBy": "line"}]
    // proto 为 "" 表示 TCP 和 UDP；from 和 to 不同是一段端口；line 是用这个端口的线路名，停用的也写，几条时用 ", " 隔开；
    // locked 为 true 时不能关，lockedBy 是原因，不锁时为 ""
  },
  "boost": {"supported": true, "on": true, "congestion": "bbr", "qdisc": "fq"}
}
```

| 方法 | 路径 | 说明 |
|---|---|---|
| POST | `/api/host/firewall` | `{"port","proto"}`，204。`proto` 为 `tcp`、`udp` 或 `""`（两种各放一条）；已经放行的不再加。没有认得的防火墙时 409 `state`，防火墙拒绝时 502 `tool` |
| DELETE | `/api/host/firewall/{proto}/{port}` | 204。`proto` 为 `tcp`、`udp` 或 `any`（列表里 `proto` 为 `""` 的），`port` 是 `443` 或 `8000-8100`，要和列表里的一条完全一致，否则 404。`locked` 的为 409，`field` 为 `port`；关完再读一遍，还在就是 502 `tool` |
| PUT | `/api/host/boost` | `{"on"}`，200 返回 `boost`。写 `/etc/sysctl.d/90-mintyx-bbr.conf` 并立即生效，读回来不对就撤回；关掉时删掉这个文件，换回系统原来的值。内核没有 BBR（`supported` 为 false），或别的文件也设了它、改了也会被盖掉时 409 `state`，`message` 写明是哪个文件；面板改不了内核参数（比如在容器里）时 409 `host` |

`lockedBy` 有几个原因时取最前面的：

| 值 | 不能关的原因 |
|---|---|
| `ssh` | SSH 在用。sshd 配置里的端口和它真正监听的端口都算，查不出来时按 22 |
| `panel` | 面板在用；经反向代理打开面板时，是代理对外的那个端口 |
| `line` | 启用的线路在用。线路停用后可以关，再启用时面板会重新放行 |
| `certificate` | 80/tcp，有线路用自动证书，续签时要用 |
| `rule` | 这条防火墙规则管的不只是端口（指定了来源或网卡、按程序名放行、一条多个端口），只能在终端里改 |

用户在这里放行的端口归用户，删除线路时面板不会撤掉它。

审计：`firewall.open` `firewall.close`（对象如 `8080/tcp`，失败另记 `.fail`），`boost.on` `boost.off`。

### Claude Code 和 Codex

这两个在终端里用，这里只有登录状态和常用设置，只管 root 的那一份。

`GET /api/agents` → `{"supported","reason","agents":[{"id","installed","version","signedIn","account","plan","model","models","commands"}]}`，
`id` 为 `claude-code` 或 `codex`，没装的也列；`signedIn` 问不出来时为 `null`；`account` 是登录的邮箱，问不出来为 `""`（Codex 从不给出）；
`plan` 为 `api`（用密钥，按量付费）、`chatgpt`（Codex 用 ChatGPT 账户登录）、Claude 的套餐名（如 `pro` `max`）或 `""`；
`model` 为 `""` 表示用它自己的默认；`models` 是建议的模型：Claude Code 是始终指向最新版的别名，Codex 没有别名，是写进这一版面板时的型号。
`commands` 是 `{"open","signIn","signOut","update"}`，客户端在终端窗口里运行，面板不代为执行，也不读写登录凭据。

`signIn` 适合没有浏览器的服务器：命令给出一个网址，在自己的电脑或手机上打开并登录。Claude Code 登录后网页给一段代码，粘贴回终端；
Codex 是在网页上输入终端里显示的代码，要先在 ChatGPT 的安全设置里打开「设备代码登录」，客户端要把这一点告诉用户。

`PUT /api/agents/{id}/model`，`{"model"}` → 204。只改它自己配置文件里的模型一项，其余原样保留；`""` 去掉这一项。
不在 `models` 里的名字也收（字母、数字和 `._:/@+-`，末尾可以带 `[1m]` 这样的后缀），写错了要到它运行时才报错。没装，或配置文件读不懂、是符号链接时
409 `state`，文件不动。运行中的会话不受影响，下次打开才用新模型。
审计：`agent.model`，对象是 `id`，`detail` 是新模型。

## 终端

`GET /api/terminal` 升级为 WebSocket，在面板所在的服务器上以面板的运行用户开一个 PTY。
查询参数 `command` 非空时用登录 shell 的 `-lc` 执行它，否则打开登录 shell；`cols`、`rows`
给出初始尺寸，各自限制在 8 到 500。

shell 的环境是面板的环境去掉 systemd 给服务的变量（如 `INVOCATION_ID`、`JOURNAL_STREAM`），
`TERM` 固定为 `xterm-256color`、`COLORTERM` 为 `truecolor`，缺 `HOME` `USER` `LOGNAME`
`SHELL` 时按运行用户补上，没有 `LANG` 时用 `C.UTF-8`；工作目录是 `HOME`，不存在时为 `/`。

二进制帧双向都是终端字节，单帧最多 4 MiB；文本帧 `{"type":"resize","cols":N,"rows":N}` 调整 PTY。
进程退出时服务端最后发 `{"type":"exit","code":N}` 并正常关闭；关闭 WebSocket 会结束进程。
因为这个接口能执行命令，只读登录密钥和只读 API 令牌即使走 GET 也返回 403 `forbidden`，
`field` 为 `scope`。打开时记审计 `terminal.open`，对象为 `shell` 或 `command`，不记录命令本身。

WebSocket 握手仍按同源规则检查 `Origin`；桌面客户端不是浏览器、通常不带 `Origin`。

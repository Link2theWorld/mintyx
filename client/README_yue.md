<div align="center">

<img src="assets/images/icon.png" alt="Myntra 圖示：畀 AI 開發者用嘅防 IP 洩漏軟件" width="88">

# Myntra

**你好，世界。**

Myntra 係畀 AI 開發者用嘅開源軟件，支援 Windows 同 macOS。連線之後，流量預設淨係行你自己部伺服器，行唔通就由系統防火牆攔低，避免 AI 助手漏咗你嘅真實 IP。呢部伺服器，仲可以好似桌面噉打開嚟用。

**禁止喺中國大陸使用，禁止用嚟做號池、模型蒸餾同任何黑灰產。** 詳情睇[禁止用途](#禁止用途)。

**唔建議喺安卓手機上面用 AI 軟件，可能會搞到帳號俾人封。** 原因睇[安卓版嘅說明](android/README_zh_CN.md)。

[![最新版](https://img.shields.io/github/v/release/Link2theWorld/Myntra?filter=concord-v*&style=flat-square&color=555)](https://github.com/Link2theWorld/Myntra/releases/latest)
[![授權](https://img.shields.io/github/license/Link2theWorld/Myntra?style=flat-square&color=555)](LICENSE)

[普通话](README_zh_CN.md) · **粵語** · [English](README.md) · [Русский](README_ru.md)

[快速開始](#快速開始) · [下載](#下載) · [功能](#功能) · [局限](#局限) · [常見問題](#常見問題)

</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="snapshots/myntra-home-dark.png">
    <img alt="Myntra 首頁（示範數據）：世界地圖上面畫住流量由呢部電腦經東京、新加坡去到倫敦嘅線路，下面係連線掣、出口 IP、流量卡片、分流同嚴格模式開關，仲有一排伺服器國旗" src="snapshots/myntra-home.png" width="80%">
  </picture>
</p>

> 軟件暫時未有粵語介面。下面「」入面嘅掣名同選單名，照足軟件嘅普通話介面寫，方便你對住撳。

## 點解要做 Myntra

畀 AI 助手喺電腦度寫程式、行指令，你唔會逐行睇。佢同佢開嘅腳本未必會理代理設定，可能直接由網卡連出去、走去問網絡供應商嘅 DNS，
又或者自己發 UDP。只要有一個連線係噉出去，真實 IP 就漏咗。

所以 Myntra 唔靠佢哋自律。連線之後，唔行隧道嘅流量由系統防火牆攔低。佢管唔到嘅情況睇[局限](#局限)。

## 快速開始

由頭到尾都係撳滑鼠，唔使打指令。圖入面紅圈圈住嘅，就係要撳或者要填嘅地方。

### 第 1 步：租一部伺服器

伺服器（又叫 VPS）即係一部擺喺機房、長開嘅電腦，按月租。佢喺邊個國家，網站見到嘅你就喺邊個國家。

落單嗰陣淨係有一樣要揀啱：系統揀 **Debian 13**。Fedora 45 都連得到，但係用唔到伺服器上面嘅「应用中心」，裝唔到 Claude Code 嗰啲軟件。

租好之後，喺供應商嘅電郵或者後台搵呢三樣嘢，抄低：

| 要抄低嘅 | 係咩樣 |
| --- | --- |
| IP 地址 | 四段數字，例如 `203.0.113.8` |
| SSH 埠 | 通常係 `22` |
| root 密碼 | 供應商發畀你嘅，或者落單時自己設嘅 |

### 第 2 步：裝好 Myntra

打開[下載頁](https://github.com/Link2theWorld/Myntra/releases/latest)，睇你用咩電腦，下載一個檔案：

- **Windows**：下載個名以 `windows-amd64-setup.exe` 結尾嘅檔案，撳兩下安裝。如果彈出「Windows 已保護您的電腦」，撳「其他資訊」，再撳「仍要執行」。
- **蘋果電腦**（M1 或者更新嘅晶片）：下載個名以 `macos-arm64.dmg` 結尾嘅檔案，打開之後將 Myntra 拖入「應用程式」，再喺「應用程式」度開佢。

第一次開嗰陣，電腦會叫你確認管理員權限，同意就得，呢步係裝緊斷網保護。其他電腦睇[下載](#下載)。

### 第 3 步：填三樣嘢，等佢裝好

喺 Myntra 首頁向下碌，撳「用 Mintyx 部署」。

<p align="center"><img src="snapshots/quickstart-1-zh.png" alt="Myntra 首頁未有伺服器嘅時候，紅圈圈住「用 Mintyx 部署」掣" width="640"></p>

將第 1 步抄低嘅填入去：① 填 IP 地址，② 填 root 密碼，③ 撳「开始部署」。其他都唔使郁，淨係個埠唔係 22 先要改。

<p align="center"><img src="snapshots/quickstart-2-zh.png" alt="部署視窗：1 係 IP 地址，2 係密碼，3 係「开始部署」掣" width="380"></p>

等幾分鐘，中間唔好閂咗 Myntra。見到「服务器部署完成」就裝好喇：① 撳「复制密码」，搵個安全嘅地方存好，佢淨係顯示呢一次；② 撳「完成」。

<p align="center"><img src="snapshots/quickstart-3-zh.png" alt="部署完成嘅視窗：1 係「复制密码」，2 係「完成」" width="400"></p>

### 第 4 步：撳大圓掣

返到首頁，撳中間個大圓掣。地圖上面條線郁起上嚟，把細鎖鎖咗，左邊顯示嘅係你部伺服器嘅 IP，就係連到喇。

<p align="center"><img src="snapshots/quickstart-4-zh.png" alt="連線成功之後嘅首頁（示範數據）：地圖上嘅線路由呢部電腦連到東京，紅圈圈住中間嘅大圓掣" width="640"></p>

以後每次用，開 Myntra 撳一下呢個掣就得。

### 遇到問題

- **連咗線，但係開唔到網頁。** 登入供應商嘅網站，搵「安全組」或者「防火牆」，放行部署完成嗰個視窗寫住嘅 TCP 埠（通常係 443）。
- **打印機、NAS、投屏用唔到。** 局域網預設會攔，去「设置」→「常规」嘅局域網白名單度加返呢啲裝置，睇[功能](#功能)。
- **開唔到中國大陸嘅網站。** 多數係伺服器開咗「拦截发往中国大陆的流量」，早期部署嘅伺服器預設就係開住。喺呢部伺服器嘅「管理」→
  「面板设置」度，閂咗「流量规则」下面呢一項；如果流量要經中轉，沿途每部 Mintyx 伺服器都要閂。轉去「国内直连」都開得到，
  但係嗰啲網站會見到你嘅真實 IP，電腦上面嘅 AI 助手去嗰啲網站嗰陣都一樣。
- **伺服器顯示「需要重新配对」。** 喺「服务器」頁嘅「我管理的」度，撳呢部伺服器嘅「重新配对服务器」，再填一次伺服器密碼。帳號、線路同訪客都唔會變。

<details>
<summary><b>想知多啲：屋企人嘅裝置、NaiveProxy、本身有嘅伺服器、獨立部署器</b></summary>

- **管理伺服器。** 喺「服务器」頁嘅「我管理的」度睇佢正唔正常，或者幫屋企人嘅裝置加訪客。
- **仲有咩系統揀得。** 其他用 systemd 嘅 64 位元 Linux 都得。
- **想用 NaiveProxy。** 預設起嘅係一條 VLESS + REALITY 線路，唔使域名同證書，UDP 都係佢自己載，大多數人用佢就夠。
  想用 NaiveProxy 嘅話，準備一個解析去呢部伺服器嘅域名（唔好開 Cloudflare 嗰類 CDN 代理），部署嗰陣填入「已解析到此 VPS 的域名」。
  噉樣會多起一條 NaiveProxy 線路，同埋一條同域名嘅 Hysteria2 線路載 UDP，證書由面板向 Let's Encrypt 自動申請同續期。
  供應商嗰邊有安全組嘅話，仲要放行 TCP 80 同呢兩條線路嘅埠。
- **之前部署過嘅伺服器。** 面板係 Mintyx v0.8.0 或者更新版本嘅話，喺「服务器」頁打開呢部伺服器，去「线路」度撳「新建线路」，起一條 NaiveProxy
  線路同一條同域名嘅 Hysteria2 線路，「证书」都揀「自动申请」。起好之後撳一下彈出嚟嘅提示，就可以喺呢部電腦度用。
- **唔喺 Myntra 入面部署。** 都可以用獨立嘅部署器，睇 [Mintyx 嘅說明](https://github.com/Link2theWorld/mintyx/blob/main/README.zh-CN.md#开始用)。
  要先喺同一部電腦裝好同開一次 Myntra，佢先可以將伺服器直接加入嚟；如果話未裝 Myntra 或者配對逾時，開 Myntra 再撳「重试配对」。

</details>

## 功能

### 防洩漏

- **防火牆級斷網保護（Kill Switch）。** Windows 用 WFP，macOS 用 pf，Linux（Myntra Concord）用 nftables，攔住 TUN 以外嘅一切流量
  （喺 Linux 上面仲會攔埋容器同虛擬機嘅轉發流量）。由開機開始一直攔到 Myntra 接手，核心死咗都照樣攔。中斷連線或者退出會放行到下次重新開機；
  暫停保護會徹底撤走攔截，要管理員授權。除咗暫停保護，中斷咗連線或者核心冇管理員權限嗰陣，首頁同系統匣圖示都會顯示紅色警告。
  喺首頁或者「设置」→「常规」開咗嚴格模式之後，淨係要 Myntra 未連線就一直攔住，嗰陣淨係管理員先可以放行直連或者閂咗嚴格模式。
- **電腦版軟路由模式。** 先確認而家個網絡嘅預設閘道係外置軟路由。喺首頁開「软路由模式」再確認，Myntra 就會中斷本機代理，
  流量跟系統網絡設定送出。Myntra 確認唔到實際出口，可能會露出真實 IP。嚴格模式下用唔到。閂咗開關都仲係斷線，
  撳「连接」先會用返本機代理。退出 Myntra 就會結束呢個模式，原本嘅啟動設定唔變。
- **強制 TUN 模式同嚴格路由。** 冇得淨係開系統代理。
- **停用 IPv6。** 唔畀流量由 IPv6 走甩。
- **DNS 喺伺服器嗰邊解析。** 查詢入隧道；TCP 連線將域名交畀伺服器解析，隧道外面嘅 53 埠 DNS 一律攔低。
- **WebRTC 同其他 UDP。** NaiveProxy 唔支援 UDP，Myntra 會將 UDP（QUIC、WebRTC、遊戲）交畀同一部伺服器上面嘅 Hysteria2、TUIC 或者
  Hysteria 節點，出口 IP 一致。冇呢啲節點嗰陣，UDP 直接拒絕。「国内直连」模式下，軟件去中國大陸嘅 UDP 會直接連出去，瀏覽器嘅
  就唔會，如果唔係網頁可以用 WebRTC 睇到你嘅真實地址。iOS 唔會話畀 Myntra 知係邊個 app 連線，所以喺 iOS 上面，瀏覽器嘅都會直接連出去。
- **局域網預設都攔。** 路由器後台、NAS、打印機、投屏都會攔低。要用嘅裝置喺「设置」→「常规」嘅局域網白名單度加。想搵到投屏、AirPlay 裝置同
  打印機，仲要加 224.0.0.251 同 239.255.255.250，AirDrop 要加 fe80::/10。
- **Windows 上面嘅 WSL 2 都有保護。** 用機器原則將 WSL 2 固定做 VirtioProxy 連網，Linux 程式嘅連線由 Windows 代發，受同樣嘅攔截（喺 WSL 度
  ping 唔通）；仍然用 NAT 啟動嘅 WSL 虛擬機由 Hyper-V 防火牆攔低。裝嘅 WSL 太舊、兩樣都管唔到嗰陣，Myntra 會提示，行 `wsl --update` 更新就得。

### 我嘅指紋

喺 Windows x64 同 Apple 晶片嘅 Mac 上面，睇吓網站同程式可以由呢部電腦讀到啲咩，同出口夾唔夾。一撳就可以將系統嘅時區、語言同地區改到同出口
所在地一致，或者同你揀嘅「角色」（預先設定好嘅國家、時區同語言）一致。

「隐私」嗰組會睇定位同廣告追蹤有冇開、電腦叫咩名、裝咗啲咩輸入法，會將你打嘅字傳去廠商嘅輸入法會標做高危；仲會列出後來裝入系統嘅根證書，
講明係邊個嘅、邊個國家嘅，出口當地嘅電腦通常會唔會有，唔要嘅可以直接刪走。發現「國際學術資源訪問通道」嘅根證書會標做高危，連線嗰陣會提你，因為
經過嗰個通道嘅內容，對方可以解密。瀏覽器檢測用嘅頁面由本機提供，淨係讀，唔會改瀏覽器本身。

由 4.5.0 開始多咗「网络与代理」一組，檢查 hosts 檔案、部機開住嘅連接埠同代理環境變數。Windows 上面仲會睇 DNS、時間同步同遠端存取，
另外有「系统与安全」一組，睇 Windows 嘅安全設定、啟用狀態、開發者模式、管理員帳戶同虛擬機特徵。

由 5.0.0 開始，有一部伺服器將流量轉去另一部嗰陣，呢頁會多咗「真实延迟」總掣。呢種線路上面，網站量到嘅 TCP 延遲係最後嗰部嘅，得幾毫秒，
TLS 延遲就係你嘅，兩個一比就知係代理；開咗之後兩個一致。一個掣管兩部，兩部都要係 Mintyx 1.1.0 或以上，並且喺 Myntra 度配對咗，
第一跳要用 REALITY 或者 Naive 線路。代價係每條新連線多等一個來回。佢淨係管延遲，網站仲可能由第啲地方認出代理。

### 正在對話

喺 Windows 同 macOS 上面，首頁會顯示 Claude、Codex、Antigravity 各有幾多條對話同時行緊，分三級，數字可以自己校。撳入去睇到仲有邊啲軟件連緊
佢哋：編程軟件、睇剩餘額度嘅小工具、中轉、腳本，同埋大約連咗幾多次。淨係統計同提醒，唔會攔任何連線，數據嚟自呢部電腦上面嘅記錄；各家都冇公佈過
幾多條先算安全。由 4.5.0 開始，喺 Windows 上面鎖咗螢幕之後，或者部電腦俾人遠端控制緊嗰陣，仲有對話行緊都會提你。

### 流量同上網記錄

電腦版喺首頁撳「流量」卡片，或者打開「设置」入面嘅「流量」，就睇到呢一頁。由 4.4.3 開始有，4.4.4 開始兩部分合成一頁。

- **用量。** 按日、週、月、年畫圖，列出每個軟件、每部伺服器、每個網站各用咗幾多。撳一個軟件，就淨係睇佢行咗邊啲伺服器、
  上咗邊啲網站。預設唔記錄，撳「开始统计」先至開始。記錄淨係放喺呢部電腦，唔會入備份，隨時可以清空；每個鐘嘅明細留 35 日，再早啲嘅按日合併。
- **上網記錄（「联网记录」）。** 每條都寫明係邊個軟件發嘅、去咗邊個網站、行咗邊部伺服器，可以按軟件、伺服器同狀態篩選，亦可以搜域名。淨係留今次打開
  Myntra 之後最近嘅 2000 條，唔會寫入硬碟。

### 自己嘅伺服器，好似桌面噉打開

- **喺 Myntra 入面管理自己嘅伺服器。** 用 [Mintyx](https://github.com/Link2theWorld/mintyx) 部署同配對咗嘅伺服器，會喺「服务器」頁嘅「我管理的」度出現。
  概覽會話你知伺服器正唔正常、邊度要整，線路、訪客、出口同分流、應用、攻擊記錄同日誌都喺呢度管，唔使另外開瀏覽器。
- **每部伺服器一張桌面。** 視窗夠闊嗰陣，每部伺服器係一張好似 macOS 噉嘅桌面，各項功能同伺服器上面嘅應用各開一個視窗，活動監視器會畫出 CPU、
  記憶體、磁碟同網絡嘅用量。伺服器係 Mintyx v0.9.1 或者更新版本，仲可以喺桌面度開終端機，撳圖示開裝好嘅軟件；v1.0.0 或者更新版本，檔案、
  Docker、網站、工作管理、流量統計同測速都有自己嘅視窗，唔使打指令。
- **喺自己嘅伺服器上面用 Claude Code、Codex 同 Hermes Agent。** 喺伺服器嘅「应用中心」度裝。Claude Code 同 Codex 嘅登入、換模型、更新、揀
  資料夾啟動都係撳掣，對話本身仍然喺終端機入面，帳號要自己準備。呢啲掣要 Myntra 4.2.0 或者更新版本，伺服器上面嘅 Mintyx 要係 v1.0.0 或者
  更新版本。斷網保護淨係管裝咗 Myntra 嘅呢部電腦，唔管伺服器。
- **登入鎖匙同備份。** Mac 上面可以改用登入鎖匙同 Touch ID 登入面板；備份可以連埋伺服器配對，用備份密碼加密，還原嗰陣亦可以淨係還原伺服器。

### 協定同線路

- **內置 NaiveProxy。** 經 HTTPS（HTTP/2）或者 QUIC 連去 NaiveProxy 伺服器，底層係經 [cronet-go](https://github.com/SagerNet/cronet-go)
  調用嘅 Chromium 網絡棧。
- **一個開關轉兩種分流。** 全局（預設）全部行伺服器；「国内直连」畀中國大陸嘅目標直接連（包括微信喺中國大陸以外連嘅騰訊伺服器），其他行伺服器。
  全局模式下開唔到中國大陸嘅網站，多數係伺服器攔咗佢哋（好多伺服器會攔 `geosite:cn`，早期部署嘅 Mintyx 都係預設攔），喺伺服器度閂咗呢項攔截
  就得，睇[遇到問題](#遇到問題)。行 AI 助手嘅電腦請用全局模式。
- **一眼睇得明嘅首頁。** 世界地圖畫出流量由呢部電腦去到出口嘅線路。鏈式代理（`dialer-proxy`）嘅每一跳都會畫出嚟，連咗之後條線會流動。下面一個大掣
  負責連線同斷線，隔籬係出口 IP、有網速嘅「流量」卡片、分流開關同嚴格模式開關。每部伺服器係一面國旗，撳一下就轉過去，仲可以轉協定。撳地圖上面嘅出口，可以睇到
  伺服器用咩協定連去佢（伺服器要已經配對）。貼上分享連結就可以加伺服器。

## 防洩漏係點做到嘅

| 程式可能會試嘅路 | Myntra 點處理 |
| --- | --- |
| 無視系統代理 | 所有流量都俾 TUN 接管，嚴格路由保證 TUN 話事。 |
| 綁實體網卡或者開原始通訊端 | 唔係由 TUN 出去嘅封包都俾防火牆攔低。 |
| 走去問網絡供應商嘅 DNS | 隧道外面嘅 53 埠俾人攔住。TUN 用 fake-ip 回應，真正嘅解析喺伺服器嗰邊做，或者經隧道入面嘅 DoH 做。 |
| IPv6 | 拒絕。 |
| WebRTC、STUN 等 UDP | 交畀同一部伺服器上面配對嘅 UDP 節點，冇就拒絕。 |
| 核心死咗 | 防火牆規則命長過核心，部機保持斷網，唔會裸奔。 |

仍然可以喺隧道外面行嘅淨係得：本機回送、DHCP 同鄰居探索、局域網白名單入面嘅裝置，同埋核心自己嘅連線（連去伺服器嘅，同[局限](#局限)度列出嘅幾種）。

更多細節睇[知識庫](docs/README.md)。

## 支援嘅連結

喺首頁撳「＋」，貼上訂閱連結或者分享連結。掃二維碼、揀檔案呢啲方法喺「服务器」頁。

```text
naive+https://user:password@example.com:443#東京
naive+quic://user:password@example.com:443#東京
hysteria2://password@example.com:443#東京-UDP
```

Hysteria2（`hy2://`、`hysteria2://`）、TUIC、VLESS、VMess、Trojan、Shadowsocks、AnyTLS 同 SOCKS 連結都用得。
NaiveProxy 節點同佢嘅 UDP 節點填同一個伺服器地址，Myntra 會自動配對。

## 常見問題

### 點樣防止 AI 助手漏咗我嘅真實 IP？

電腦連上 Myntra，再用冇管理員權限嘅普通帳戶行 AI 助手。Claude Code、Codex、Cursor 就算無視代理設定、綁實體網卡、自己開 UDP 通訊端，唔行隧道
嘅流量都照樣俾防火牆攔低。分流要用全局模式：「国内直连」模式下，AI 助手去中國大陸嘅網站嗰陣都係直連。

### Myntra 防唔防到 DNS 洩漏、IPv6 洩漏同 WebRTC 洩漏？

防到。隧道外面嘅明文 DNS 會攔低，解析喺伺服器嗰邊做；IPv6 直接拒絕；WebRTC / STUN 行同一部伺服器上面配對嘅 UDP 節點，冇就拒絕。細節睇
[防洩漏係點做到嘅](#防洩漏係點做到嘅)。

### 斷咗線或者核心死咗會點？

部機保持斷網。斷網保護做喺 Windows 篩選平台（WFP）、pf 或者 nftables 入面，唔係喺 App 入面，所以核心死咗佢都仲喺度，由開機一直守到 Myntra 接手。

### 刪咗 Myntra 之後部電腦上唔到網點算？

Myntra 仲裝住嘅話，喺佢嘅設定度閂咗嚴格模式就得。已經刪咗嘅，照下面做，唔使上網：

1. 閂咗行緊嘅 AI 助手先。搞掂之後，呢部電腦唔再受 Myntra 保護，會用真實 IP 直接上網。
2. Myntra 仲開住嘅話，右撳右下角嘅系統匣圖示（macOS 係選單列圖示），揀「退出」。淨係閂視窗唔算。
3. 用另一部電腦開呢一頁，將下面嘅指令存做文字檔，用 USB 手指抄過嚟，再複製貼上。淨係得手機嘅話，轉做英文輸入法照住打。

- **Windows 可攜版（4.4.0 到 4.4.5）**：刪資料夾之前，撳兩下入面嘅 `Uninstall Myntra.exe`，撳「是」，再撳 Enter。如果彈出
  「Windows 已保護您的電腦」，撳「其他資訊」→「仍要執行」。見到「卸载完成」之後，就可以刪咗個資料夾。資料夾已經刪咗嘅，將
  同一個壓縮檔再解壓一次，放邊度都得，行入面嘅呢個程式，效果一樣。4.3.0 同更早嘅版本睇下一條。
- **Windows**：右撳「開始」掣，揀寫住「系統管理員」嗰一項，撳「是」。貼上呢一行，撳 Enter：

  ```powershell
  powershell -NoProfile -Command "Set-Variable ErrorActionPreference Stop; cd -LiteralPath (Split-Path ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\MyntraConcordHelper').ImagePath -replace '^\W|\W? --owner-sid.*')); .\MyntraConcordHelper uninstall; .\MyntraConcordHelper --release-kill-switch"
  ```

  自己打嘅話，打呢三行就得，每行撳一次 Enter：

  ```powershell
  cd "C:\Program Files\Myntra Concord"
  .\MyntraConcordHelper uninstall
  .\MyntraConcordHelper --release-kill-switch
  ```

  第一行話搵唔到路徑，多數係裝咗喺第二個資料夾：執行 `sc.exe qc MyntraConcordHelper`，睇 `BINARY_PATH_NAME` 後面係邊個資料夾，
  再將第一行換做佢，好似 `pushd "C:\Users\Me\Downloads\Myntra"` 噉。

  乜都冇顯示就係搞掂咗。出現 `os error 5`，即係個視窗唔係管理員嘅，重新打開再嚟一次。出現其他錯誤，睇吓有冇打錯先。
  個網仲係唔通嘅話，用另一部裝置下載修復工具 [MyntraRepair-windows-amd64.exe](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-amd64.exe)
  （ARM 電腦用 [arm64 版](https://github.com/Link2theWorld/Myntra/releases/download/concord-v4.4.0/MyntraRepair-windows-arm64.exe)），
  抄過嚟撳兩下，撳「是」。如果彈出「Windows 已保護您的電腦」，撳「其他資訊」→「仍要執行」。
- **macOS**：用管理員帳戶開「終端機」，貼上呢一行，撳 Enter，再輸入開機密碼（輸入嗰陣畫面唔會顯示）：

  ```bash
  h='/Library/Application Support/Myntra Concord/MyntraConcordHelper'; sudo "$h" --release-kill-switch && sudo "$h" uninstall
  ```

  輸完密碼乜都冇顯示就係搞掂咗。出現 `command not found`、個網仲係唔通嘅話，用另一部裝置下載修復工具
  [MyntraRepair-macos.zip](https://github.com/Link2theWorld/Myntra/releases/download/v2.4.0/MyntraRepair-macos.zip)，
  抄過嚟解壓，撳兩下 `MyntraRepair.command`，輸入開機密碼。系統話開唔到嘅話，喺「終端機」度打 `sudo sh `（最尾有個空格），將
  `MyntraRepair.command` 拖入視窗，撳 Enter，再輸入開機密碼。
- **Linux（Myntra Concord）**：軟件仲裝住嘅話，行：

  ```bash
  sudo /usr/libexec/myntra-concord/MyntraConcordHelper --repair
  ```

  檔案已經手動刪咗嘅，行呢一行：

  ```bash
  sudo sh -c 'systemctl disable --now myntra-concord-helper.service myntra-concord-bootguard.service 2>/dev/null; rm -f /etc/systemd/system/myntra-concord-helper.service /etc/systemd/system/myntra-concord-bootguard.service; systemctl daemon-reload 2>/dev/null; nft delete table inet myntra_killswitch 2>/dev/null; resolvectl revert myntra0 2>/dev/null; rm -rf /etc/myntra-concord /var/lib/myntra-concord /run/myntra-concord; true'
  ```

仲係上唔到網嘅話，重新開機一次。

瀏覽器仲係開唔到網頁嘅話，多數係系統代理仲開住，指住已經刪咗嘅 Myntra。Windows 喺「設定」→「網路和網際網路」→「Proxy」度閂咗
「使用 Proxy 伺服器」；macOS 喺「系統設定」→「網絡」→用緊嗰個網絡→「詳細資訊」→「代理伺服器」度，將開住嘅全部閂晒。

點解會斷網：開住嚴格模式就刪咗 Myntra，或者冇用解除安裝程式（Linux 上面係套件管理員）直接刪咗檔案，斷網攔截會留喺部電腦度，
局域網都攔埋，淨係加咗入白名單嘅裝置例外。上面嘅方法會撤走攔截、閂咗嚴格模式，喺 Windows 上面仲會還原 WSL 嘅網絡設定。
修復工具嘅原始碼喺 [`core/cmd/repair`](core/cmd/repair)。

### Myntra 係咪 VPN？要唔要自己有伺服器？

佢唔係 VPN 服務，唔提供伺服器，你要自己有一部。佢用 TUN 接管全部流量，效果上等於有斷網保護嘅全局 VPN。最方便係用
[Mintyx](https://github.com/Link2theWorld/mintyx) 部署一部，睇[快速開始](#快速開始)。用 NaiveProxy 嘅話，最好喺同一部機上面再開一個 Hysteria2
或者 TUIC 節點載 UDP。

### Myntra 同 Clash 客戶端有咩唔同？

Myntra 專注將流量留喺隧道入面。佢冇系統代理模式：TUN 同嚴格路由一直開住，防火牆攔住走甩隧道嘅流量，預設禁止連局域網，仲內置 NaiveProxy。

### 同印度嘅服裝電商 Myntra 有冇關係？

冇。呢個項目同印度嘅服裝電商 Myntra 冇關係。

## 同其他客戶端有咩唔同

| 防護範圍 | Myntra | 普通 Clash 客戶端 | 常見商業 VPN |
| --- | --- | --- | --- |
| **防火牆級斷網保護** | Windows WFP / macOS pf / Linux nftables，核心死咗或者開機之前仍然有效 | 通常淨係靠 TUN 路由，程式綁實體網卡就繞得過 | 睇廠商點做 |
| **NaiveProxy（Chromium 棧）** | 內置 `cronet-go`（HTTP/2 &amp; QUIC） | 通常冇內置 | 極少支援 |
| **WebRTC / UDP 防洩漏** | 同一部伺服器嘅 Hysteria2 / TUIC 配對載，冇節點就直接拒絕 | 睇規則同協定設定 | 淨係行 VPN 通道 |
| **Windows WSL 2 防護** | 固定 VirtioProxy 原則 + Hyper-V 防火牆攔截 | NAT 模式下容易洩漏 | 通常要手動設定 |
| **局域網隔離** | 預設攔截，需要先加入白名單 | 預設放行 | 做法唔一 |
| **配套自建伺服器** | [Mintyx](https://github.com/Link2theWorld/mintyx) 一撳部署同自動配對，喺 Myntra 度管理 | 手動匯入訂閱 | 封閉伺服器 |

## 禁止用途

Myntra 淨係為咗個人喺自己電腦上面保護私隱而做。以下用途一律禁止：

- 喺中國大陸使用。
- 批量註冊、養號、囤號，或者營運號池。
- 蒸餾 AI 模型，包括批量採集模型嘅回答，攞去訓練第啲模型。
- 買賣、出租、共用帳號，或者轉售、中轉 API。
- 避開服務商嘅封禁或者風控，包括俾人封咗之後換號、換 IP 繼續用。
- 刷量、刷單、薅羊毛、撞庫、惡意爬取等自動化濫用。
- 詐騙、賭博、洗黑錢、傳播違法資訊，同埋其他違反當地法律嘅活動。

對於呢啲用途，本項目唔提供任何幫助。相關嘅 Issue、Pull Request 同查詢一律直接閂咗，唔會回覆。Myntra 亦唔會為批量同多帳號做任何功能：多開、按程序分配唔同出口、IP 輪換、指令行版，呢類需求一概唔接受。將 Myntra 用喺上述用途嘅人，自行承擔全部法律責任，同本項目同開發者無關。

官方版本淨係由[本倉庫嘅發佈頁](https://github.com/Link2theWorld/Myntra/releases)同安裝檔自帶嘅軟件源提供。其他人複刻、修改或者重新打包嘅版本同本項目無關，本項目唔會為佢哋提供支援，亦反對攞佢哋做上述任何一種用途。

## 免責聲明

- Myntra 係免費嘅開源工具，唔提供伺服器、節點、訂閱或者網絡接入服務，亦同提供呢啲服務嘅人冇合作、代理或者擔保關係。
- 請先確認喺你所在嘅國家或者地區用佢係合法嘅。點用、有咩後果，都由你自己負責。
- 佢可以減少真實 IP 曝光嘅機會，但係唔保證匿名，亦唔保證帳號唔會俾人封，佢管唔到嘅情況睇[局限](#局限)。如果身份曝光會危及你嘅人身安全，請唔好
  淨係靠佢。
- 電腦版會改動系統嘅網絡同防火牆設定。斷網保護同嚴格模式生效嗰陣，部電腦可能上唔到網。解除安裝之前請先閂咗嚴格模式；刪咗之後仲上唔到網，睇
  [常見問題](#刪咗-myntra-之後部電腦上唔到網點算)。
- 軟件按「現狀」提供，唔附帶任何擔保。喺法律容許嘅最大範圍內，開發者同貢獻者唔會對使用或者用唔到佢造成嘅損失負責。
- 開發者唔會收集你嘅訂閱、節點、瀏覽記錄同日誌。查出口 IP、測試網絡同檢測指紋嗰陣會去第三方網站，對方會見到你當時用嘅 IP 地址；未連線嗰陣，嗰個就係
  你嘅真實 IP。

完整內容喺應用嘅「设置」→「免责声明」度，以每個版本附帶嘅為準。本聲明唔會限制 GPL-3.0 授予你嘅任何權利。

## 下載

### 支援嘅系統

| 系統 | 支援嘅版本 | 點裝 | 更新 |
| --- | --- | --- | --- |
| Windows | Windows 10 或以上，x64 同 ARM64 | 安裝檔 | x64 持續更新；ARM64 停喺 3.5.0 |
| macOS | macOS 12 或以上，Apple 晶片同 Intel | dmg | Apple 晶片持續更新；Intel 停喺 3.5.0 |
| Linux（deb 系） | Debian 13、Ubuntu 26.04，x86_64 | `.deb`，自帶 apt 軟件源 | 持續更新 |
| Linux（rpm 系） | Fedora，x86_64 | `.rpm`，自帶 dnf 軟件源 | 持續更新 |
| iOS | iOS 15 或以上，iPhone 同 iPad | 唔提供安裝檔，要用 Mac 同自己嘅 Apple 開發者帳號編譯簽名，睇 [ios/README_zh_CN.md](ios/README_zh_CN.md) | 自己由原始碼重新編譯 |
| 安卓 | Android 7.0 或以上 | `.apk`（arm64），喺[安卓版嘅發佈頁](https://github.com/Link2theWorld/Myntra/releases?q=android)下載，睇 [android/README_zh_CN.md](android/README_zh_CN.md)。**唔建議喺安卓手機上面用 AI 軟件，帳號可能會俾人封** | 有更新，版本號另外計 |

iOS 同安卓都唔畀應用自己設防火牆，所以手機版冇嚴格模式，斷網保護靠系統提供：iOS 上面預設開咗，安卓上面要去系統設定度開，睇[局限](#局限)。

### 下載安裝檔

去 [GitHub Releases](https://github.com/Link2theWorld/Myntra/releases/latest) 下載最新版本。

| 平台 | 檔案 |
| --- | --- |
| Windows 10 或以上，x64 | `Myntra-Concord-<版本>-windows-amd64-setup.exe` |
| macOS 12 或以上，Apple 晶片 | `Myntra-Concord-<版本>-macos-arm64.dmg` |
| Linux（Fedora，x86_64） | `Myntra-Concord-<版本>-linux-amd64.rpm` |
| Linux（Debian 13 或 Ubuntu 26.04，x86_64） | `Myntra-Concord-<版本>-linux-amd64.deb` |

下面呢啲平台停喺 Myntra Concord 3.5.0，之後嘅版本唔再提供，請去 [3.5.0 嘅發佈頁](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0) 下載。
佢哋嘅應用內更新亦都停喺 3.5.0。

| 平台 | 檔案 |
| --- | --- |
| Windows 10 或以上，ARM64 | `Myntra-Concord-3.5.0-windows-arm64-setup.exe`，或者 `-portable.zip` 可攜版 |
| macOS 12 或以上，Intel | `Myntra-Concord-3.5.0-macos-amd64.dmg` |

Windows 可攜版去到 4.4.5 為止，以後淨係出安裝檔，原因睇[局限](#局限)。轉做安裝版：退出 Myntra 先，行可攜版資料夾入面嘅
`Uninstall Myntra.exe`，再裝安裝檔。伺服器同設定都會留低，嚴格模式會喺呢一步閂咗，裝好之後再開返。每個版本都附帶 `SHA256SUMS` 檔案同佢嘅簽名。

- **macOS：** 打開 dmg，將 Myntra 拖入「應用程式」，再喺「應用程式」度開。直接喺 dmg 度開嘅話，斷網保護唔會生效。
- **Windows：** 安裝檔冇微軟嘅程式碼簽章，系統可能會提示「Windows 已保護您的電腦」。撳「其他資訊」，再撳「仍要執行」。
- **Linux（Fedora，Myntra Concord）：** 正式發佈嘅 `.rpm` 套件同 `dnf` 軟件源嘅中繼資料都用 **Myntra Concord rpm signing** GPG 鎖匙簽名
  （指紋 `E229C704ABB90E2264DB55830AA57416EDF040CF`，公鑰喺倉庫嘅
  [`linux/packaging/rpm/myntra-concord-rpm.asc`](linux/packaging/rpm/myntra-concord-rpm.asc) 同
  `https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc`），仲附帶 `Myntra-Concord-<版本>-SHA256SUMS` 同 `SHA256SUMS.sig`。
  匯入公鑰，再用 `dnf` 安裝：

  ```bash
  sudo rpm --import https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc
  sudo dnf install ./Myntra-Concord-<版本>-linux-amd64.rpm
  ```

  裝完會自動寫入 `/etc/yum.repos.d/myntra-concord.repo`（指去 GitHub Pages 上面有簽名嘅軟件源 `rpm/stable/` 同 `rpm/pre/`，開咗 `gpgcheck=1` 同
  `repo_gpgcheck=1`），之後可以用 `sudo dnf upgrade`、GNOME 軟件中心或者 Myntra Concord 嘅 Helper 應用內更新自動升級。第一次啟動嗰陣跟住 polkit
  提示完成管理員授權，用嚟註冊 Helper 服務同啟用 nftables 斷網保護。乾淨解除安裝（自動撤走斷網保護、移除 systemd 單元、刪除
  `inet myntra_killswitch` 表同還原 `resolvectl` DNS）：

  ```bash
  sudo dnf remove myntra-concord
  ```

- **Linux（Debian 13、Ubuntu 26.04，Myntra Concord）：** 淨係支援呢兩個版本。用 `apt` 安裝下載咗嘅 `.deb`：

  ```bash
  sudo apt install ./Myntra-Concord-<版本>-linux-amd64.deb
  ```

  裝完會自動寫入 `/etc/apt/sources.list.d/myntra-concord.sources` 同公鑰 `/usr/share/keyrings/myntra-concord.asc`，指去 GitHub Pages 上面嘅軟件源
  `deb/stable/` 同 `deb/pre/`。軟件源用上面同一把 **Myntra Concord rpm signing** 鎖匙簽名（指紋 `E229C704ABB90E2264DB55830AA57416EDF040CF`），之後可以用
  `sudo apt update && sudo apt upgrade`、系統嘅軟件更新程式或者 Myntra Concord 嘅 Helper 應用內更新升級。`.deb` 檔案本身冇 GPG 簽名，下載之後可以用
  `Myntra-Concord-<版本>-SHA256SUMS` 同 `SHA256SUMS.sig` 核對。佢依賴 `systemd-resolved`：Ubuntu 預設就裝咗；Debian 13 預設冇，安裝嗰陣會一齊裝埋，
  佢會接管 `/etc/resolv.conf`。第一次啟動嗰陣跟住 polkit 提示完成管理員授權，用嚟註冊 Helper 服務同啟用 nftables 斷網保護。乾淨解除安裝（撤走斷網保護同
  Helper 服務，同時刪走軟件源設定）：

  ```bash
  sudo apt purge myntra-concord
  ```

- **iOS：** 唔提供安裝檔，App Store 淨係容許機構上架 VPN 應用。想喺 iPhone 或者 iPad 度用，要有一部 Mac 同付費嘅 Apple 開發者帳號，自己構建、簽名，步驟睇
  [ios/README_zh_CN.md](ios/README_zh_CN.md)。裝新版本之前要先斷開 Myntra 嘅連線。
- **安卓：** 喺[安卓版嘅發佈頁](https://github.com/Link2theWorld/Myntra/releases?q=android)下載 `.apk`，傳去手機度開，再去系統設定度開斷網保護，步驟睇
  [android/README_zh_CN.md](android/README_zh_CN.md)。唔建議喺安卓手機上面用 AI 軟件（例如 Claude、ChatGPT），帳號可能會俾人封：安卓軟件讀到手機嘅語言、
  時區同 SIM 卡資料，亦都睇得出手機開住 VPN，呢啲 Myntra 都改唔到，亦都遮唔住。

## 由原始碼構建

需要 [Flutter](https://docs.flutter.dev/get-started/install) 3.50、[Go](https://go.dev/dl/) 1.27，同埋用 rustup 裝嘅 [Rust](https://rustup.rs/)。每個平台都要喺
對應嘅系統上面構建。

```bash
git clone --recursive https://github.com/Link2theWorld/Myntra.git
cd Myntra
flutter pub get
dart tool/package.dart                    # Windows 出安裝檔同可攜版，macOS 出 dmg
dart tool/package.dart --targets=zip      # 淨係出 Windows 可攜版，唔使 Inno Setup
```

產物喺 `dist/` 目錄。Go 核心、NaiveProxy 庫同 Rust Helper 會喺 Flutter 構建嗰陣一齊編譯。Windows 安裝檔需要
[Inno Setup](https://jrsoftware.org/isinfo.php) 6；macOS 需要 Xcode 同 Node.js。

iOS 版唔提供下載：App Store 淨係容許機構上架 VPN 應用。[ios/README_zh_CN.md](ios/README_zh_CN.md) 講咗點樣自己構建 iOS 版，同埋用自己嘅 Apple 開發者帳號
簽名。安卓版都可以自己構建，睇 [android/README_zh_CN.md](android/README_zh_CN.md)。

## 局限

- 安裝防火牆規則要管理員權限，有同樣權限嘅程序都可以刪走佢哋。請用普通帳戶行 AI 助手同唔信得過嘅工具。
- macOS 上面，由 4.1.1 開始斷網保護淨係放行 Myntra 自己嘅核心。Intel Mac 停喺 3.5.0，嗰一版嘅 pf 規則會放行 root 擁有嘅所有連線，所以喺呢啲 Mac 上面，用
  root 行嘅程式可以繞過斷網保護。
- macOS 上面嘅斷網保護要管理員帳戶，而且應用要擺喺「應用程式」度行，唔可以直接喺安裝映像檔度開。
- 核心淨係聽裝喺佢隔籬嗰個 Myntra 應用嘅指令（macOS 上面係安裝佢嗰份管理員副本嘅應用），靠檔案認出呢個應用，所以呢項檢查嘅穩陣程度，淨係同應用檔案嘅權限一樣。
  會原地自我更新嘅 macOS 應用，啲檔案你自己就改得到。Windows 上面呢啲檔案仲包括 Helper，佢係每次開機都用 SYSTEM 身份啟動嘅服務，所以由 4.5.0 開始，
  Helper 淨係會由 Program Files 或者其他得管理員先改得到嘅資料夾度行。裝喺第二度，就用唔到 TUN 同斷網保護，可攜版亦都因為噉唔再提供。就算裝喺 Program Files，呢項檢查都淨係認得發指令嘅係邊個程式，認唔出程式入面行緊邊個嘅程式碼，所以用你身份行嘅程式仍然可以
  將自己嘅程式碼放入 Myntra 度行，再由嗰度指揮有管理員權限嘅核心。macOS 上面唔理裝喺邊，呢項檢查都擋唔住用你身份行嘅程式。
- iOS 唔畀應用用防火牆，所以 iOS 版冇嚴格模式，斷網保護靠系統實現：隧道意外斷咗會自動重連，連返之前流量會俾佢攔住。區域網、電話同推送通知唔經過佢；你自己斷開連線之後，流量會直連。其他唔同之處睇
  [iOS 版嘅說明](ios/README_zh_CN.md#ios-版的不同之处)。
- 安卓版嘅斷網保護由系統提供，要自己去系統嘅 VPN 設定度開；冇開嘅話，斷線或者出錯之後流量會直連。安卓版亦都冇嚴格模式。安卓軟件讀到手機嘅 SIM 卡、時區等資料，亦都
  睇得出開住 VPN，所以唔建議喺安卓手機上面用 AI 軟件，帳號可能會俾人封。其他唔同之處睇[安卓版嘅說明](android/README_zh_CN.md#安卓版的不同之处)。
- 「国内直连」模式下，中國大陸嘅目標會見到你嘅真實 IP，呢個模式本來就係噉設計。介意嘅話請用全局模式。
- 唔開嚴格模式嗰陣，中斷連線、退出，或者冇開自動連線就啟動 Myntra，流量都會直接連出去，直到下次重新開機，而且唔使管理員授權。撳得到 Myntra 自己啲掣嘅程式都做得到。
- 嚴格模式（Windows 安裝版、macOS 同 Linux / Myntra Concord）塞咗呢個窿。開住嗰陣，Myntra 連上之前乜都出唔到去，核心自己嘅連線都一樣，所以訂閱、更新同測速都要等
  連咗先得。放行直連要管理員批准，一直到 Myntra 再次連線或者啟動、又或者電腦重新開機為止。開嚴格模式唔使任何人批准，所以其他程式都可以將佢開咗，搞到部電腦斷網。
  Windows 嘅管理員提示淨係寫 MyntraConcordHelper：唔係你自己發起嘅管理員提示，一律拒絕。
- 伺服器、設定同局域網白名單你改得，用你身份行嘅 AI 助手都改得：佢可以加一部自己控制嘅伺服器，嗰部伺服器就見到你嘅真實 IP；亦都可以放行路由器，噉任何程式都可以經
  UPnP 或者 NAT-PMP 問路由器攞到你嘅公網 IP。嚴格模式下，局域網白名單淨係可以留喺開嚴格模式嗰陣嘅範圍之內。
- Windows 上面，由外面連入嚟而且接受咗嘅連線同佢嘅回包唔會攔。macOS 上面，由 4.1.1 開始，攔截生效嗰陣其他裝置可能連唔到呢部 Mac 嘅檔案共享同遠端登入，要用就將
  對方加入局域網白名單。
- 策略組入面 `DIRECT` 成員嘅健康檢查，同埋隧道建立之前核心下載 geodata，都會直接連出去。
- **Linux 安裝套件範圍：** **Myntra Concord** 淨係有 `x86_64` 套件：畀 Fedora 嘅 GPG 簽名 `.rpm`
  （`Myntra-Concord-<版本>-linux-amd64.rpm`，簽名指紋 `E229C704ABB90E2264DB55830AA57416EDF040CF`），同畀 Debian 13、Ubuntu 26.04 嘅 `.deb`
  （`Myntra-Concord-<版本>-linux-amd64.deb`，淨係支援呢兩個版本），唔提供 AppImage 或者 `arm64` 套件。唔做 AppImage 係因為佢嘅 FUSE 掛載帶 `nosuid`，而且喺用戶
  寫得入嘅檔案入面，冇辦法安全噉安裝或者行特權 Helper。
- **Linux 防火牆重新載入嘅空窗：** 會清空或者換走核心 nftables 規則集嘅操作（例如 `firewall-cmd --reload`、`systemctl restart nftables` 或者
  `nft flush ruleset`）會暫時清走 Myntra 嘅 `inet myntra_killswitch` 表。Helper 會留意住規則表俾人移除，然後自動重新落返，但係清空同重新生效之間，避免唔到有一段好短
  嘅空窗——嗰陣如果隧道未連線，封包可能會直連漏出去。另外，任何有 root 權限嘅程序都可以改或者刪走呢個 nftables 表。
- **冇裝 AppIndicator 擴充嘅 GNOME 桌面：** 預設冇裝 AppIndicator / StatusNotifier 擴充嘅 GNOME 桌面（例如 Fedora Workstation 同 Debian 13；Ubuntu 自帶呢個擴充），
  唔會顯示系統匣圖示。閂咗視窗之後應用會留喺背景，再喺應用啟動器開 **Myntra Concord**（或者行 `myntra-concord`）就可以叫返個視窗出嚟。
- **Linux 更新方式：** 用 `.rpm` 安裝而且特權 Helper 就緒嗰陣，應用內更新同回復舊版會先同時核對 `SHA256SUMS`/`.sig` 同固定嘅 RPM GPG 簽名
  （`E229C704ABB90E2264DB55830AA57416EDF040CF`），再經 Helper 用 `dnf` 安裝本機 `.rpm`（斷網保護生效期間都用得）；亦可以直接經
  `/etc/yum.repos.d/myntra-concord.repo` 設定嘅 GitHub Pages 簽名軟件源（`rpm/stable/`、`rpm/pre/`）用 `dnf upgrade` 或者 GNOME 軟件中心升級。用 `.deb` 安裝嘅話，Helper
  先核對 `SHA256SUMS`/`.sig`，再核對套件名、架構同版本，然後用 `apt-get` 安裝本機 `.deb`（斷網保護生效期間都用得；Ubuntu 嘅自動更新霸住套件鎖嗰陣會等佢完）；亦可以用
  `apt upgrade` 由 `deb/stable/`、`deb/pre/` 升級。Helper 用唔到嗰陣，應用內更新會改為開 GitHub 發佈下載頁。
- **Linux 解除安裝同手動刪檔案之後點恢復：** 用 `sudo dnf remove myntra-concord` 或者 `sudo apt purge myntra-concord` 正常解除安裝，會自動撤走斷網保護、刪除
  `myntra-concord-helper.service` 同 `myntra-concord-bootguard.service`、`inet myntra_killswitch` 表，同埋還原 `myntra0` 上面嘅 `resolvectl` DNS。如果開住嚴格模式但手動
  刪咗檔案，請跟[常見問題](#刪咗-myntra-之後部電腦上唔到網點算)入面嘅 Linux 應急修復指令恢復網絡。
- Windows 沙箱、接喺預設交換器上面嘅 Hyper-V 虛擬機、橋接模式嘅 VMware 或者 VirtualBox 虛擬機唔喺保護範圍入面。
- Windows 解除安裝程式會刪走 Helper 服務、撤走攔截、閂咗嚴格模式，仲會盡量將 WSL 原則同 WSL 嘅 Hyper-V 防火牆設定還原到 Myntra 改之前噉，管理員之後改過嘅除外。4.4.0 到 4.4.5 可攜版入面嘅 `Uninstall Myntra.exe` 都會做呢啲。兩樣都冇用、直接刪走 Myntra，呢啲都會留低。macOS 上面直接刪咗個應用，攔截、用 root 行嘅 Helper 同佢嗰份核心都會留低，管理員帳戶下面嘅程式
  淨係要擺去應用原本嘅位置就可以指揮呢個 Helper。要噉樣刪嘅話，退出 Myntra 先，行[常見問題](#刪咗-myntra-之後部電腦上唔到網點算)入面嗰句指令，然後先刪檔案；已經刪咗嘅，用同一句
  指令清理。降級到冇 WSL 防護嘅版本，WSL 原則同防火牆設定會留低，而舊版本撤銷唔到：解除安裝咗新版先好裝舊版，已經裝咗嘅用常見問題入面嘅修復工具。

## 鳴謝

多謝 [FlClash](https://github.com/chen08209/FlClash) 貢獻者提供以 GPL-3.0 發佈嘅原始程式碼，多謝 [Concord](https://github.com/concord-net/concord) 提供電腦版嘅代理核心，
同埋 [mihomo](https://github.com/MetaCubeX/mihomo) 提供 iOS 版、安卓版同早期電腦版嘅核心。NaiveProxy 支援嚟自
[NaiveProxy](https://github.com/klzgrad/naiveproxy) 同 [cronet-go](https://github.com/SagerNet/cronet-go)。

## 授權

Myntra 以 [GPL-3.0 授權](LICENSE) 發佈。

## 聯絡

用法同功能建議請去[討論區](https://github.com/Link2theWorld/Myntra/discussions)，軟件出錯請[提交問題回報](https://github.com/Link2theWorld/Myntra/issues/new/choose)，
亦歡迎 Pull Request；其他事請電郵去 [i@fand.dev](mailto:i@fand.dev)。

<p align="center"><a href="https://github.com/Link2theWorld">Link to the World</a></p>

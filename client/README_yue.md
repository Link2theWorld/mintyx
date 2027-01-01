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

遇到問題，睇[常見問題](#常見問題)。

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

## 下載

去[下載頁](https://github.com/Link2theWorld/Myntra/releases/latest)，睇你用咩裝置，揀一個檔案：

| 你嘅裝置 | 揀邊個 |
| --- | --- |
| Windows 10 或以上（x64） | 個名以 `windows-amd64-setup.exe` 結尾嗰個 |
| 蘋果電腦，M1 或者更新嘅晶片，macOS 12 或以上 | 個名以 `macos-arm64.dmg` 結尾嗰個 |
| Debian 13、Ubuntu 26.04（x86_64） | 個名以 `linux-amd64.deb` 結尾嗰個 |
| Fedora（x86_64） | 個名以 `linux-amd64.rpm` 結尾嗰個 |
| 安卓 7.0 或以上 | 喺[安卓版嘅發佈頁](https://github.com/Link2theWorld/Myntra/releases?q=android)下載 `.apk`，步驟睇[安卓版嘅說明](android/README_zh_CN.md) |
| iPhone 同 iPad，iOS 15 或以上 | 冇安裝檔，要用 Mac 自己編譯，步驟睇 [iOS 版嘅說明](ios/README_zh_CN.md) |

<details>
<summary><b>Windows 同蘋果電腦：安裝嗰陣要留意嘅</b></summary>

- **Windows**：安裝檔冇微軟嘅程式碼簽章，系統可能會提示「Windows 已保護您的電腦」。撳「其他資訊」，再撳「仍要執行」。
- **蘋果電腦**：將 Myntra 拖入「應用程式」，再喺嗰度開。直接喺 dmg 度開嘅話，斷網保護唔會生效。
- **之前用 Windows 可攜版嘅**：可攜版去到 4.4.5 為止。退出 Myntra 先，行可攜版資料夾入面嘅 `Uninstall Myntra.exe`，再裝安裝檔。伺服器同設定都會留低，嚴格模式要自己開返。

</details>

<details>
<summary><b>Linux：安裝同解除安裝</b></summary>

**Debian 13、Ubuntu 26.04**

```bash
sudo apt install ./Myntra-Concord-<版本>-linux-amd64.deb
```

Debian 13 會一齊裝埋 `systemd-resolved`，由佢接管 `/etc/resolv.conf`。解除安裝：

```bash
sudo apt purge myntra-concord
```

**Fedora**

```bash
sudo rpm --import https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc
sudo dnf install ./Myntra-Concord-<版本>-linux-amd64.rpm
```

解除安裝：

```bash
sudo dnf remove myntra-concord
```

第一次開嗰陣，跟住提示用管理員密碼授權，呢步係裝緊斷網保護。以後跟住系統更新一齊升級，亦可以喺 Myntra 入面更新。

</details>

<details>
<summary><b>舊電腦：Intel 晶片嘅 Mac 同 ARM 版 Windows</b></summary>

呢兩種停喺 3.5.0，以後唔再更新。請去 [3.5.0 嘅發佈頁](https://github.com/Link2theWorld/Myntra/releases/tag/concord-v3.5.0)下載：

- Intel 晶片嘅 Mac：`Myntra-Concord-3.5.0-macos-amd64.dmg`
- ARM 版 Windows：`Myntra-Concord-3.5.0-windows-arm64-setup.exe`

</details>

<details>
<summary><b>畀開發者：由原始碼構建</b></summary>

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

iOS 版睇 [ios/README_zh_CN.md](ios/README_zh_CN.md)，安卓版睇 [android/README_zh_CN.md](android/README_zh_CN.md)。

</details>

## 功能

撳標題展開。

<details>
<summary><b>防洩漏</b>：唔行你伺服器嘅流量，由系統防火牆攔低</summary>

- **斷網保護。** 由開機開始一直攔到 Myntra 接手，核心死咗都照樣攔。中斷連線或者退出會放行到下次重新開機，斷線嗰陣首頁同系統匣圖示會顯示紅色警告。
- **嚴格模式。** 開咗之後，淨係要 Myntra 未連線就一直攔住，淨係管理員先可以放行直連或者閂咗佢。
- **一直接管成部電腦。** TUN 同嚴格路由長開，冇得淨係開系統代理。
- **DNS 同 IPv6。** 域名喺伺服器嗰邊解析，隧道外面嘅 53 埠 DNS 一律攔低；IPv6 直接停用。
- **WebRTC 同其他 UDP。** 行同一部伺服器，出口 IP 一致。線路本身載唔到 UDP（例如 NaiveProxy）嗰陣，交畀同一部伺服器上面嘅 Hysteria2、TUIC 或者 Hysteria 節點；冇呢啲節點就拒絕。「国内直连」模式下，軟件去中國大陸嘅 UDP 會直接連出去，瀏覽器嘅就唔會；iOS 分唔到係邊個 app，瀏覽器嘅都會直接連出去。
- **局域網預設都攔。** 要用路由器後台、NAS、打印機、投屏嘅話，喺「设置」→「常规」嘅局域網白名單度加。
- **Windows 上面嘅 WSL 2 都有保護。** WSL 太舊、管唔到嗰陣 Myntra 會提示，行 `wsl --update` 更新就得。
- **軟路由模式。** 網絡入面已經有外置軟路由嘅話，可以喺首頁開佢，Myntra 會中斷本機代理，流量跟系統網絡設定送出。Myntra 確認唔到實際出口，可能會露出真實 IP。嚴格模式下用唔到。

</details>

<details>
<summary><b>我嘅指紋</b>：睇吓網站同程式可以由呢部電腦讀到啲咩</summary>

Windows x64 同 Apple 晶片嘅 Mac 用得。

- 一撳就可以將系統嘅時區、語言同地區改到同出口所在地一致，或者同你揀嘅「角色」一致。
- 睇定位同廣告追蹤有冇開、電腦叫咩名、裝咗啲咩輸入法，會將你打嘅字傳去廠商嘅輸入法會標做高危。
- 列出後來裝入系統嘅根證書，唔要嘅可以直接刪走。發現「國際學術資源訪問通道」嘅根證書會標做高危，連線嗰陣會提你，因為經過嗰個通道嘅內容，對方可以解密。
- **軟件（「软件」，5.2.0 起）。** 列出呢部電腦上面會引起風控注意嘅軟件，認得 62 款。安卓模擬器、指紋瀏覽器、多開、按鍵精靈、改數據嘅工具同行緊嘅遠端控制軟件標紅；虛擬機、第啲代理、組網、抓包呢類標黃。淨係提示，唔會隱藏，亦唔會幫你刪。網頁基本上讀唔到呢份清單，喺上面唔等於會封號。
- 檢查 hosts 檔案、部機開住嘅連接埠、代理環境變數同遠端存取；Windows 上面仲會睇 DNS、時間同步、安全設定同虛擬機特徵。
- **真實延遲（「真实延迟」）。** 一部伺服器將流量轉去另一部嗰陣，網站量到嘅 TCP 延遲同 TLS 延遲夾唔到，一比就知係代理；開咗呢個掣之後兩個一致，代價係每條新連線多等一個來回。兩部都要係 Mintyx 1.1.0 或以上而且配對咗，第一跳要用 REALITY 或者 Naive 線路。佢淨係管延遲，網站仲可能由第啲地方認出代理。

</details>

<details>
<summary><b>正在對話</b>：睇 Claude、Codex、Antigravity 各有幾多條對話同時行緊</summary>

Windows 同 macOS 用得。首頁分三級顯示，數字可以自己校；撳入去睇到仲有邊啲軟件連緊佢哋、大約連咗幾多次。Windows 上面鎖咗螢幕之後，或者部電腦俾人遠端控制緊嗰陣，仲有對話行緊都會提你。

佢淨係統計同提醒，唔會攔任何連線，數據嚟自呢部電腦上面嘅記錄。各家都冇公佈過幾多條先算安全。

</details>

<details>
<summary><b>流量同上網記錄</b>：每個軟件用咗幾多、連咗去邊</summary>

電腦版喺首頁撳「流量」卡片打開。

- **用量。** 按日、週、月、年睇每個軟件、每部伺服器、每個網站用咗幾多。預設唔記錄，撳「开始统计」先至開始；記錄淨係放喺呢部電腦，隨時可以清空。
- **上網記錄（「联网记录」）。** 每條都寫明係邊個軟件發嘅、去咗邊個網站、行咗邊部伺服器。淨係留今次打開之後最近嘅 2000 條，唔會寫入硬碟。

</details>

<details>
<summary><b>自己嘅伺服器，好似桌面噉打開</b>：唔使打指令，亦唔使另外開瀏覽器</summary>

Windows x64 同 Apple 晶片嘅 Mac 用得。

- 用 [Mintyx](https://github.com/Link2theWorld/mintyx) 部署同配對咗嘅伺服器，會喺「服务器」頁嘅「我管理的」度出現。線路、訪客、出口同分流、應用、攻擊記錄同日誌都喺呢度管。
- 視窗夠闊嗰陣，每部伺服器係一張好似 macOS 噉嘅桌面。檔案、Docker、網站、工作管理、流量統計、測速同終端機都有自己嘅視窗。
- 喺伺服器嘅「应用中心」度可以裝 Claude Code、Codex 同 Hermes Agent。前兩個嘅登入、換模型、更新、揀資料夾啟動都係撳掣，對話仍然喺終端機入面，帳號要自己準備。
- 伺服器上面嘅 Mintyx 要係 v1.0.0 或者更新版本。斷網保護淨係管裝咗 Myntra 嘅呢部電腦，唔管伺服器。
- Mac 上面可以用登入鎖匙同 Touch ID 登入面板。備份可以連埋伺服器配對，用備份密碼加密。

</details>

<details>
<summary><b>線路同分流</b>：用得邊啲連結，「全局」同「国内直连」差喺邊</summary>

- **全局（預設）** 全部行伺服器。行 AI 助手嘅電腦請用呢個。
- **国内直连** 畀中國大陸嘅目標直接連（包括微信喺中國大陸以外連嘅騰訊伺服器），其他行伺服器。
- **加線路。** 喺首頁撳「＋」，貼上訂閱連結或者分享連結。支援 NaiveProxy、Hysteria2、TUIC、VLESS、VMess、Trojan、Shadowsocks、AnyTLS 同 SOCKS，亦支援鏈式代理（`dialer-proxy`）。

```text
naive+https://user:password@example.com:443#東京
naive+quic://user:password@example.com:443#東京
hysteria2://password@example.com:443#東京-UDP
```

NaiveProxy 節點同佢嘅 UDP 節點填同一個伺服器地址，Myntra 會自動配對。

</details>

<details>
<summary><b>防洩漏係點做到嘅</b></summary>

| 程式可能會試嘅路 | Myntra 點處理 |
| --- | --- |
| 無視系統代理 | 所有流量都俾 TUN 接管，嚴格路由保證 TUN 話事。 |
| 綁實體網卡或者開原始通訊端 | 唔係由 TUN 出去嘅封包都俾防火牆攔低。 |
| 走去問網絡供應商嘅 DNS | 隧道外面嘅 53 埠俾人攔住。TUN 用 fake-ip 回應，真正嘅解析喺伺服器嗰邊做，或者經隧道入面嘅 DoH 做。 |
| IPv6 | 拒絕。 |
| WebRTC、STUN 等 UDP | 交畀同一部伺服器上面配對嘅 UDP 節點，冇就拒絕。 |
| 核心死咗 | 防火牆規則命長過核心，部機保持斷網，唔會裸奔。 |

電腦版嘅防火牆，Windows 用 WFP，macOS 用 pf，Linux 用 nftables。仍然可以喺隧道外面行嘅淨係得：本機回送、DHCP 同鄰居探索、局域網白名單入面嘅裝置，同埋核心自己嘅連線（連去伺服器嘅，同[局限](#局限)度列出嘅幾種）。更多細節睇[知識庫](docs/README.md)。

</details>

<details>
<summary><b>同其他客戶端有咩唔同</b></summary>

| 防護範圍 | Myntra | 普通 Clash 客戶端 | 常見商業 VPN |
| --- | --- | --- | --- |
| **防火牆級斷網保護** | Windows WFP / macOS pf / Linux nftables，核心死咗或者開機之前仍然有效 | 通常淨係靠 TUN 路由，程式綁實體網卡就繞得過 | 睇廠商點做 |
| **NaiveProxy** | 核心自帶（HTTP/2 &amp; QUIC），TLS 握手照 Chrome 159 | 通常冇內置 | 極少支援 |
| **WebRTC / UDP 防洩漏** | 同一部伺服器嘅 Hysteria2 / TUIC 配對載，冇節點就直接拒絕 | 睇規則同協定設定 | 淨係行 VPN 通道 |
| **Windows WSL 2 防護** | 固定 VirtioProxy 原則 + Hyper-V 防火牆攔截 | NAT 模式下容易洩漏 | 通常要手動設定 |
| **局域網隔離** | 預設攔截，需要先加入白名單 | 預設放行 | 做法唔一 |
| **配套自建伺服器** | [Mintyx](https://github.com/Link2theWorld/mintyx) 一撳部署同自動配對，喺 Myntra 度管理 | 手動匯入訂閱 | 封閉伺服器 |

</details>

## 核心同協定

電腦版嘅核心分兩個分支：

| 分支 | 核心 | 而家 |
| --- | --- | --- |
| `main` | 基於 [Concord](https://github.com/concord-net/concord) | 而家下載到嘅正式版就係佢 |
| `dev` | 自己寫嘅 [Mynthe](https://github.com/Link2theWorld/mynthe)，原始碼公開 | 準備緊，未有得下載 |

<details>
<summary><b>兩個核心嘅對比</b>：Mynthe 啱啱啟動嗰陣用嘅記憶體大約係 Concord 嘅一半</summary>

數字全部都係越細越好。

| 項目 | Concord（`main`） | Mynthe（`dev`） |
| --- | --- | --- |
| 啱啱啟動嘅記憶體 | 21.8 MB | **11.7 MB** |
| 開住一千條閒置連線嘅記憶體 | 38.4 MB | **23.6 MB** |
| 八個檔案同時下載，處理器用時 | 0.50 秒 | **0.23 秒** |
| 八個檔案同時下載，總共用時 | 1.98 秒 | **1.85 秒** |
| 五百個細請求，處理器用時 | **0.21 秒** | 0.24 秒 |
| Hysteria2 線路突然斷咗，幾耐開得返新網頁 | 30 秒 | **2.5 秒** |
| 丟包 3% 嗰陣上載 5 MB（WireGuard） | 15 秒 | **2.6 秒** |

頭五項行 VLESS。全部喺一部三核嘅 Linux 伺服器入面測，唔等於上網嘅速度。Mynthe 啱啱出第一個公開版本，未有外面嘅人做過安全審計。[全部數字](https://github.com/Link2theWorld/mynthe/blob/main/e2e/results/2027-01-01.json)

</details>

<details>
<summary><b>我哋自己嘅協定 2Simple</b>：比 NaiveProxy 更加似真瀏覽器，丟包嗰陣上載快好多</summary>

[2Simple](https://github.com/Link2theWorld/2simple) 係我哋自己做嘅加密傳輸協定，要等 `dev` 換咗 Mynthe 先可以喺 Myntra 用，`main` 用唔到。

| 項目 | 2Simple | NaiveProxy |
| --- | --- | --- |
| 淨係睇連線開頭，俾人認出唔係瀏覽器 | **43%** | 100% |
| 睇晒成條連線，俾人認出唔係瀏覽器 | **86%** | 100% |
| 丟包 1% 嗰陣上載 4 MB | **2.5～4.2 秒** | 14～21 秒 |
| 丟包 5% 嗰陣上載 2 MB | **7～10 秒** | 35～42 秒 |
| 丟包嗰陣同時開 50 條細連線 | **0.3～0.45 秒** | 0.5～0.7 秒 |
| 冇丟包嗰陣同時開 50 條細連線 | 大約 1.0 秒 | **大約 0.42 秒** |

**點樣做到更加似瀏覽器：**

- 細數據跟住真瀏覽器嘅節奏一拍一拍噉發，長短亦照住補齊。
- 一條連線用十幾次就換新，唔會一條用到尾。
- 密碼唔啱嘅人嚟訪問，只會見到一個普通網頁。
- 淨係用正規機構簽發畀你個域名嘅證書，唔收自簽證書。

**仲未夠好嘅地方：**

- 睇晒成條連線，大多數時候仍然認得出。
- 下載同 NaiveProxy 差唔多，NaiveProxy 快少少。睇網頁要多用大約三分之一流量。
- 仲係原型，未做過安全審計，亦未喺遠距離嘅真實線路測過。

認出嘅比例係平時冇丟包、行 TCP 嗰陣，用我哋自己寫嘅分辨程式測，真瀏覽器俾人認錯嘅比例控制喺 1%。速度喺模擬線路測：來回 150 毫秒、頻寬 100 Mbps，兩邊都用 Linux 客戶端；換咗 Mac，上載嘅優勢會細啲。

</details>

## 常見問題

<details>
<summary><b>連咗線，但係開唔到網頁</b></summary>

登入供應商嘅網站，搵「安全組」或者「防火牆」，放行部署完成嗰個視窗寫住嘅 TCP 埠（通常係 443）。

</details>

<details>
<summary><b>打印機、NAS、投屏用唔到</b></summary>

局域網預設會攔。去「设置」→「常规」嘅局域網白名單度加返呢啲裝置。想搵到投屏、AirPlay 裝置同打印機，仲要加 `224.0.0.251` 同 `239.255.255.250`，AirDrop 要加 `fe80::/10`。

</details>

<details>
<summary><b>開唔到中國大陸嘅網站</b></summary>

多數係伺服器開咗「拦截发往中国大陆的流量」，早期部署嘅伺服器預設就係開住。喺呢部伺服器嘅「管理」→「面板设置」度，閂咗「流量规则」下面呢一項；如果流量要經中轉，沿途每部 Mintyx 伺服器都要閂。

轉去「国内直连」都開得到，但係嗰啲網站會見到你嘅真實 IP，電腦上面嘅 AI 助手去嗰啲網站嗰陣都一樣。

</details>

<details>
<summary><b>伺服器顯示「需要重新配对」</b></summary>

喺「服务器」頁嘅「我管理的」度，撳呢部伺服器嘅「重新配对服务器」，再填一次伺服器密碼。帳號、線路同訪客都唔會變。

</details>

<details>
<summary><b>點樣防止 AI 助手漏咗我嘅真實 IP？</b></summary>

電腦連上 Myntra，再用冇管理員權限嘅普通帳戶行 AI 助手。Claude Code、Codex、Cursor 就算無視代理設定、綁實體網卡、自己開 UDP 通訊端，唔行隧道
嘅流量都照樣俾防火牆攔低。分流要用全局模式：「国内直连」模式下，AI 助手去中國大陸嘅網站嗰陣都係直連。

</details>

<details>
<summary><b>斷咗線或者核心死咗會點？</b></summary>

部電腦保持斷網，唔會轉用真實 IP。斷網保護做喺系統防火牆入面，唔係喺 App 入面，所以核心死咗佢都仲喺度。

</details>

<details>
<summary><b>Myntra 係咪 VPN？要唔要自己有伺服器？</b></summary>

佢唔係 VPN 服務，唔提供伺服器，你要自己有一部，跟住[快速開始](#快速開始)部署就得。佢接管成部電腦嘅流量，效果上等於有斷網保護嘅全局 VPN。

</details>

<details>
<summary><b>同印度嘅服裝電商 Myntra 有冇關係？</b></summary>

冇。呢個項目同印度嘅服裝電商 Myntra 冇關係。

</details>

### 刪咗 Myntra 之後部電腦上唔到網點算？

Myntra 仲裝住嘅話，喺佢嘅設定度閂咗嚴格模式就得。

<details>
<summary><b>已經刪咗嘅，撳呢度睇修復步驟（唔使上網）</b></summary>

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

</details>

## 局限

- 有管理員權限嘅程式可以刪走防火牆規則。請用普通帳戶行 AI 助手同唔信得過嘅工具。
- 唔開嚴格模式嗰陣，中斷連線、退出，或者冇開自動連線就啟動 Myntra，流量都會直接連出去，直到下次重新開機。
- 「国内直连」模式下，中國大陸嘅網站會見到你嘅真實 IP。介意嘅話請用全局模式。
- 用你身份行嘅 AI 助手，都改得到 Myntra 嘅伺服器、設定同局域網白名單。
- 手機版冇嚴格模式。唔建議喺安卓手機上面用 AI 軟件，帳號可能會俾人封。

<details>
<summary><b>全部局限，按系統列出</b></summary>

**所有電腦**

- 撳得到 Myntra 自己啲掣嘅程式，都可以叫佢斷線，唔使管理員授權。嚴格模式塞咗呢個窿：Myntra 連上之前乜都出唔到去，訂閱、更新同測速都要等連咗先得；放行直連要管理員批准，一直到 Myntra 再次連線或者啟動、又或者電腦重新開機為止。
- 開嚴格模式唔使任何人批准，所以其他程式都可以將佢開咗，搞到部電腦斷網。
- AI 助手可以加一部自己控制嘅伺服器，嗰部伺服器就見到你嘅真實 IP；亦都可以放行路由器，噉任何程式都可以經 UPnP 或者 NAT-PMP 問路由器攞到你嘅公網 IP。嚴格模式下，局域網白名單淨係可以留喺開嚴格模式嗰陣嘅範圍之內。
- 核心淨係聽裝喺佢隔籬嗰個 Myntra 應用嘅指令。呢項檢查認得發指令嘅係邊個程式，認唔出程式入面行緊邊個嘅程式碼，所以用你身份行嘅程式，仍然可以將自己嘅程式碼放入 Myntra 度行，再由嗰度指揮有管理員權限嘅核心。
- 策略組入面 `DIRECT` 成員嘅健康檢查，同埋隧道建立之前核心下載 geodata，都會直接連出去。

**Windows**

- 管理員提示淨係寫 MyntraConcordHelper。唔係你自己發起嘅管理員提示，一律拒絕。
- 淨係裝喺 Program Files 或者其他得管理員先改得到嘅資料夾度，TUN 同斷網保護先用得，可攜版亦都因為噉唔再提供。
- 由外面連入嚟而且接受咗嘅連線同佢嘅回包唔會攔。
- Windows 沙箱、接喺預設交換器上面嘅 Hyper-V 虛擬機、橋接模式嘅 VMware 或者 VirtualBox 虛擬機唔喺保護範圍入面。
- 請用解除安裝程式刪，佢會撤走攔截、閂咗嚴格模式，仲會盡量還原 WSL 嘅設定。直接刪走檔案，呢啲都會留低。想降級到冇 WSL 防護嘅舊版本，解除安裝咗新版先好裝舊版。

**macOS**

- 斷網保護要管理員帳戶，而且應用要擺喺「應用程式」度行。
- 核心嗰項檢查靠應用檔案認人，而呢啲檔案你自己就改得到，所以唔理裝喺邊，都擋唔住用你身份行嘅程式。
- Intel Mac 停喺 3.5.0，嗰一版會放行 root 擁有嘅所有連線，用 root 行嘅程式可以繞過斷網保護。
- 攔截生效嗰陣，其他裝置可能連唔到呢部 Mac 嘅檔案共享同遠端登入，要用就將對方加入局域網白名單。
- 直接刪咗個應用，攔截同用 root 行嘅 Helper 會留低，管理員帳戶下面嘅程式淨係要擺去應用原本嘅位置就可以指揮佢。要刪嘅話，退出 Myntra 先，行[常見問題](#刪咗-myntra-之後部電腦上唔到網點算)入面嗰句指令，然後先刪檔案。

**Linux**

- 淨係有 `x86_64` 套件，淨係支援 Fedora、Debian 13 同 Ubuntu 26.04，唔提供 AppImage。
- 會清空或者換走 nftables 規則嘅操作（例如 `firewall-cmd --reload`）會暫時清走斷網保護。Myntra 會自動補返，但係中間有一段好短嘅空窗，嗰陣如果隧道未連線，數據可能會直連漏出去。
- 冇裝 AppIndicator 擴充嘅 GNOME 桌面（例如 Fedora Workstation 同 Debian 13）唔會顯示系統匣圖示。閂咗視窗之後應用會留喺背景，喺應用啟動器再開一次就叫得返出嚟。

**手機**

- iOS 嘅斷網保護靠系統實現，預設開咗：隧道意外斷咗會自動重連，連返之前流量會俾佢攔住。局域網、電話同推送通知唔經過佢；你自己斷開連線之後，流量會直連。睇 [iOS 版嘅說明](ios/README_zh_CN.md#ios-版的不同之处)。
- 安卓嘅斷網保護要自己去系統嘅 VPN 設定度開，冇開嘅話，斷線或者出錯之後流量會直連。安卓軟件讀到手機嘅語言、時區同 SIM 卡資料，亦都睇得出開住 VPN，呢啲 Myntra 都改唔到。睇[安卓版嘅說明](android/README_zh_CN.md#安卓版的不同之处)。

</details>

## 禁止用途

Myntra 淨係為咗個人喺自己電腦上面保護私隱而做。以下用途一律禁止：

- 喺中國大陸使用。
- 批量註冊、養號、囤號，或者營運號池。
- 蒸餾 AI 模型，包括批量採集模型嘅回答，攞去訓練第啲模型。
- 買賣、出租、共用帳號，或者轉售、中轉 API。
- 避開服務商嘅封禁或者風控，包括俾人封咗之後換號、換 IP 繼續用。
- 刷量、刷單、薅羊毛、撞庫、惡意爬取等自動化濫用。
- 詐騙、賭博、洗黑錢、傳播違法資訊，同埋其他違反當地法律嘅活動。

<details>
<summary><b>唔提供幫助，亦唔接受為呢啲用途做嘅功能</b></summary>

對於呢啲用途，本項目唔提供任何幫助。相關嘅 Issue、Pull Request 同查詢一律直接閂咗，唔會回覆。Myntra 亦唔會為批量同多帳號做任何功能：多開、按程序分配唔同出口、IP 輪換、指令行版，呢類需求一概唔接受。將 Myntra 用喺上述用途嘅人，自行承擔全部法律責任，同本項目同開發者無關。

官方版本淨係由[本倉庫嘅發佈頁](https://github.com/Link2theWorld/Myntra/releases)同安裝檔自帶嘅軟件源提供。其他人複刻、修改或者重新打包嘅版本同本項目無關，本項目唔會為佢哋提供支援，亦反對攞佢哋做上述任何一種用途。

</details>

## 免責聲明

Myntra 係免費嘅開源工具，按「現狀」提供，點用、有咩後果都由你自己負責。佢可以減少真實 IP 曝光嘅機會，但係唔保證匿名，亦唔保證帳號唔會俾人封。

<details>
<summary><b>展開全文</b></summary>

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

</details>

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

# 安卓版 Myntra

[English](README.md)

> [!WARNING]
> **不建议在安卓手机上使用 AI 软件（比如 Claude、ChatGPT），可能会导致封号等问题。**
>
> 安卓软件能直接读到手机的语言、时区、SIM 卡的运营商和国家，也能看出手机开着 VPN。这些 Myntra 都改不了，也遮不住。
> 它们和出口 IP 对不上时，账号可能被限制或封禁。要用 AI 软件，请在电脑上用。

## 下载和安装

1. 到[安卓版的发布页](https://github.com/Link2theWorld/Myntra/releases?q=android)下载最新的
   `Myntra-版本号-android-arm64.apk`。需要 Android 7.0 或更新版本，处理器是 arm64，近几年的手机都是。
2. 在手机上打开安装包。安卓会先问是否允许这个浏览器或文件管理器安装应用，允许后继续。
3. 打开 Myntra，导入订阅后连接。第一次连接时，安卓会询问是否允许 Myntra 建立 VPN。
4. 按下面的步骤[打开断网保护](#打开断网保护)。

安卓版的版本号单独计算，和电脑版不同。「检查更新」有新版时会打开发布页，下载后直接覆盖安装。不在应用商店上架。

每个正式安装包都用同一把密钥签名，证书的 SHA-256 指纹如下，用 `apksigner verify --print-certs` 可以核对：

```
9176e12564f3fedbb3dfbcce67514d4a40ad191e550f5e1f7db8eb4a052abff9
```

## 打开断网保护

安卓不让应用自己设防火墙，断网保护要在系统设置里打开：

1. 在 Myntra 里先连接一次，允许它建立 VPN。
2. 打开「设置」→「常规」→「断网保护」，会跳到系统的 VPN 设置。
3. 点 Myntra 旁边的齿轮，打开「始终开启的 VPN」和「屏蔽未使用 VPN 的所有连接」。

打开以后，隧道断开或 Myntra 崩溃时，系统会拦下所有流量。在 Myntra 里断开连接也一样上不了网，要直连就先关掉这两个开关。
打印机、NAS 这些局域网设备也会连不上。安卓 10 及以上，连接后 Myntra 的首页会提示断网保护没开。安卓 8.0 以下没有
「屏蔽未使用 VPN 的所有连接」这一项。

## 自己构建

armv7 和 x86_64 的设备没有现成的安装包，可以自己构建。自己构建的和下载的签名不同，不能互相覆盖安装。

### 准备

- 一台 Windows、macOS 或 Linux 电脑。
- Android SDK，NDK 版本是 28.2.13676358。装好 [Android Studio](https://developer.android.com/studio) 后，在
  「SDK Manager」→「SDK Tools」里勾上「Show Package Details」，就能选到这个 NDK。
- [Flutter](https://docs.flutter.dev/get-started/install) 3.50、[Go](https://go.dev/dl/) 1.27，以及通过 rustup
  安装的 [Rust](https://rustup.rs/) 和安卓目标：

  ```bash
  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
  ```

### 签名

安卓只允许用同一把密钥签过名的安装包覆盖更新。不设置密钥也能构建，那样会用这台电脑上的调试密钥签名，包名后面带
`.dev`，以后换电脑构建的安装包就盖不上去。要长期用，请先生成自己的密钥：

```bash
keytool -genkeypair -v -keystore android/app/keystore.jks -alias myntra -keyalg RSA -keysize 4096 -validity 10000
```

再把密码写进 `android/local.properties`：

```
storePassword=密钥库的密码
keyAlias=myntra
keyPassword=密钥的密码
```

这两个文件 git 都会忽略。请另外备份好密钥：丢了的话，只能先卸载再装新的，手机上的设置也会一起删掉。

### 构建

```bash
git clone --recursive https://github.com/Link2theWorld/Myntra.git
cd Myntra
flutter pub get
dart tool/package.dart android --arch arm64     # 近几年的手机都是 arm64
```

安装包在 `dist/` 目录。传到手机上打开，或者用 `adb install` 装到连着的手机上。

不加 `--arch arm64` 会把 arm64、armv7 和 x86_64 三种都构建出来。第一次构建要编译 Go 核心和 Rust 代码，需要几分钟。
要更新，拉取新代码重新构建，再覆盖安装。

## 安卓版的不同之处

- 用的是 mihomo 内核，不是电脑版的 Concord。UDP 的处理和电脑版一样：交给同一台服务器上的 Hysteria2 等节点，没有就拒绝。
- 内核没有内置 NaiveProxy：订阅里的 NaiveProxy 节点会跳过，其余节点照常使用。
- 没有严格模式和「我的指纹」，也不能在手机上管理服务器。
- 没有局域网白名单：没打开断网保护时，局域网设备直接连；打开后全部连不上。
- Myntra 自己的断网保护只在电脑版有。没在系统设置里打开上面那两个开关时，断开或出错后流量会直连。
- 在「访问控制」里排除的应用不走隧道，直接连出。打开了「屏蔽未使用 VPN 的所有连接」时，这些应用会没有网络。
- 安卓系统自己的联网检查可能走在隧道外面，断网保护打开时也一样，应用管不了。
- 手机上的其他应用能看出开着 VPN，也能连上 Myntra 在本机开的代理端口。

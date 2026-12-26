# Myntra for Android

[普通话](README_zh_CN.md)

> [!WARNING]
> **Using AI apps such as Claude or ChatGPT on an Android phone is not recommended. It may get your account banned or
> cause other problems.**
>
> Android apps can read the phone's language, time zone, and SIM carrier and country, and can tell that a VPN is on.
> Myntra can't change or hide any of this. When it doesn't match the exit IP, your account may be restricted or banned.
> Use AI apps on a computer instead.

## Download and install

1. Get the newest `Myntra-<version>-android-arm64.apk` from the [Android releases](https://github.com/Link2theWorld/Myntra/releases?q=android).
   It needs Android 7.0 or later and an arm64 processor, which phones of recent years all have.
2. Open the file on the phone. Android first asks whether this browser or file manager may install apps; allow it.
3. Open Myntra, import a subscription and connect. The first time, Android asks whether to let Myntra set up a VPN.
4. [Turn on the kill switch](#turn-on-the-kill-switch) as described below.

The Android app has version numbers of its own, apart from the desktop's. When there is a new version, **Check for
updates** opens its release page; download it and install it over the old one. The app is in no app store.

Every release is signed with the same key. This is the SHA-256 fingerprint of its certificate, which
`apksigner verify --print-certs` prints:

```
9176e12564f3fedbb3dfbcce67514d4a40ad191e550f5e1f7db8eb4a052abff9
```

## Turn on the kill switch

Android lets no app set up a firewall of its own, so the kill switch is in the system settings:

1. Connect once in Myntra and allow it to set up a VPN.
2. Open **Settings → General → Kill switch** in Myntra, which leads to Android's VPN settings.
3. Tap the gear beside Myntra and turn on **Always-on VPN** and **Block connections without VPN**.

From then on Android blocks all traffic while the tunnel is down or after Myntra crashes. That includes disconnecting in
Myntra: turn both switches off to go online directly. Printers, NAS units and other LAN devices are out of reach too. On
Android 10 and later, Myntra's home page tells you while connected if the kill switch is off. Before Android 8.0 there is
no **Block connections without VPN**.

## Build it yourself

There is no download for armv7 and x86_64 devices, but you can build one. A build of your own is signed differently from
the download, so neither can be installed over the other.

### What you need

- A computer on Windows, macOS or Linux.
- The Android SDK with NDK 28.2.13676358. In [Android Studio](https://developer.android.com/studio), turn on **Show
  Package Details** under **SDK Manager → SDK Tools** to pick that NDK version.
- [Flutter](https://docs.flutter.dev/get-started/install) 3.50, [Go](https://go.dev/dl/) 1.27 and
  [Rust](https://rustup.rs/) through rustup, with the Android targets:

  ```bash
  rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
  ```

### Sign it

Android accepts an update only when it is signed with the same key. Without a key of your own the build still works: it
is signed with this computer's debug key and its package name ends in `.dev`, and a build from another computer cannot
update it. For lasting use, create your own key first:

```bash
keytool -genkeypair -v -keystore android/app/keystore.jks -alias myntra -keyalg RSA -keysize 4096 -validity 10000
```

Then put its passwords in `android/local.properties`:

```
storePassword=the keystore password
keyAlias=myntra
keyPassword=the key password
```

Git ignores both files. Keep a backup of the key: without it you can only uninstall and install again, which also deletes
the settings on the phone.

### Build

```bash
git clone --recursive https://github.com/Link2theWorld/Myntra.git
cd Myntra
flutter pub get
dart tool/package.dart android --arch arm64     # phones of recent years are all arm64
```

The APK is in `dist/`. Open it on the phone, or install it on a connected one with `adb install`.

Without `--arch arm64` it builds arm64, armv7 and x86_64. The first build compiles the Go core and the Rust code, which
takes a few minutes. To update, pull, build again and install over the old version.

## How Android differs

- It runs the mihomo core, not the desktop's Concord. UDP is handled as on the desktop: it goes to a Hysteria2 or similar
  node on the same server, and is rejected when there is none.
- The core has no NaiveProxy built in. The NaiveProxy nodes of a subscription are skipped and the rest work as usual.
- There is no strict mode or My fingerprint page, and servers cannot be managed from the phone.
- There is no LAN allowlist: LAN devices are reached directly while the kill switch is off, and none of them while it is
  on.
- Myntra's own kill switch exists only on the desktop. Unless you turn on the two system switches above, traffic goes out
  directly after a disconnect or a failure.
- Apps you exclude under **Access control** skip the tunnel and connect directly. With **Block connections without VPN**
  on, they have no network.
- Android's own connectivity checks may go outside the tunnel, even with the kill switch on. No app can change that.
- Other apps on the phone can tell that a VPN is on, and can connect to the proxy port Myntra opens on the phone.

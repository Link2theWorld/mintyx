# Security Policy

## Supported Versions

| Platform | Currently Supported | Notes |
|---|---|---|
| Windows 10/11 (x64) | Latest `concord-v4.x` release | Actively updated |
| macOS 12+ (Apple Silicon) | Latest `concord-v4.x` release | Actively updated |
| Linux `x86_64` (Fedora, Debian 13, Ubuntu 26.04) | Latest `concord-v4.x` release | Actively updated |
| Android 7.0+ (arm64) | Latest `android-v1.x` release | Independent versioning |
| Windows ARM64, macOS Intel | Frozen on `concord-v3.5.0` | No further feature/security releases |
| iOS 15+ | Build from `main` | No prebuilt downloads |

## Verifying Releases

Every desktop release ships with `SHA256SUMS` and its signature on [GitHub Releases](https://github.com/Link2theWorld/Myntra/releases).

- **Linux `.rpm` / `dnf` & `apt` repository GPG key:**
  - Key name: **Myntra Concord rpm signing**
  - Fingerprint: `E229C704ABB90E2264DB55830AA57416EDF040CF`
  - Public key: [`linux/packaging/rpm/myntra-concord-rpm.asc`](linux/packaging/rpm/myntra-concord-rpm.asc) / `https://link2theworld.github.io/Myntra/rpm/myntra-concord-rpm.asc`
- **Android APK signing certificate SHA-256** (`apksigner verify --print-certs`):
  - `9176e12564f3fedbb3dfbcce67514d4a40ad191e550f5e1f7db8eb4a052abff9`

## Security Boundaries & Known Limitations

Before reporting a bypass or privilege issue, please review the documented threat model and explicit limitations in [README.md#limitations](README.md#limitations) and [docs/KILL_SWITCH_AND_RECOVERY.md](docs/KILL_SWITCH_AND_RECOVERY.md):

- Processes running with administrator / `root` privileges can modify or remove firewall rules. On macOS, 4.1.1 and later let only Myntra's own core past the block; Intel Macs stay on 3.5.0, which still lets every `root` program past. Run AI agents and untrusted tools as a **standard user**.
- On Windows, install into `Program Files`. From 4.5.0 on, the Helper runs only from a folder that only administrators can change, and there is no portable zip.
- On Android, OS-level APIs expose language, timezone, SIM details, and VPN status to installed apps; Myntra cannot hide those signals.

## Reporting a Vulnerability

**Do not disclose security vulnerabilities, kill-switch bypasses, or privilege-escalation issues in public GitHub Issues.**

Please report privately via:

1. **GitHub Security Advisories (preferred):** <https://github.com/Link2theWorld/Myntra/security/advisories/new>
2. **Email:** [i@fand.dev](mailto:i@fand.dev)

Please include affected version, OS/platform, exact reproduction steps, and observed network packets or privilege impact. Reports relating to prohibited uses (mainland China usage, fraud, ban evasion, account farming) will not be processed.

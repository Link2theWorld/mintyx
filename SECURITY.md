# Security Policy

## Supported Versions

| Version | Supported |
|---|---|
| Latest `v0.11.x` / unified release | Yes |
| Older releases | Upgrade via GitHub Releases or Myntra server settings |

## Release Integrity & Reproducible Builds

- Every release on [GitHub Releases](https://github.com/Link2theWorld/mintyx/releases) publishes `SHA256SUMS.txt` covering `mintyx-linux-amd64`, `mintyx-linux-arm64`, and `mintyx-deploy-*`.
- When deploying through Myntra, the deployer verifies the server binary SHA-256 checksum before installing.
- The Xray it installs is Xray-core with two patches, one of them security fixes Xray-core made after that release, reproducibly built and verifiable against [`build/xray/SHA256SUMS`](build/xray/SHA256SUMS) via `build/xray/build.sh --check`; [`build/xray/README.md`](build/xray/README.md) says what they do.
- The managed `caddy-naive` binary (Caddy + `klzgrad/forwardproxy`) is reproducibly built and verifiable against [`build/caddy-naive/SHA256SUMS`](build/caddy-naive/SHA256SUMS) via `build/caddy-naive/build.sh --check`.

## Scope

- Mintyx server binary, embedded React web panel, and HTTP API (`cmd/`, `internal/`, `web/`)
- `mintyx-deploy` desktop and CLI SSH deployer and Myntra pairing handoff
- `3x-ui` importer (`mintyx import-3xui`) and generated Xray/Caddy configurations
- Note: Issues specific to the synced Myntra client in `client/` should be reported directly to [Link2theWorld/Myntra](https://github.com/Link2theWorld/Myntra/security/advisories/new).

## Reporting a Vulnerability

**Do not disclose security vulnerabilities, authentication bypasses, or SSH/RCE issues in public GitHub Issues.**

Please report privately via:

1. **GitHub Security Advisories (preferred):** <https://github.com/Link2theWorld/mintyx/security/advisories/new>
2. **Email:** [i@fand.dev](mailto:i@fand.dev)

Include affected version, VPS OS/architecture, reproduction steps, and impact.

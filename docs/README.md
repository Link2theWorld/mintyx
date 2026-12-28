# Mintyx Knowledge Base · 知识库总目录

Structured documentation for **Mintyx** (self-hosted Xray-core & NaiveProxy VPS panel with one-click desktop SSH deployer and native Myntra pairing).

> **Not supported for use in mainland China. / 本项目不支持在中国大陆使用。**

## Guides

| Guide | Topics Covered |
|---|---|
| [Deployer & AI-Agent CLI Guide](deployer.md) | `mintyx-deploy` GUI & non-interactive CLI, what changes on your VPS/computer, macOS/Windows first-launch prompts, password recovery, uninstall, and Myntra re-pairing |
| [Migrating from 3x-ui](import-3xui.md) | Dry-run preview and one-command read-only import from `/etc/x-ui/x-ui.db`, supported vs unsupported features, and rollback safety |
| [Protocols, Auto-Healing REALITY & Visual Routing](PROTOCOLS_AND_ROUTING.md) | Choosing between VLESS REALITY, XHTTP, Hysteria2, and NaiveProxy (Caddy); 6-hour auto-healing cover sites; Let's Encrypt; visual Route Graph & WireGuard/WARP exits |
| [Troubleshooting & Myntra Pairing](TROUBLESHOOTING.md) | Cloud security group ports, Chinese sites blocked in Global mode, Myntra pairing timeout / re-pair only, certificate checks, and smartscreen/Gatekeeper notes |
| [Frequently Asked Questions (EN / 中文)](FAQ.md) | Citation-ready bilingual FAQ covering `3x-ui` differences, Myntra pairing, automation, and server requirements |

## Technical Specifications & Machine-Readable Files

- [English README](../README.md) · [简体中文 README](../README.zh-CN.md)
- [Functional Specification (SPEC.md)](../SPEC.md) · [Panel HTTP API (API.md)](../API.md)
- [Security Policy](../SECURITY.md) · [Reproducible Xray Checksums](../build/xray/SHA256SUMS) · [Reproducible Caddy-Naive Checksums](../build/caddy-naive/SHA256SUMS)
- Machine-readable GEO files: [llms.txt](../llms.txt) · [llms-full.txt](../llms-full.txt) · [CITATION.cff](../CITATION.cff)
- Web pages: [Homepage](https://link2theworld.github.io/mintyx/) · [Mintyx vs 3x-ui](https://link2theworld.github.io/mintyx/3x-ui-alternative/)

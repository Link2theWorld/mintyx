# Protocols, Auto-Healing REALITY & Visual Routing

Mintyx manages **seven inbound protocols** under one panel with unified per-guest traffic quotas, expiry dates, and automatic monthly resets—without hand-editing Xray or Caddy JSON files.

---

## 1. Choosing the Right Protocol

| Protocol | Domain & TLS Needed? | Carries UDP? | Best Use Case |
|---|---|---|---|
| **VLESS + REALITY** (`443/tcp`) | **No** (auto-picked cover site) | Yes | Fastest zero-domain setup; created automatically by the deployer and enough for most users |
| **NaiveProxy** (managed Caddy) | **Yes** (direct DNS A/AAAA record, no CDN proxy) | TCP only | Browser-grade Chromium TLS/HTTP2/QUIC traffic when paired with **Myntra**; can sit behind REALITY sharing port `443` |
| **Hysteria2** (`443/udp`) | **Yes** (automatic Let's Encrypt or existing cert) | Yes (native QUIC/UDP) | Coexists with REALITY (`443/tcp`) on port `443/udp`; pairs automatically with NaiveProxy on the same domain in Myntra to carry WebRTC/UDP with one exit IP |
| **VLESS + XHTTP** | Optional / TLS | Yes | Split HTTP transport for restrictive networks or CDN-compatible paths |
| **Shadowsocks 2022** | No | Yes | Lightweight high-throughput symmetric transport |
| **SOCKS5** | No | Yes | Local/private service integrations |
| **TCP / UDP Port Forwarding** | No | Configurable | Direct port relay to a target host/port |

### Automatic Let's Encrypt Certificates

When deploying with **Domain (optional)**—or adding NaiveProxy / Hysteria2 lines in **Profiles › Servers › Lines** (Mintyx v0.8.0+) with **Certificate → Get automatically**:
- Point the domain directly at your VPS IP (turn off Cloudflare orange-cloud proxy).
- Allow **TCP 80** in your VPS provider's cloud firewall / security group so Let's Encrypt ACME HTTP-01 validation and auto-renewal succeed.
- You can also select existing certificate files already present on the server.

---

## 2. Auto-Healing REALITY Cover Sites

Instead of forcing users to guess or recycle popular SNI domains:
1. Mintyx automatically selects valid **TLS 1.3 + HTTP/2 X25519** cover sites matching your server's region, excluding overused public targets.
2. Every **6 hours**, the panel rechecks cover-site health.
3. If a cover site degrades or fails checks, Mintyx rotates it automatically **without changing your keys or short IDs**, so clients stay connected without re-importing links.

---

## 3. Managed Caddy-Naive (Reproducible Builds)

Mintyx manages NaiveProxy as a first-class citizen rather than an external manual add-on:
- Uses a reproducibly built `caddy-naive` binary (Caddy + `klzgrad/forwardproxy`, Apache-2.0), verifiable via `build/caddy-naive/build.sh --check` against [`build/caddy-naive/SHA256SUMS`](../build/caddy-naive/SHA256SUMS).
- Applies config changes via zero-downtime unix-socket reloads.
- Tracks NaiveProxy bandwidth inside the same per-guest traffic and quota accounting as Xray inbounds.

---

## 4. Visual Route Graph & Ordered Routing Rules

- **Route Graph canvas:** Guests, inbound lines, outbound exits, and the internet appear as visual nodes. Drag a line to send traffic through:
  - Another Mintyx/proxy relay server (`dialerProxy` chains)
  - A **WireGuard** outbound (paste a Cloudflare WARP or WireGuard config directly)
  - A secondary host network interface (NIC)
- **Ordered Rules:** Match traffic by guest, line, domain, IP, protocol, or source to route Direct, Block, or via a chosen outbound exit, with per-guest defaults and fallback exits.

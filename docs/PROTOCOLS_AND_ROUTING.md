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
1. Mintyx automatically selects valid **TLS 1.3 + HTTP/2 X25519** cover sites matching your server's region, excluding overused public targets and sites behind public CDNs, and tries the candidate from mainland China before using it.
2. Every **6 hours**, the panel rechecks cover-site health.
3. If a cover site degrades or fails checks, Mintyx rotates it automatically **without changing your keys or short IDs**, so clients stay connected without re-importing links.

---

## 3. Managed Xray and Caddy-Naive (Reproducible Builds)

- Xray is Xray-core (MPL 2.0) with two patches: security fixes Xray-core made after the pinned release, and one that is off by default and used only by [matched round trips](#5-matched-round-trips-on-two-server-chains); verifiable via `build/xray/build.sh --check` against [`build/xray/SHA256SUMS`](../build/xray/SHA256SUMS).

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

---

## 5. Matched Round Trips on Two-Server Chains

A guest who enters through a relay and leaves through a second server shows a website two different latencies: TCP is answered by the last server within a few milliseconds, TLS by the guest, who may be 150 ms away. With Mintyx on both servers the two can be made equal. It takes two switches, both off by default:

1. On the last server, in its **Shadowsocks 2022** line: **Show websites visitors' real latency**.
2. On the relay, in the exit that points at that line: **Tell it how far away visitors are**.

- **How it works:** the relay's kernel already measures each guest's connection. Xray puts that figure in the padding of the Shadowsocks 2022 request header (inside the encryption, so the protocol is unchanged and servers that do not know it skip it). The last server adds its own distance to the relay, and a small eBPF program ([`internal/pathrtt`](../internal/pathrtt)) holds back what its kernel would answer by itself (ACKs, answers to probes, resets) until the guest could have answered. What the website has received, and how much more it will take, the kernel is likewise told only when the guest would have heard, so uploads and retransmissions keep the guest's pace too. What comes before a connection is open, in fragments, or behind IPv6 extension headers waits as a whole, since the kernel answers some of that at once. The guest's address is never sent.
- **Which guests:** those on **REALITY** and **NaiveProxy** lines, also when the NaiveProxy line shares its port with REALITY and a program that passes TLS on untouched, such as HAProxy, sits between the two. Guests on Hysteria2 and XHTTP lines are left as they were, and so are chains of several exits on one server.
- **More than two servers:** the relay measures whoever connects to it. A server in front of it has to use the same two things, a Shadowsocks 2022 exit with **Tell it how far away visitors are** on; then the distances add up. A machine that only forwards ports cannot pass anything on: the measurement ends there.
- **What it needs:** the Xray and Caddy builds the deployer installs, on both servers; Linux 6.1 or later and an Ethernet interface on the last one. When something is missing, or another program such as a traffic shaper has that interface to itself, the line still works, and the panel says why websites are not shown the latency.
- **What it costs:** one more round trip for each new connection, and uploads that pick up speed as slowly as they do over that distance: both the same as visiting the website directly. Turn BBR on for the last server, or a line to the website that loses packets slows uploads a lot.
- **What it cannot change:** a server that is near the website on a map but answers from far away, and connections that look like Linux's whatever the guest uses. What answers a ping, or a connection to one of the server's own ports, is not covered either: let its firewall answer only your own machines. While the switch is on, the last server sends no "port unreachable" for UDP, and takes no ICMP errors in fragments and no IPv6 packets with eight or more extension headers; honest traffic has neither.

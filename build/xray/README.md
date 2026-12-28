# The Xray that Mintyx installs

Xray-core 26.11.9 with two patches. `build.sh` makes it for Linux on amd64 and arm64, and the deployer
installs what it makes (`internal/deploy/scripts.go`).

- `upstream.patch` has security fixes that Xray-core made after 26.11.9.
- `trip.patch` goes on top of it and is ours. Everything it adds is off until the panel turns it on; an
  Xray without it can run the same configuration, and either can be at either end of a chain.

## The fixes from upstream

All four are in Xray-core 26.12.22, so `upstream.patch` goes away with the move to that version or a
later one. It is not the version here yet because its other changes break `trip.patch`.

| Fault in 26.11.9 | Who could use it | Upstream |
|---|---|---|
| XHTTP: two downloads on one session crash Xray | anyone who knows the line's path | [#7579](https://github.com/XTLS/Xray-core/pull/7579) |
| Shadowsocks 2022: every junk UDP packet takes memory for minutes | anyone who reaches the port | [#7488](https://github.com/XTLS/Xray-core/pull/7488) |
| Hysteria2: a reply in more than 255 pieces crashes Xray | any visitor of the line | [#7591](https://github.com/XTLS/Xray-core/pull/7591) |
| A TLS hello in several pieces gets past the rules that go by domain: it is not blocked, or leaves by another exit | any visitor, on purpose or not | [#7544](https://github.com/XTLS/Xray-core/pull/7544) |

## What trip.patch is for

A visitor comes in through one server, a relay, over REALITY or Naive, and goes out to websites from
another, which the relay reaches over Shadowsocks 2022. The TCP connection a website sees ends in the
last server, whose kernel answers it within a few milliseconds. TLS goes all the way to the visitor
and takes, across an ocean, a hundred or more. A website that compares the two knows there is a proxy
in between, and one that sends a few bytes and times the acknowledgement does not even need the TLS.

The last server cannot know how far away the visitor is. The relay can: its kernel times the
visitor's connection all along. So

1. the relay reads that from the visitor's connection and puts it in the padding of the Shadowsocks
   2022 request, which is encrypted and which any other server skips;
2. the last server adds the way between the two and puts the sum on the socket it dials the website
   with, as a mark (`SO_MARK`);
3. a program in the last server's kernel, `internal/pathrtt`, holds back what the kernel answers by
   itself until the visitor could have, going by the mark.

Nothing changes in the protocols, no port is opened, and nothing of the visitor's is passed on but the
time and a number that tells their connections from others'. The number is a keyed hash of their
address; the key is random and never leaves the relay's memory.

## What trip.patch changes

| File | Change |
|---|---|
| `transport/internet/trip*.go` | new: measuring, keeping the measure steady, the padding, the mark |
| `transport/internet/system_dialer.go` | marks a connection to a website before its first packet |
| `transport/internet/reality/` | remembers the visitors REALITY hands on to its target, by the random number in their TLS hello, for Naive lines behind REALITY |
| `proxy/shadowsocks_2022/` | writes the padding, reads it, and passes on what it says |
| `proxy/socks/` | reads the visitor that Mintyx's Caddy (`../caddy-naive/visitor.patch`) describes in the SOCKS greeting; from this very server only |
| `proxy/freedom/freedom.go` | keeps open connections in step when the visitor's distance changes |

The switch is a socket option other builds pass over:

```json
"sockopt": {"customSockopt": [{"system": "mintyx", "type": "trip"}]}
```

On a Shadowsocks 2022 outbound it tells the next server; on a Shadowsocks 2022 inbound it marks what
goes from there to `freedom`. The panel writes it for exits with `sockopt.sendRtt` and lines with
`shadowsocks.matchRtt`.

A visitor of a Naive line behind REALITY has their TCP connection with Xray, while Caddy is who learns
where they want to go. Caddy tells Xray the random number in their hello, and Xray knows whose it is.
That works with another program in between, such as HAProxy going by the name in the hello, as long as
it passes the hello on as it came.

Only a visitor's bare TCP connection can be measured: REALITY and TLS over plain TCP, Naive, and
Shadowsocks. Visitors on Hysteria2 or XHTTP go on as before, without a mark. The padding then says that
nobody could tell; if it said nothing, a server in the middle of a longer chain would measure the one
before it instead.

`xray version` ends its version in `-mintyx` and the number of the release, which is how the panel
tells this build from others.

## Building and checking

```sh
build/xray/build.sh --check   # builds into dist/ and compares with SHA256SUMS
build/xray/build.sh --test    # runs the tests of the packages the patches touch
```

The same sources and the same Go version give the same bytes everywhere. `.github/workflows/xray.yml`
does both for every change, and on a tag publishes `dist/` as a release of its own.

To move to another version of Xray-core, change `version`, `source`, `source_sum` and `build` in
`build.sh`, take out of `upstream.patch` what that version has, make `trip.patch` apply, run
`build.sh`, and put the new digests into `SHA256SUMS` and `internal/deploy/scripts.go`, which has the
version, the tag and the digests of the geo files too. For a change to the patches alone, raise the
number at the end of `build` and of `XrayTag`.

`internal/pathrtt/lab/run.sh` runs the whole chain in containers and measures what a website can.

## Licence

Xray-core is under the Mozilla Public License 2.0, and so are the files the patches change and add.
`upstream.patch` is Xray-core's own later work and `trip.patch` is ours; both are published next to
every binary, with the licence. The rest of the source is `github.com/xtls/xray-core` at the version
`build.sh` names, from the Go module proxy or from <https://github.com/XTLS/Xray-core>. The panel
starts Xray as a program of its own and contains none of its code.

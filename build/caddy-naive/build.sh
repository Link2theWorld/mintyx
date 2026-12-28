#!/bin/sh
# Builds caddy-naive, the Caddy that serves Naive lines, for Linux on amd64 and arm64 into dist/.
#
# The build is reproducible: the same Go version and these pinned sources give the same bytes
# everywhere, so SHA256SUMS in this directory can be checked by anyone, and the deployer pins
# the same digests. Every source comes from the Go module proxy and is checked against go.sum
# and the checksum database:
#   - Caddy v2.11.7, with caddy-read-idle-timeout.patch from the forwardproxy fork applied (the
#     fork calls an API the patch adds). The fork's other patch, caddy-sing-quic-bbrv1.patch, is
#     left out: it links GPL code, and only matters for HTTP/3, which Mintyx does not turn on.
#   - github.com/klzgrad/forwardproxy at the commit below, NaiveProxy's fork of the plugin, with
#     visitor.patch from this directory applied: it tells Xray how far away each visitor is, or, when
#     REALITY handed them on, which of REALITY's they are. ../xray/README.md has what Xray does with
#     that. For it to see connections before TLS does, listener.patch adds a method to Caddy.
# Both are Apache-2.0; their licences ship next to the binaries.
#
# Usage: build/caddy-naive/build.sh [--check] [--test]
#   --check  also compare the result with SHA256SUMS and fail on any difference.
#   --test   run the tests of visitor.patch, on this machine, and build nothing.
set -eu
cd "$(dirname "$0")"

caddy_version=v2.11.7
# What `caddy version` says, so that the panel can tell which build it runs. The number is the
# release's, caddy-naive-v2.11.7-3.
build=$caddy_version-mintyx3
fork_version=v0.0.0-20261022172731-e747854e7874
fork_sum=h1:mPxEAShMwwnq1AC2kVYxzYlcPkchA7qLGK7mLgx8XtY=
patch_name=caddy-read-idle-timeout.patch
patch_sha256=02583f364374e9461cee9b954349b87e0390d600319beafcf52ebcc5e2947eab

export GOTOOLCHAIN=go1.27.4 CGO_ENABLED=0

sha256_of() {
	if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1" | cut -d' ' -f1; else shasum -a 256 <"$1" | cut -d' ' -f1; fi
}

go mod download "github.com/caddyserver/caddy/v2@$caddy_version"
got=$(go mod download -json "github.com/klzgrad/forwardproxy@$fork_version" | sed -n 's/^.*"Sum": "\(.*\)".*$/\1/p')
[ "$got" = "$fork_sum" ] || { echo "forwardproxy has the digest $got, not $fork_sum" >&2; exit 1; }
cache=$(go env GOMODCACHE)
fork_dir="$cache/github.com/klzgrad/forwardproxy@$fork_version"

[ "$(sha256_of "$fork_dir/$patch_name")" = "$patch_sha256" ] || { echo "$patch_name does not match its pinned digest" >&2; exit 1; }

rm -rf caddy forwardproxy
cp -R "$cache/github.com/caddyserver/caddy/v2@$caddy_version" caddy
cp -R "$fork_dir" forwardproxy
chmod -R u+w caddy forwardproxy
(cd caddy && patch -p1 --no-backup-if-mismatch -s < "$fork_dir/$patch_name" && patch -p1 --no-backup-if-mismatch -s < ../listener.patch)
(cd forwardproxy && patch -p1 --no-backup-if-mismatch -s < ../visitor.patch)

if [ "${1:-}" = "--test" ]; then
	exec go test -run TestVisitor github.com/caddyserver/forwardproxy
fi

rm -rf dist
mkdir dist
for arch in amd64 arm64; do
	# -buildvcs=false: this directory sits in the Mintyx repository, whose commit would end up
	# in the binary. -buildid= and -trimpath leave out the last machine-specific bytes.
	GOOS=linux GOARCH=$arch go build -trimpath -buildvcs=false -tags nobadger,nomysql,nopgx \
		-ldflags "-X github.com/caddyserver/caddy/v2.CustomVersion=$build -s -w -buildid=" -o "dist/caddy-naive-linux-$arch" .
done
cp "$fork_dir/LICENSE" dist/LICENSE-forwardproxy
cp caddy/LICENSE dist/LICENSE-caddy

(cd dist && for f in caddy-naive-linux-amd64 caddy-naive-linux-arm64; do echo "$(sha256_of "$f")  $f"; done) > dist/SHA256SUMS
cat dist/SHA256SUMS

if [ "${1:-}" = "--check" ]; then
	diff SHA256SUMS dist/SHA256SUMS || { echo "the build does not match SHA256SUMS" >&2; exit 1; }
	echo "matches SHA256SUMS"
fi

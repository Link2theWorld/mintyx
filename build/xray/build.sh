#!/bin/sh
# Builds the Xray that Mintyx installs, for Linux on amd64 and arm64, into dist/. It is Xray-core as
# released, with two patches: upstream.patch, security fixes Xray-core made after that release, and
# on top of it trip.patch, which lets the last server of a chain keep what websites time in step
# with how far away each visitor is. README.md has what they change.
#
# The build is reproducible: the same Go version and these pinned sources give the same bytes
# everywhere, so SHA256SUMS in this directory can be checked by anyone, and the deployer pins the
# same digests. The source comes from the Go module proxy and must have the digest below. Compiler
# and linker flags are those of Xray-core's own releases, apart from what names this build.
#
# Usage: build/xray/build.sh [--check] [--test]
#   --check  also compare the result with SHA256SUMS and fail on any difference.
#   --test   run the tests of the packages the patches touch, on this machine, and build nothing.
set -eu
cd "$(dirname "$0")"

version=26.11.9
source=v1.260327.1-0.20261109052709-676eaf66f8f0
source_sum=h1:p2uoadP+ulClbJ9dn+QioF2SfBqRly6VoKJosHqwcRo=
build=676eaf6-mintyx3

export GOTOOLCHAIN=go1.27.4 CGO_ENABLED=0 GOWORK=off GOFLAGS=

sha256_of() {
	if command -v sha256sum >/dev/null 2>&1; then sha256sum <"$1" | cut -d' ' -f1; else shasum -a 256 <"$1" | cut -d' ' -f1; fi
}

# Away from this repository's go.mod, which has no say in this.
outside=$(mktemp -d)
trap 'rm -rf "$outside"' EXIT
got=$(cd "$outside" && go mod download -json "github.com/xtls/xray-core@$source" | sed -n 's/^.*"Sum": "\(.*\)".*$/\1/p')
[ "$got" = "$source_sum" ] || { echo "the source has the digest $got, not $source_sum" >&2; exit 1; }

rm -rf xray-core
cp -R "$(go env GOMODCACHE)/github.com/xtls/xray-core@$source" xray-core
chmod -R u+w xray-core
for p in upstream.patch trip.patch; do
	(cd xray-core && patch -p1 --no-backup-if-mismatch -s <"../$p")
done

if [ "${1:-}" = "--test" ]; then
	(cd xray-core && go test ./transport/internet ./transport/internet/splithttp ./proxy/shadowsocks_2022 ./proxy/socks ./proxy/hysteria ./common/protocol/tls)
	exit
fi

rm -rf dist
mkdir dist
for arch in amd64 arm64; do
	(cd xray-core && GOOS=linux GOARCH=$arch go build -trimpath -buildvcs=false -gcflags="all=-l=4" \
		-ldflags "-X github.com/xtls/xray-core/core.build=$build -s -w -buildid=" -o "../dist/xray-linux-$arch" ./main)
done
cp xray-core/LICENSE dist/LICENSE-xray-core
cp upstream.patch trip.patch dist/

(cd dist && for f in xray-linux-amd64 xray-linux-arm64; do echo "$(sha256_of "$f")  $f"; done) >dist/SHA256SUMS
cat dist/SHA256SUMS

if [ "${1:-}" = "--check" ]; then
	diff SHA256SUMS dist/SHA256SUMS || { echo "the build does not match SHA256SUMS" >&2; exit 1; }
	echo "matches SHA256SUMS"
fi

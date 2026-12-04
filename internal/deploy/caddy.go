package deploy

import (
	"context"
	"fmt"
)

// caddy-naive is the Caddy that serves Naive lines, built by build/caddy-naive/build.sh and
// published as a Mintyx release of its own. The build is reproducible, so the digests below are
// those in build/caddy-naive/SHA256SUMS; bumping the tag means rebuilding and updating both.
const (
	CaddyNaiveTag     = "caddy-naive-v2.11.7-1"
	CaddyNaiveVersion = "2.11.7"
	caddyReleaseBase  = "https://github.com/Link2theWorld/mintyx/releases/download"
)

// caddyAssets maps a Go architecture to the release asset name and its SHA-256.
var caddyAssets = map[string]struct{ name, sha256 string }{
	"amd64": {"caddy-naive-linux-amd64", "ae0062d9472bde90be8fcbacaac6da7e062a93e86a34421e28a315cb07dff8c6"},
	"arm64": {"caddy-naive-linux-arm64", "82995bfcb4f4ef660e8be5c64df073a06016eea858a8fb0914dab1aed0cbd022"},
}

// The binary must match the digest pinned in this program; an installed one that already does
// is left alone. It is tried where it will live, since /tmp may be mounted noexec.
const caddyInstallBody = shSHA256 + shInstallPkg + shFetch + `
if [ -f "$DIR/caddy-naive" ] && [ "$(sha256_of "$DIR/caddy-naive")" = "$PINNED" ]; then
  echo "caddy=present"
  exit 0
fi

if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
  install_pkg curl >&2 || { echo "problem=no-downloader"; exit 10; }
fi

work=$(mktemp -d)
trap 'rm -rf "$work"; rm -f "$DIR/caddy-naive.new"' EXIT
fetch "$BASE/$TAG/$ASSET" "$work/caddy-naive" || { echo "problem=download"; exit 11; }
actual=$(sha256_of "$work/caddy-naive")
if [ "$actual" != "$PINNED" ]; then
  echo "problem=digest"
  echo "caddy-naive download digest: got $actual, expected $PINNED" >&2
  exit 12
fi

mkdir -p "$DIR"
cp "$work/caddy-naive" "$DIR/caddy-naive.new"
chmod 755 "$DIR/caddy-naive.new"
"$DIR/caddy-naive.new" version >/dev/null 2>&1 || { echo "problem=not-runnable"; exit 14; }
if [ -f "$DIR/caddy-naive" ]; then was=updated; else was=installed; fi
mv -f "$DIR/caddy-naive.new" "$DIR/caddy-naive"
echo "caddy=$was"
`

// installCaddy puts caddy-naive beside Xray. Only Naive lines need it, so a failure is told in
// the detail and the deploy goes on. replaced says a different build was swapped out, which the
// panel only picks up when it restarts.
func (d *deployRun) installCaddy(ctx context.Context) (detail string, replaced bool) {
	asset, ok := caddyAssets[d.res.Arch]
	if !ok {
		return "no Caddy for Naive lines on " + d.res.Arch, false
	}
	out, err := d.c.RunRoot(ctx, Script{Name: "caddy-install", Body: caddyInstallBody, Vars: []Var{
		{"DIR", XrayDir}, {"BASE", caddyReleaseBase}, {"TAG", CaddyNaiveTag},
		{"ASSET", asset.name}, {"PINNED", asset.sha256},
	}})
	if err != nil {
		return "Naive lines unavailable: " + caddyProblem(out, err).Error(), false
	}
	state := out.Values()["caddy"]
	return "Caddy " + CaddyNaiveVersion + " " + state, state == "updated"
}

func caddyProblem(out Output, err error) error {
	switch out.Values()["problem"] {
	case "no-downloader":
		return fmt.Errorf("the server has neither curl nor wget and none could be installed: %w", err)
	case "download":
		return fmt.Errorf("the server could not download Caddy from GitHub: %w", err)
	case "digest":
		return fmt.Errorf("the Caddy download does not match its pinned checksum, nothing was installed: %w", err)
	case "not-runnable":
		return fmt.Errorf("Caddy does not run on this server: %w", err)
	}
	return err
}

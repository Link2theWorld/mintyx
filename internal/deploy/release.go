package deploy

import (
	"context"
	"errors"
	"fmt"
	"net/url"
	"strings"
)

// DefaultPanelReleaseBase is where published Mintyx releases serve mintyx-linux-<arch> and
// SHA256SUMS.txt.
const DefaultPanelReleaseBase = "https://github.com/Link2theWorld/mintyx/releases/download"

// PanelReleaseAssets maps a supported Go server architecture to its standalone release asset name.
var PanelReleaseAssets = map[string]string{
	"amd64": "mintyx-linux-amd64",
	"arm64": "mintyx-linux-arm64",
}

// PanelRelease names a published Mintyx release that the remote server downloads
// mintyx-linux-<arch> from when no embedded or local -panel-binary payload is used.
type PanelRelease struct {
	// Tag is the release tag, such as "v2.0.0" or "mintyx-v0.10.0".
	Tag string
	// BaseURL is the release download root; empty means DefaultPanelReleaseBase.
	BaseURL string
	// SHA256 pins one expected 64-character hex SHA-256 digest for the target server's binary.
	SHA256 string
	// PerArchSHA256 pins expected 64-character hex SHA-256 digests per Go architecture
	// ("amd64", "arm64"). When neither SHA256 nor PerArchSHA256 pins the server's architecture,
	// the server fetches SHA256SUMS.txt from the same release and verifies the binary against it.
	PerArchSHA256 map[string]string
}

// ValidReleaseTag accepts a Git tag safe to interpolate as a single URL path segment.
func ValidReleaseTag(tag string) bool {
	if tag == "" || len(tag) > 128 || tag[0] == '.' || tag[0] == '-' || strings.Contains(tag, "..") {
		return false
	}
	for _, r := range tag {
		if !(r >= 'a' && r <= 'z' || r >= 'A' && r <= 'Z' || r >= '0' && r <= '9' || strings.ContainsRune("._+-", r)) {
			return false
		}
	}
	return true
}

// ValidSHA256 reports whether sum is a 64-character hexadecimal SHA-256 digest.
func ValidSHA256(sum string) bool {
	if len(sum) != 64 {
		return false
	}
	for _, r := range sum {
		if !(r >= '0' && r <= '9' || r >= 'a' && r <= 'f' || r >= 'A' && r <= 'F') {
			return false
		}
	}
	return true
}

// ValidReleaseBase accepts an http(s) URL without userinfo, query or fragment.
func ValidReleaseBase(raw string) bool {
	if raw == "" || strings.ContainsAny(raw, " \t\r\n'\"") {
		return false
	}
	u, err := url.Parse(raw)
	if err != nil || (u.Scheme != "https" && u.Scheme != "http") || u.Host == "" {
		return false
	}
	return u.User == nil && u.RawQuery == "" && u.Fragment == ""
}

// ParseReleaseSHA256 parses either a single 64-hex digest or comma-separated arch=hex pairs
// (for example "amd64=<hex>,arm64=<hex>").
func ParseReleaseSHA256(raw string) (single string, perArch map[string]string, err error) {
	s := strings.TrimSpace(raw)
	if s == "" {
		return "", nil, nil
	}
	if !strings.ContainsAny(s, "=,") {
		if !ValidSHA256(s) {
			return "", nil, fmt.Errorf("%q is not a 64-character hexadecimal SHA-256 digest", raw)
		}
		return strings.ToLower(s), nil, nil
	}
	perArch = make(map[string]string, 2)
	for item := range strings.SplitSeq(s, ",") {
		item = strings.TrimSpace(item)
		if item == "" {
			return "", nil, errors.New("empty entry in release SHA-256 list")
		}
		arch, sum, ok := strings.Cut(item, "=")
		arch, sum = strings.ToLower(strings.TrimSpace(arch)), strings.TrimSpace(sum)
		if !ok || PanelReleaseAssets[arch] == "" {
			return "", nil, fmt.Errorf("%q must be a 64-hex digest or amd64=<sha256>,arm64=<sha256>", item)
		}
		if !ValidSHA256(sum) {
			return "", nil, fmt.Errorf("invalid SHA-256 digest for %s: %q", arch, sum)
		}
		if _, dup := perArch[arch]; dup {
			return "", nil, fmt.Errorf("duplicate SHA-256 entry for %s", arch)
		}
		perArch[arch] = strings.ToLower(sum)
	}
	return "", perArch, nil
}

// Validate checks Tag, BaseURL and any pinned SHA-256 digests before opening an SSH connection.
func (r *PanelRelease) Validate() error {
	if r == nil {
		return errors.New("panel release is nil")
	}
	if !ValidReleaseTag(r.Tag) {
		return fmt.Errorf("release tag %q must be a tag name such as v2.0.0 or mintyx-v0.10.0", r.Tag)
	}
	if r.BaseURL != "" && !ValidReleaseBase(r.BaseURL) {
		return fmt.Errorf("release base URL %q must be an http:// or https:// URL without query or fragment", r.BaseURL)
	}
	if r.SHA256 != "" && len(r.PerArchSHA256) > 0 {
		return errors.New("cannot set both SHA256 and PerArchSHA256 on PanelRelease")
	}
	if r.SHA256 != "" && !ValidSHA256(r.SHA256) {
		return fmt.Errorf("release SHA-256 %q must be 64 hexadecimal characters", r.SHA256)
	}
	for arch, sum := range r.PerArchSHA256 {
		if PanelReleaseAssets[arch] == "" {
			return fmt.Errorf("unsupported release architecture %q; only amd64 and arm64 are supported", arch)
		}
		if !ValidSHA256(sum) {
			return fmt.Errorf("release SHA-256 for %s (%q) must be 64 hexadecimal characters", arch, sum)
		}
	}
	return nil
}

// Archs lists the server CPUs this release configuration can install onto.
func (r *PanelRelease) Archs() []string {
	if r == nil {
		return nil
	}
	if len(r.PerArchSHA256) == 0 {
		return []string{"amd64", "arm64"}
	}
	var out []string
	for _, arch := range []string{"amd64", "arm64"} {
		if _, ok := r.PerArchSHA256[arch]; ok {
			out = append(out, arch)
		}
	}
	return out
}

// PinnedFor returns the lowercase pinned digest for arch, or "" when SHA256SUMS.txt from the
// release should be consulted on the server.
func (r *PanelRelease) PinnedFor(arch string) (string, error) {
	if PanelReleaseAssets[arch] == "" {
		return "", fmt.Errorf("%w (linux/%s)", ErrNoPayload, arch)
	}
	if r.SHA256 != "" {
		return strings.ToLower(r.SHA256), nil
	}
	if len(r.PerArchSHA256) > 0 {
		sum, ok := r.PerArchSHA256[arch]
		if !ok {
			return "", fmt.Errorf("%w: no release checksum pinned for linux/%s", ErrNoPayload, arch)
		}
		return strings.ToLower(sum), nil
	}
	return "", nil
}

func (r *PanelRelease) baseURL() string {
	if r.BaseURL == "" {
		return DefaultPanelReleaseBase
	}
	return strings.TrimRight(r.BaseURL, "/")
}

const panelReleaseInstallBody = shSHA256 + shInstallPkg + shFetch + `
if [ -n "$PINNED" ] && [ -f "$DEST" ] && [ "$(sha256_of "$DEST")" = "$PINNED" ]; then
  echo "panel=unchanged"
  exit 0
fi

if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
  install_pkg curl >&2 || { echo "problem=no-downloader"; exit 10; }
fi

work=$(mktemp -d)
trap 'rm -rf "$work"; rm -f "$DEST.new"' EXIT

expected="$PINNED"
if [ -z "$expected" ]; then
  fetch "$BASE/$TAG/SHA256SUMS.txt" "$work/SHA256SUMS.txt" || { echo "problem=checksums-download"; exit 11; }
  published=$(awk -v asset="$ASSET" '
    NF >= 2 {
      name = $2
      sub(/^\*/, "", name)
      sub(/^\.\//, "", name)
      if (name == asset) { print tolower($1); exit }
    }
  ' "$work/SHA256SUMS.txt" | tr -d ' \r')
  if ! printf '%s\n' "$published" | grep -Eq '^[0-9a-f]{64}$'; then
    echo "problem=checksums"
    echo "SHA256SUMS.txt has no valid SHA-256 entry for $ASSET" >&2
    exit 15
  fi
  expected="$published"
  if [ -f "$DEST" ] && [ "$(sha256_of "$DEST")" = "$expected" ]; then
    echo "panel=unchanged"
    exit 0
  fi
fi

fetch "$BASE/$TAG/$ASSET" "$work/mintyx" || { echo "problem=download"; exit 11; }
actual=$(sha256_of "$work/mintyx")
if [ "$actual" != "$expected" ]; then
  echo "problem=digest"
  echo "panel download digest: got $actual, expected $expected" >&2
  exit 12
fi

mkdir -p "$(dirname "$DEST")"
cp "$work/mintyx" "$DEST.new"
chmod 755 "$DEST.new"
if [ -f "$DEST" ]; then was=updated; else was=installed; fi
mv -f "$DEST.new" "$DEST"
echo "panel=$was"
`

func (d *deployRun) installPanelFromRelease(ctx context.Context, arch, pinned string) (detail string, replaced bool, err error) {
	rel := d.req.PanelRelease
	asset := PanelReleaseAssets[arch]
	out, err := d.c.RunRoot(ctx, Script{Name: "panel-release-install", Body: panelReleaseInstallBody, Vars: []Var{
		{"DEST", PanelBinaryPath},
		{"BASE", rel.baseURL()},
		{"TAG", rel.Tag},
		{"ASSET", asset},
		{"PINNED", pinned},
	}})
	if err != nil {
		return "", false, panelReleaseProblem(out, rel.Tag, err)
	}
	switch state := out.Values()["panel"]; state {
	case "unchanged":
		return "unchanged", false, nil
	case "installed", "updated":
		return rel.Tag + " " + state, true, nil
	default:
		return state, true, nil
	}
}

func panelReleaseProblem(out Output, tag string, err error) error {
	switch out.Values()["problem"] {
	case "no-downloader":
		return fmt.Errorf("the server has neither curl nor wget and none could be installed: %w", err)
	case "checksums-download":
		return fmt.Errorf("the server could not download SHA256SUMS.txt for release %s: %w", tag, err)
	case "checksums":
		return fmt.Errorf("release %s SHA256SUMS.txt lists no valid digest for this server's architecture: %w", tag, err)
	case "download":
		return fmt.Errorf("the server could not download the panel binary for release %s: %w", tag, err)
	case "digest":
		return fmt.Errorf("the panel download for release %s does not match its expected SHA-256 checksum, nothing was installed: %w", tag, err)
	}
	return err
}

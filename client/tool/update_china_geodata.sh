#!/usr/bin/env bash
# Rebuilds core/geodata/cn_domain.mrs and cn_ip.mrs from the GEOSITE.dat and
# GEOIP.metadb that core/geodata/SOURCE pins by location and sha256, then checks
# them against those databases with the core's China-direct tests.
#
#   bash tool/update_china_geodata.sh                        rebuild from the pinned inputs
#   bash tool/update_china_geodata.sh GEOSITE_URL GEOIP_URL   pin other inputs and rebuild
#
# A location is an https:// URL or git:<commit>:<path> in this repository. Pin an
# upstream file by a URL that names a commit or a dated release, never a branch or
# the moving `latest` release, or the next rebuild fails its sha256 check.
set -euo pipefail

root=$(git rev-parse --show-toplevel)
source_file="$root/core/geodata/SOURCE"

if [ $# -ne 0 ] && [ $# -ne 2 ]; then
  sed -n '6,7s/^# *//p' "$0" >&2
  exit 2
fi

# go.exe needs drive paths, and Git Bash converts only an argument that looks like one POSIX path.
native() {
  if command -v cygpath >/dev/null 2>&1; then
    cygpath -m "$1"
  else
    printf '%s\n' "$1"
  fi
}

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

pinned() {
  tr -d '\r' <"$source_file" | awk -v key="$1" '$1 == key { print $2, $3 }'
}

# The domains the script drops from the geosite: `exclude <domain>` lines, kept across pins.
excluded() {
  tr -d '\r' <"$source_file" | awk '$1 == "exclude" { print $2 }'
}

fetch() {
  case "$1" in
    git:*) git -C "$root" cat-file blob "${1#git:}" >"$2" ;;
    https://*) curl -fsSL "$1" -o "$2" ;;
    *)
      echo "unsupported input location: $1" >&2
      exit 1
      ;;
  esac
}

if [ $# -eq 2 ]; then
  geosite_url=$1 geosite_sum=''
  geoip_url=$2 geoip_sum=''
else
  read -r geosite_url geosite_sum <<<"$(pinned geosite)"
  read -r geoip_url geoip_sum <<<"$(pinned geoip)"
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for input in "GEOSITE.dat $geosite_url $geosite_sum" "GEOIP.metadb $geoip_url $geoip_sum"; do
  read -r name url sum <<<"$input"
  if [ -z "$url" ]; then
    echo "core/geodata/SOURCE pins no location for $name" >&2
    exit 1
  fi
  fetch "$url" "$tmp/$name"
  if [ -n "$sum" ] && [ "$(sha256 "$tmp/$name")" != "$sum" ]; then
    echo "$name from $url does not match the sha256 core/geodata/SOURCE pins" >&2
    exit 1
  fi
done

(
  cd "$root/core"
  CGO_ENABLED=0 go run ./cmd/gengeodata \
    -geosite-dat "$(native "$tmp/GEOSITE.dat")" \
    -mmdb "$(native "$tmp/GEOIP.metadb")" \
    -exclude "$(excluded | paste -sd, -)" \
    -out-dir geodata
)

# A rebuild keeps the notes on where the pinned inputs came from; a new pin keeps only the header.
notes='/^#/'
[ $# -eq 0 ] || notes='/^#/ { print; exit }'
{
  tr -d '\r' <"$source_file" | awk "$notes"
  printf 'geosite %s %s\n' "$geosite_url" "$(sha256 "$tmp/GEOSITE.dat")"
  printf 'geoip %s %s\n' "$geoip_url" "$(sha256 "$tmp/GEOIP.metadb")"
  excluded | sed 's/^/exclude /'
  printf 'cn_domain.mrs %s\n' "$(sha256 "$root/core/geodata/cn_domain.mrs")"
  printf 'cn_ip.mrs %s\n' "$(sha256 "$root/core/geodata/cn_ip.mrs")"
} >"$tmp/SOURCE"
mv "$tmp/SOURCE" "$source_file"

if ! (
  cd "$root/core"
  MYNTRA_GEODATA_DIR="$(native "$tmp")" CGO_ENABLED=0 go test -count=1 \
    -run 'TestEmbeddedChina|TestChinaGoldenCorpus' .
); then
  echo "the rebuilt sets disagree with their inputs; a verdict the new inputs changed belongs in core/testdata/china_direct.txt" >&2
  exit 1
fi
echo "rebuilt core/geodata from $geosite_url and $geoip_url"

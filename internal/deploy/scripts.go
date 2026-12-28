package deploy

// Everything the deployer changes on the server is in this file, as POSIX sh run by root.
// Scripts report through `key=value` lines on stdout; stderr is only for humans.

const (
	PanelBinaryPath      = "/usr/local/bin/mintyx"
	DataDir              = "/var/lib/mintyx"
	XrayDir              = "/usr/local/lib/mintyx"
	PanelAddr            = "127.0.0.1:8088"
	UnitPath             = "/etc/systemd/system/mintyx.service"
	SSHDDropIn           = "/etc/ssh/sshd_config.d/00-mintyx-keylogin.conf"
	MyntraLinkUser       = "mintyx-link"
	MyntraLinkHome       = "/var/lib/mintyx-link"
	MyntraLinkSSHDDropIn = "/etc/ssh/sshd_config.d/05-mintyx-link.conf"
	MyntraLinkLock       = "/run/mintyx-link.lock"
	SSHDConfigPath       = "/etc/ssh/sshd_config"

	// XrayVersion is the one Xray-core release the deployer installs, in the build of it that
	// build/xray/build.sh makes and that is published as a Mintyx release of its own, XrayTag. The
	// build is reproducible, so the digests in xrayAssets are those in build/xray/SHA256SUMS;
	// bumping either means rebuilding and updating all of them.
	XrayVersion     = "26.11.9"
	XrayTag         = "xray-v26.11.9-1"
	xrayReleaseBase = "https://github.com/Link2theWorld/mintyx/releases/download"
	// geoReleaseBase has the same version's own release, which geoip.dat and geosite.dat come with.
	geoReleaseBase = "https://github.com/XTLS/Xray-core/releases/download"
)

// asset is a file of a release and its SHA-256.
type asset struct{ name, sha256 string }

// xrayAssets maps a Go architecture to its Xray in XrayTag.
var xrayAssets = map[string]asset{
	"amd64": {"xray-linux-amd64", "21b2fef1d42c3425a0a428370652af36405ad41f27654376bca0d1b5c78f5aac"},
	"arm64": {"xray-linux-arm64", "660c93ed0d2bdb0babbba60a7b7c2936e1f0db000d116605538fa33f2cf70f41"},
}

// geoAsset is the zip of the official release that the geo files are taken from, whichever
// architecture the server has.
var geoAsset = asset{"Xray-linux-64.zip", "b651f7e1d9966ee2c1b1ee1bf8b52c72771824d3065dce96bbc8bcc19ed95f82"}

const unitFile = unitHead + unitExec + unitTail

// unitFor is the unit for a panel whose Xray reads its geo files from geoDir ("" for beside the
// Xray binary). geoDir has passed ValidGeoDir, so it needs no quoting.
func unitFor(geoDir string) string {
	if geoDir == "" {
		return unitFile
	}
	return unitHead + unitExec + ` -geo-dir ` + geoDir + unitTail
}

const unitHead = `[Unit]
Description=Mintyx panel
After=network-online.target
Wants=network-online.target

[Service]
`

const unitExec = `ExecStart=` + PanelBinaryPath + ` -data ` + DataDir + ` -listen ` + PanelAddr + ` -xray ` + XrayDir + `/xray`

// ExecReload sends SIGHUP to the panel alone, which rereads its TLS certificate; signalling the
// whole unit would reach Xray too, which does not take SIGHUP.
//
// KillMode=mixed sends a stop's SIGTERM to the panel alone too. The panel stops Caddy, saves the
// traffic Xray counted since the last tick, then stops Xray; under the default, control-group,
// Xray would get the signal at the same moment and be gone before the panel could ask it.
// systemd sends SIGKILL to what is left once the panel exits, or to everything if TimeoutStopSec
// runs out first; its default, 90 seconds on most systems, is far more than the panel needs.
const unitTail = `
ExecReload=/bin/kill -HUP $MAINPID
KillMode=mixed
Restart=on-failure
RestartSec=3
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target`

const inspectBody = `
echo "os=$(uname -s)"
echo "arch=$(uname -m)"
if [ -d /run/systemd/system ] && command -v systemctl >/dev/null 2>&1; then
  echo "systemd=1"
else
  echo "systemd=0"
fi
`

// shInstallPkg defines install_pkg for the handful of tools a minimal image may lack.
const shInstallPkg = `
install_pkg() {
  if command -v apt-get >/dev/null 2>&1; then
    DEBIAN_FRONTEND=noninteractive apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "$1"
  elif command -v dnf >/dev/null 2>&1; then dnf install -y -q "$1"
  elif command -v yum >/dev/null 2>&1; then yum install -y -q "$1"
  elif command -v apk >/dev/null 2>&1; then apk add --no-cache "$1"
  elif command -v pacman >/dev/null 2>&1; then pacman -Sy --noconfirm "$1"
  elif command -v zypper >/dev/null 2>&1; then zypper --non-interactive install "$1"
  else return 1
  fi
}
`

// shFetch defines fetch URL FILE with whichever of curl and wget the server has.
const shFetch = `
fetch() {
  if command -v curl >/dev/null 2>&1; then curl -fsSL --retry 3 --connect-timeout 20 -o "$2" "$1"
  else wget -q -O "$2" "$1"
  fi
}
`

// Xray must match the digest pinned in this program; an installed one that already does is left
// alone. Other builds of the same version give the same number, so nothing else tells them apart.
// It is tried where it will live, since /tmp may be mounted noexec.
//
// geoip.dat and geosite.dat come from the official zip, which must match both that release's .dgst
// file and the digest pinned here. Those already in DIR are kept, also when Xray is upgraded: the
// admin may have put their own there. Only UPDATE_GEO=1 replaces them with the release's.
const xrayInstallBody = shSHA256 + shInstallPkg + shFetch + `
want_geo() {
  [ "$UPDATE_GEO" = 1 ] || [ ! -f "$DIR/geoip.dat" ] || [ ! -f "$DIR/geosite.dat" ]
}
xray=installed
if [ -f "$DIR/xray" ]; then
  if [ "$(sha256_of "$DIR/xray")" = "$PINNED" ]; then xray=present; else xray=updated; fi
fi
had_geo=0
if [ -f "$DIR/geoip.dat" ] || [ -f "$DIR/geosite.dat" ]; then had_geo=1; fi
if [ "$xray" = present ] && ! want_geo; then
  echo "xray=present"
  echo "geo=kept"
  exit 0
fi

unpack() {
  if command -v unzip >/dev/null 2>&1; then unzip -q -o "$1" -d "$2"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2"
  elif command -v bsdtar >/dev/null 2>&1; then bsdtar -xf "$1" -C "$2"
  elif command -v busybox >/dev/null 2>&1; then busybox unzip -q -o "$1" -d "$2"
  else return 127
  fi
}

if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
  install_pkg curl >&2 || { echo "problem=no-downloader"; exit 10; }
fi

work=$(mktemp -d)
trap 'rm -rf "$work"; rm -f "$DIR/xray.new"' EXIT
if [ "$xray" != present ]; then
  fetch "$BASE/$TAG/$ASSET" "$work/xray" || { echo "problem=download"; exit 11; }
  actual=$(sha256_of "$work/xray")
  if [ "$actual" != "$PINNED" ]; then
    echo "problem=digest"
    echo "Xray download digest: got $actual, expected $PINNED" >&2
    exit 12
  fi
fi

mkdir "$work/out"
if want_geo; then
  fetch "$GEO_BASE/v$VERSION/$GEO_ASSET" "$work/geo.zip" || { echo "problem=download"; exit 11; }
  fetch "$GEO_BASE/v$VERSION/$GEO_ASSET.dgst" "$work/geo.zip.dgst" || { echo "problem=download"; exit 11; }
  published=$(awk -F'= *' '$1 == "SHA2-256" || $1 == "SHA256" { print $2; exit }' "$work/geo.zip.dgst" | tr -d ' \r')
  actual=$(sha256_of "$work/geo.zip")
  if [ -z "$published" ] || [ "$actual" != "$published" ] || [ "$actual" != "$GEO_PINNED" ]; then
    echo "problem=digest"
    echo "geo files download digest: got $actual, release says ${published:-nothing}, expected $GEO_PINNED" >&2
    exit 12
  fi
  if ! unpack "$work/geo.zip" "$work/out"; then
    rm -rf "$work/out"; mkdir "$work/out"
    install_pkg unzip >&2 && unpack "$work/geo.zip" "$work/out" || { echo "problem=unpack"; exit 13; }
  fi
  [ -f "$work/out/geoip.dat" ] && [ -f "$work/out/geosite.dat" ] || { echo "problem=unpack"; exit 13; }
fi

mkdir -p "$DIR"
if [ "$xray" != present ]; then
  cp "$work/xray" "$DIR/xray.new"
  chmod 755 "$DIR/xray.new"
  "$DIR/xray.new" version >/dev/null 2>&1 || { echo "problem=not-runnable"; exit 14; }
fi
geo_changed=0
for f in geoip.dat geosite.dat; do
  [ -f "$work/out/$f" ] || continue
  if [ -f "$DIR/$f" ]; then
    [ "$UPDATE_GEO" = 1 ] || continue
    if cmp -s "$work/out/$f" "$DIR/$f"; then continue; fi
  fi
  geo_changed=1
  cp "$work/out/$f" "$DIR/$f.new"
  chmod 644 "$DIR/$f.new"
  mv -f "$DIR/$f.new" "$DIR/$f"
done
if [ "$xray" != present ]; then mv -f "$DIR/xray.new" "$DIR/xray"; fi
echo "xray=$xray"
if [ "$geo_changed" = 0 ]; then echo "geo=kept"
elif [ "$had_geo" = 1 ]; then echo "geo=updated"
else echo "geo=installed"
fi
`

const serviceBody = `
mkdir -p "$DATA"
chmod 700 "$DATA"
# Looked at before the panel starts, which creates the database: a new panel has no admin but
# the one the deployer is about to make.
if [ -f "$DATA/mintyx.db" ]; then
  echo "database=existing"
else
  echo "database=new"
fi
pending="$UNIT_PATH.pending"
restart_unit=0
if [ ! -f "$UNIT_PATH" ] || [ "$(cat "$UNIT_PATH")" != "$UNIT" ]; then
  printf '%s\n' "$UNIT" > "$UNIT_PATH.new"
  chmod 644 "$UNIT_PATH.new"
  : > "$pending"
  mv -f "$UNIT_PATH.new" "$UNIT_PATH"
  restart_unit=1
elif [ -f "$pending" ]; then
  restart_unit=1
fi
if [ "$restart_unit" = 1 ]; then
  systemctl daemon-reload
fi
systemctl enable mintyx.service >/dev/null 2>&1 || systemctl enable mintyx.service
# An earlier run that stopped partway left a new build on disk and the old one running: the panel, or
# the Xray or Caddy in LIB, which it starts again only when it is itself restarted.
stale=0
pid=$(systemctl show -p MainPID mintyx.service 2>/dev/null | cut -d= -f2)
if [ "${pid:-0}" != 0 ] && [ "$(readlink "$PROC/$pid/exe" 2>/dev/null)" != "$BIN" ]; then
  stale=1
elif ls -l "$PROC"/[0-9]*/exe 2>/dev/null | grep -q -- "-> $LIB/.* (deleted)\$"; then
  stale=1
fi
if [ "$restart_unit" = 1 ] || [ "$RESTART" = 1 ] || [ "$stale" = 1 ]; then
  systemctl restart mintyx.service
  rm -f "$pending"
  echo "service=restarted"
else
  systemctl start mintyx.service
  echo "service=started"
fi
`

// A panel without an admin keeps the key its setup asks for in this file (mode 0600 in the
// 0700 data directory), named by panel.SetupKeyFileName, and removes it once set up.
const setupKeyBody = `
key=$(head -n 1 "$DATA/setup-key" 2>/dev/null || true)
printf 'key=%s\n' "$key"
`

const serviceLogBody = `
journalctl -u mintyx.service -n 15 --no-pager 2>/dev/null || true
`

// Only an active firewall is touched, and only for the line's port; the panel port stays closed.
const firewallBody = `
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "^Status: active"; then
  ufw allow "$PORT/tcp" >/dev/null
  echo "firewall=ufw"
elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
  firewall-cmd --quiet --add-port="$PORT/tcp"
  firewall-cmd --quiet --permanent --add-port="$PORT/tcp"
  echo "firewall=firewalld"
else
  echo "firewall=none"
fi
`

// The panel program prints `username: ...` and `password: ...`; turned into key=value here.
// set -e makes a failing command end the script with its own exit code and stderr.
const resetPasswordBody = `
if [ -n "$PROC" ]; then
  # A configured path alone may point to a stale database; match an open file by inode.
  pid=$(systemctl show -p MainPID mintyx.service 2>/dev/null) || pid=
  pid=${pid#MainPID=}
  verified=no
  case "$pid" in
    ''|0|*[!0-9]*) ;;
    *) for fd in "$PROC/$pid/fd/"*; do
         if [ "$fd" -ef "$DATA/mintyx.db" ]; then verified=yes; break; fi
       done ;;
  esac
  # Use the running build so reset cannot migrate its database to a different version.
  BIN="$PROC/$pid/exe"
  if [ "$verified" != yes ] || [ ! -x "$BIN" ]; then
    echo "problem=unverified-store"
    exit 0
  fi
fi
if [ ! -x "$BIN" ] || [ ! -f "$DATA/mintyx.db" ]; then
  echo "problem=not-installed"
  exit 0
fi
out=$("$BIN" reset-password -data "$DATA")
printf '%s\n' "$out" | sed -n 's/^username: /user=/p; s/^password: /password=/p'
`

// `sshd -T` prints the effective settings; it needs root to read the host keys.
const sshdSettingsBody = `
sshd_bin=$(command -v sshd || echo /usr/sbin/sshd)
"$sshd_bin" -T
`

const authorizedKeysAddBody = `
umask 077
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"
f="$HOME/.ssh/authorized_keys"
touch "$f"
chmod 600 "$f"
if ! grep -qxF -- "$KEY" "$f"; then
  # A last line without a newline would swallow the key and break the one already on it.
  [ -z "$(tail -c 1 "$f")" ] || echo >> "$f"
  printf '%s\n' "$KEY" >> "$f"
fi
echo "key=added"
`

// grep exits 1 when no line is left, which is fine; anything above that is a read error, and
// the file must not be replaced by a partial copy then. A regular file is swapped in whole with
// mv. A symlink (say, to a file that configuration management keeps) is written through instead,
// like the add script appends through it, so the link, the file it points to and that file's
// owner and mode all stay as they were.
const authorizedKeysRemoveBody = `
umask 077
f="$HOME/.ssh/authorized_keys"
if [ -f "$f" ]; then
  tmp=$(mktemp "$HOME/.ssh/authorized_keys.mintyx.XXXXXX")
  trap 'rm -f "$tmp"' EXIT
  rc=0
  grep -vxF -- "$KEY" "$f" > "$tmp" || rc=$?
  if [ "$rc" -gt 1 ]; then
    echo "could not read $f; left it unchanged" >&2
    exit 1
  fi
  if [ -L "$f" ]; then
    cat "$tmp" > "$f"
  else
    mv -f "$tmp" "$f"
  fi
fi
echo "key=removed"
`

const shSSHD = `
sshd_bin=$(command -v sshd || echo /usr/sbin/sshd)
reload_sshd() {
  systemctl reload ssh.service 2>/dev/null || systemctl reload sshd.service 2>/dev/null || {
    [ -f /run/sshd.pid ] && kill -HUP "$(cat /run/sshd.pid)"
  }
}
`

// The drop-in is removed again unless sshd accepts it AND reports passwords off; sshd reads
// the first value it meets, hence a file name that sorts before cloud-init's 50-*.conf.
const keyLoginApplyBody = shSSHD + `
mkdir -p "$(dirname "$DROPIN")"
valid=0
for kbd in KbdInteractiveAuthentication ChallengeResponseAuthentication; do
  printf '# Written by mintyx-deploy: log in with a key, not a password.\nPasswordAuthentication no\n%s no\n' "$kbd" > "$DROPIN"
  chmod 644 "$DROPIN"
  if "$sshd_bin" -t 2>/dev/null; then valid=1; break; fi
done
if [ "$valid" != 1 ]; then
  "$sshd_bin" -t >&2 || true
  rm -f "$DROPIN"
  echo "result=invalid"
  exit 0
fi
effective=$("$sshd_bin" -T 2>/dev/null | awk '$1 == "passwordauthentication" { print $2; exit }')
if [ "$effective" != no ]; then
  rm -f "$DROPIN"
  echo "result=still-on"
  echo "files=$(grep -rilE '^[[:space:]]*PasswordAuthentication[[:space:]]+yes' /etc/ssh/sshd_config /etc/ssh/sshd_config.d 2>/dev/null | tr '\n' ' ')"
  exit 0
fi
if ! reload_sshd; then
  rm -f "$DROPIN"
  echo "result=reload-failed"
  exit 0
fi
echo "result=applied"
`

const keyLoginRollbackBody = shSSHD + `
rm -f "$DROPIN"
reload_sshd
echo "result=rolled-back"
`

// panelInfoBody reads the panel's systemd ExecStart and running cmdline so the deployer discovers
// the panel's actual -listen address and -data directory instead of assuming defaults.
const panelInfoBody = `
unit_text=$(systemctl cat mintyx.service 2>/dev/null || cat "$UNIT_PATH" 2>/dev/null || true)
exec_line=$(printf '%s\n' "$unit_text" | awk '
  /\\$/ { sub(/\\$/, ""); buf = buf $0; next }
  { line = buf $0; buf = "" }
  line ~ /^[[:space:]]*ExecStart[[:space:]]*=/ {
    sub(/^[[:space:]]*ExecStart[[:space:]]*=[[:space:]]*/, "", line)
    if (length(line) > 0) last = line
  }
  END { print last }
')
printf 'exec=%s\n' "$exec_line"
pid=$(systemctl show -p MainPID mintyx.service 2>/dev/null | cut -d= -f2 || true)
if [ -n "${pid:-}" ] && [ "$pid" != 0 ] && [ -r "$PROC/$pid/cmdline" ]; then
  cmdline=$(tr '\0' '\037' < "$PROC/$pid/cmdline")
  printf 'cmdline=%s\n' "$cmdline"
fi
`

// tokenCreateBody invokes `mintyx token create` directly against the panel database as root.
// It checks `mintyx -h` first so an older panel binary without the subcommand is never accidentally
// launched as a second panel server.
const tokenCreateBody = `
if [ ! -x "$BIN" ] || [ ! -f "$DATA/mintyx.db" ]; then
  echo "problem=not-installed"
  exit 0
fi
if ! "$BIN" -h 2>&1 | grep -q 'mintyx token create'; then
  echo "problem=too-old"
  exit 0
fi
errf=$(mktemp)
trap 'rm -f "$errf"' EXIT
rc=0
out=$("$BIN" token create -data "$DATA" -name "$NAME" -scope "$SCOPE" -json 2>"$errf") || rc=$?
if [ "$rc" -eq 0 ]; then
  printf 'token_json=%s\n' "$out"
  exit 0
fi
err=$(cat "$errf")
printf '%s\n' "$err" >&2
case "$err" in
  *"no admin account"*) echo "problem=not-deployed"; exit 0 ;;
  *"already 50 tokens"*) echo "problem=too-many-tokens"; exit 0 ;;
esac
exit "$rc"
`

// tokenRevokeBody revokes the API token a failed pairing created. It is best effort: a panel binary
// without `mintyx token revoke` is left alone rather than started as a second panel server.
const tokenRevokeBody = `
if [ ! -x "$BIN" ] || ! "$BIN" -h 2>&1 | grep -q 'mintyx token revoke'; then
  echo "revoked=no"
  exit 0
fi
"$BIN" token revoke -data "$DATA" -id "$ID" >/dev/null
echo "revoked=yes"
`

// tokenRevokeHashBody revokes the API token whose SHA-256 is $SHA256, left by an earlier pairing
// from this computer. A panel that can only revoke by id keeps it: after the database is rebuilt,
// that id may belong to another computer's token.
const tokenRevokeHashBody = `
if [ ! -x "$BIN" ] || ! "$BIN" -h 2>&1 | grep -qF -- '-sha256 HEX'; then
  echo "revoked=unsupported"
  exit 0
fi
errf=$(mktemp)
trap 'rm -f "$errf"' EXIT
rc=0
"$BIN" token revoke -data "$DATA" -sha256 "$SHA256" >/dev/null 2>"$errf" || rc=$?
if [ "$rc" -eq 0 ]; then
  echo "revoked=yes"
  exit 0
fi
err=$(cat "$errf")
case "$err" in
  *"no API token with this SHA-256"*) echo "revoked=gone"; exit 0 ;;
esac
printf '%s\n' "$err" >&2
exit "$rc"
`

// myntraLinkLockBody has the scripts that change mintyx-link's authorized_keys take turns on the
// root-owned LOCK, so a removal's rewrite cannot drop a key that another computer's pairing appends
// meanwhile. The lock ends with the script's shell; a server without flock(1) runs them unlocked.
const myntraLinkLockBody = `
if command -v flock >/dev/null 2>&1 && [ -d "${LOCK%/*}" ]; then
  exec 9>>"$LOCK"
  flock 9 || { echo "could not lock $LOCK" >&2; exit 1; }
fi
`

// myntraLinkUserBody ensures the restricted system user exists with no password and a nologin
// shell, creates its .ssh/authorized_keys with 0700/0600 permissions, and appends one restricted
// key line idempotently.
const myntraLinkUserBody = myntraLinkLockBody + `
nologin=""
for s in /usr/sbin/nologin /sbin/nologin /bin/false /usr/bin/false; do
  if [ -x "$s" ]; then nologin="$s"; break; fi
done
if [ -z "$nologin" ]; then
  echo "no nologin shell found on server" >&2
  exit 1
fi
if ! id "$USER" >/dev/null 2>&1; then
  if command -v useradd >/dev/null 2>&1; then
    useradd -r -d "$HOME_DIR" -m -s "$nologin" "$USER"
    if command -v usermod >/dev/null 2>&1; then
      usermod -p '*' "$USER" 2>/dev/null || true
    fi
  elif command -v adduser >/dev/null 2>&1; then
    adduser -S -D -h "$HOME_DIR" -s "$nologin" "$USER"
  else
    echo "neither useradd nor adduser is available" >&2
    exit 1
  fi
else
  cur_shell=$(getent passwd "$USER" 2>/dev/null | cut -d: -f7 || awk -F: -v u="$USER" '$1 == u { print $7; exit }' /etc/passwd || true)
  case "$cur_shell" in
    /usr/sbin/nologin|/sbin/nologin|/bin/false|/usr/bin/false) ;;
    *)
      if command -v usermod >/dev/null 2>&1; then
        usermod -s "$nologin" "$USER"
      else
        echo "existing user $USER has shell $cur_shell and cannot be changed to $nologin" >&2
        exit 1
      fi
      ;;
  esac
fi
home=$(getent passwd "$USER" 2>/dev/null | cut -d: -f6 || awk -F: -v u="$USER" '$1 == u { print $6; exit }' /etc/passwd || true)
if [ -z "$home" ]; then home="$HOME_DIR"; fi
if [ "$home" != "$HOME_DIR" ]; then
  echo "existing user $USER has home $home, not $HOME_DIR; refusing to change it as root" >&2
  exit 1
fi
for p in "$home" "$home/.ssh" "$home/.ssh/authorized_keys"; do
  if [ -L "$p" ]; then
    echo "refusing to follow the symbolic link $p" >&2
    exit 1
  fi
done
uid=$(id -u "$USER")
gid=$(id -g "$USER")
umask 077
mkdir -p "$home" "$home/.ssh"
chmod 700 "$home" "$home/.ssh"
f="$home/.ssh/authorized_keys"
touch "$f"
chmod 600 "$f"
if ! grep -qxF -- "$KEY" "$f"; then
  [ -z "$(tail -c 1 "$f")" ] || echo >> "$f"
  printf '%s\n' "$KEY" >> "$f"
fi
chown "$uid:$gid" "$home" "$home/.ssh" "$f"
echo "home=$home"
echo "key=added"
`

// myntraLinkRemoveKeyBody removes the lines of the restricted account's authorized_keys that carry
// PUBKEY ("ssh-ed25519 AAAA…"), whatever their options and comment say by now, and answers
// key=removed, or key=absent when no line has it.
const myntraLinkRemoveKeyBody = myntraLinkLockBody + `
case "$PUBKEY" in
  ssh-*" "?*) ;;
  *) echo "PUBKEY is not a public key" >&2; exit 1 ;;
esac
if ! id "$USER" >/dev/null 2>&1; then
  echo "key=absent"
  exit 0
fi
home=$(getent passwd "$USER" 2>/dev/null | cut -d: -f6 || awk -F: -v u="$USER" '$1 == u { print $6; exit }' /etc/passwd || true)
if [ -z "$home" ]; then home="$HOME_DIR"; fi
f="$home/.ssh/authorized_keys"
if [ -L "$home" ] || [ -L "$home/.ssh" ] || [ -L "$f" ]; then
  echo "refusing to follow a symbolic link under $home" >&2
  exit 1
fi
if [ ! -f "$f" ]; then
  echo "key=absent"
  exit 0
fi
rc=0
grep -qF -- "$PUBKEY" "$f" || rc=$?
case "$rc" in
  0) ;;
  1) echo "key=absent"; exit 0 ;;
  *) echo "could not read $f" >&2; exit 1 ;;
esac
uid=$(id -u "$USER")
gid=$(id -g "$USER")
umask 077
tmp=$(mktemp "$home/.ssh/authorized_keys.mintyx.XXXXXX")
trap 'rm -f "$tmp"' EXIT
rc=0
grep -vF -- "$PUBKEY" "$f" > "$tmp" || rc=$?
if [ "$rc" -gt 1 ]; then
  echo "could not read $f; left it unchanged" >&2
  exit 1
fi
chmod 600 "$tmp"
mv -f "$tmp" "$f"
chown "$uid:$gid" "$f"
echo "key=removed"
`

// myntraLinkSSHDBody narrows sshd to `AllowTcpForwarding local` for USER alone: the key's permitopen
// bounds -L but not -R, so a key that can forward at all could otherwise open listeners on the
// server. It writes a `Match User` drop-in only when sshd_config includes sshd_config.d, checks
// `sshd -t` and that root's effective setting is unchanged, and reloads sshd. Where it cannot narrow
// a setting that already allows local forwarding, it leaves sshd alone and reports already-allowed.
const myntraLinkSSHDBody = shSSHD + `
effective_fwd() {
  "$sshd_bin" -T -C "user=$1,host=localhost,addr=127.0.0.1" 2>/dev/null | awk '$1 == "allowtcpforwarding" { print tolower($2); exit }'
}
allows_local() {
  case "$1" in yes|all|local) return 0 ;; *) return 1 ;; esac
}
cur=$(effective_fwd "$USER")
if [ "$cur" = local ]; then
  echo "result=already-allowed"
  exit 0
fi
if [ -z "$cur" ]; then
  global=$("$sshd_bin" -T 2>/dev/null | awk '$1 == "allowtcpforwarding" { print tolower($2); exit }' || true)
  if allows_local "$global"; then
    echo "result=already-allowed"
    exit 0
  fi
  if [ -z "$global" ]; then
    echo "result=unknown"
    exit 0
  fi
fi
give_up() {
  rm -f "$DROPIN"
  if allows_local "$cur"; then
    echo "result=already-allowed"
  else
    echo "result=$1"
  fi
  exit 0
}
if [ ! -f "$SSHD_CONFIG" ] || ! grep -qiE '^[[:space:]]*Include[[:space:]].*sshd_config\.d' "$SSHD_CONFIG"; then
  if allows_local "$cur"; then
    echo "result=already-allowed"
  else
    echo "result=no-include"
  fi
  exit 0
fi
root_before=$(effective_fwd root)
mkdir -p "$(dirname "$DROPIN")"
printf '# Written by mintyx-deploy: %s may only forward to the local panel.\nMatch User %s\n    AllowTcpForwarding local\n' "$USER" "$USER" > "$DROPIN"
chmod 644 "$DROPIN"
if ! "$sshd_bin" -t 2>/dev/null; then
  "$sshd_bin" -t >&2 || true
  give_up invalid
fi
root_after=$(effective_fwd root)
if [ -n "$root_before" ] && [ "$root_after" != "$root_before" ]; then
  give_up leaked
fi
if [ "$(effective_fwd "$USER")" != local ]; then
  give_up still-off
fi
if ! reload_sshd; then
  rm -f "$DROPIN"
  echo "result=reload-failed"
  exit 0
fi
echo "result=applied"
`

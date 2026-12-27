use ipnet::IpNet;
use std::fmt::Write;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

const ANCHOR: &str = "com.apple/250.MyntraKillSwitch";
const TOKEN_FILE: &str = "/var/run/myntra-killswitch.token";
#[cfg(target_os = "macos")]
const BOOT_DAEMON: &str = "/Library/LaunchDaemons/io.github.link2theworld.myntra.bootguard.plist";
const BOOT_RULES: &str = "/Library/Application Support/Myntra/boot-guard.conf";
#[cfg(target_os = "macos")]
const STRICT: &str = "/Library/Application Support/Myntra/strict";
/// Opens a strict block without hiding that it did: a restart or the next run
/// replaces the rule, and `no state` keeps no connection going past it.
const OPENED_LABEL: &str = "myntra-opened";
/// How Apple's `/etc/pf.conf` calls every block under its name, this one among them.
const CALL: &str = "anchor \"com.apple/*\"";
const RESTORES: u32 = 5;
const FIRST_WAIT: Duration = Duration::from_secs(5);
const LONGEST_WAIT: Duration = Duration::from_secs(60);
const DHCP_V4: [&str; 4] = [
    "255.255.255.255/32",
    "10.0.0.0/8",
    "172.16.0.0/12",
    "192.168.0.0/16",
];
const DHCP_V6: [&str; 2] = ["ff02::1:2/128", "fe80::/10"];
const DHCP_V6_IN: &str = "fe80::/10";

fn valid_tun(name: &str) -> bool {
    name.strip_prefix("utun").is_some_and(|suffix| {
        !suffix.is_empty() && name.len() < 16 && suffix.bytes().all(|byte| byte.is_ascii_digit())
    })
}

pub(super) fn render_pf_rules(
    tun_interface: Option<&str>,
    lan: &[IpNet],
    core_gid: Option<u32>,
    ssh: &[u16],
) -> String {
    // With state, pf passes a TCP connection by its first packet alone, which
    // would cut every older one, the Core's own link to the app among them.
    let mut rules = String::from("pass quick on lo0 all no state\n");
    if let Some(tun) = tun_interface.filter(|name| valid_tun(name)) {
        writeln!(rules, "pass out quick on {tun} all").unwrap();
        writeln!(rules, "pass in quick on {tun} all").unwrap();
    }
    rules.push_str(&ssh_rules(lan, ssh));
    // Root alone would let out every daemon that names the adapter itself.
    if let Some(gid) = core_gid {
        writeln!(
            rules,
            "pass out quick proto {{ tcp udp }} user root group {gid}"
        )
        .unwrap();
    }
    for server in DHCP_V4 {
        writeln!(
            rules,
            "pass out quick inet proto udp from any port 68 to {server} port 67"
        )
        .unwrap();
    }
    // A lease can come from a public or shared address, and only the DHCP client
    // listens there.
    rules.push_str("pass in quick inet proto udp from any port 67 to any port 68 no state\n");
    for server in DHCP_V6 {
        writeln!(
            rules,
            "pass out quick inet6 proto udp from any port 546 to {server} port 547"
        )
        .unwrap();
    }
    writeln!(
        rules,
        "pass in quick inet6 proto udp from {DHCP_V6_IN} port 547 to any port 546 no state"
    )
    .unwrap();
    rules.push_str("pass out quick inet6 proto icmp6 icmp6-type { 133, 135, 136 }\n");
    rules.push_str("pass in quick inet6 proto icmp6 icmp6-type { 134, 135, 136 } no state\n");
    // Virtual machines and shared connections lease an address from this Mac,
    // before they have one, and ask it for names.
    if !lan.is_empty() {
        rules.push_str("pass in quick inet proto udp from any port 68 to any port 67 no state\n");
    }
    for prefix in lan {
        writeln!(
            rules,
            "pass in quick proto {{ tcp udp }} from {prefix} to any port 53"
        )
        .unwrap();
    }
    rules.push_str("block return out quick proto { tcp udp } to any port 53\n");
    rules.push_str("block drop in quick proto { tcp udp } to any port 53\n");
    rules.push_str("block drop in quick proto { tcp udp } from any port 53\n");
    for prefix in lan {
        writeln!(rules, "pass out quick to {prefix}").unwrap();
        writeln!(rules, "pass in quick from {prefix}").unwrap();
    }
    rules.push_str("block return out quick all\n");
    rules.push_str("block drop in quick all\n");
    rules
}

fn shell_quote(text: &str) -> String {
    format!("'{}'", text.replace('\'', "'\\''"))
}

/// SSH would show the server this Mac's own address, so in strict mode it keeps
/// to the tunnel and the allowed LAN even where the rules after it let root, or
/// everything, out.
fn ssh_rules(lan: &[IpNet], ports: &[u16]) -> String {
    if ports.is_empty() {
        return String::new();
    }
    let ports = ports
        .iter()
        .map(u16::to_string)
        .collect::<Vec<_>>()
        .join(" ");
    let mut rules = String::new();
    for prefix in lan {
        writeln!(
            rules,
            "pass out quick proto tcp to {prefix} port {{ {ports} }}"
        )
        .unwrap();
    }
    writeln!(
        rules,
        "block return out quick proto tcp to any port {{ {ports} }}"
    )
    .unwrap();
    rules
}

fn opened_rules(lan: &[IpNet], ssh: &[u16]) -> String {
    format!(
        "{}pass out all no state label \"{OPENED_LABEL}\"\n",
        ssh_rules(lan, ssh)
    )
}

/// The Core whose edition last set the block, from either edition's boot script.
fn boot_core(plist: &str) -> Option<PathBuf> {
    let (_, rest) = plist.split_once("[ -e ")?;
    let (quoted, _) = rest.split_once(" ] ||")?;
    let path = quoted
        .replace("&apos;", "'")
        .replace("&#39;", "'")
        .replace("&amp;", "&");
    Some(path.strip_prefix('\'')?.strip_suffix('\'')?.into())
}

/// By name, as the script holds the Core inside the app, which can move.
fn other_edition(core: &Path) -> bool {
    core.file_name() != Some(env!("CORE_NAME").as_ref())
}

fn has_rule(rules: &str, want: &[&str]) -> bool {
    rules
        .lines()
        .any(|line| line.split_whitespace().eq(want.iter().copied()))
}

/// Earlier Helpers blocked only this way, and their block still stands after an
/// update until this Helper replaces it.
fn blocks_out(rules: &str) -> bool {
    has_rule(rules, &["block", "return", "out", "quick", "all"])
}

fn blocks(rules: &str) -> bool {
    blocks_out(rules) && has_rule(rules, &["block", "drop", "in", "quick", "all"])
}

/// Whether the main rules reach the block before they let anything out.
fn calls_block(main: &str) -> bool {
    let by_name = format!("anchor \"{ANCHOR}\"");
    main.lines()
        .map(|line| line.trim().trim_end_matches(" all"))
        .take_while(|line| !line.starts_with("pass ") || !line.contains(" quick"))
        .any(|line| line == CALL || line == by_name)
}

fn with_call(main: &str) -> String {
    let (scrub, filter): (Vec<_>, Vec<_>) = main
        .lines()
        .filter(|line| !line.is_empty())
        .partition(|line| line.starts_with("scrub") || line.starts_with("no scrub"));
    scrub
        .into_iter()
        .chain([CALL])
        .chain(filter)
        .fold(String::new(), |rules, line| rules + line + "\n")
}

fn stands(rules: &str, main: &str, enabled: bool) -> bool {
    enabled && blocks(rules) && calls_block(main)
}

/// The block this Helper last set, and how often it had to set it again.
struct Kept {
    rules: String,
    restores: u32,
    last: Option<Instant>,
}

impl Kept {
    fn new(rules: &str) -> Self {
        Self {
            rules: rules.to_owned(),
            restores: 0,
            last: None,
        }
    }

    /// Two programs that put their own rules back at once would never stop.
    fn wait(&self) -> Duration {
        match self.restores.checked_sub(RESTORES) {
            Some(more) => (FIRST_WAIT * 2u32.pow(more.min(4))).min(LONGEST_WAIT),
            None => Duration::ZERO,
        }
    }

    fn may_restore(&mut self, now: Instant) -> bool {
        let wait = self.wait();
        let since = self.last.map(|last| now.duration_since(last));
        if since.is_some_and(|since| since < wait) {
            return false;
        }
        if since.is_some_and(|since| since >= wait + LONGEST_WAIT) {
            self.restores = 0;
        }
        self.restores += 1;
        self.last = Some(now);
        true
    }
}

pub(super) fn render_boot_daemon_plist(
    exe_path: &str,
    boot_rules_path: &str,
    strict_path: &str,
) -> String {
    let exe = shell_quote(exe_path);
    let strict = shell_quote(strict_path);
    let rules = shell_quote(boot_rules_path);
    let token = shell_quote(TOKEN_FILE);
    let script = format!(
        r#"[ -e {exe} ] || [ -e {strict} ] || exit 0
/sbin/pfctl -f /etc/pf.conf || exit 1
/sbin/pfctl -a {ANCHOR} -f {rules} || exit 1
[ ! -f {token} ] || exit 0
out=$(/sbin/pfctl -E 2>&1) || exit 1
token=$(printf '%s\n' "$out" | /usr/bin/sed -n 's/^Token[[:space:]]*:[[:space:]]*\([0-9][0-9]*\)[[:space:]]*$/\1/p')
case "$token" in ''|*[!0-9]*) exit 1 ;; esac
umask 077
set -C
printf '%s\n' "$token" > {token} || {{ /sbin/pfctl -X "$token"; exit 1; }}
"#
    );
    let script = script
        .replace('&', "&amp;")
        .replace('<', "&lt;")
        .replace('>', "&gt;")
        .replace('"', "&quot;")
        .replace('\'', "&apos;");
    format!(
        r#"<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>io.github.link2theworld.myntra.bootguard</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/sh</string>
    <string>-c</string>
    <string>{script}</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
"#
    )
}

pub(super) fn parse_pf_token(output: &str) -> Option<String> {
    output.lines().find_map(|line| {
        let (label, token) = line.split_once(':')?;
        let token = token.trim();
        (label.trim_end() == "Token" && valid_token(token)).then(|| token.to_owned())
    })
}

fn valid_token(token: &str) -> bool {
    !token.is_empty()
        && token.bytes().all(|byte| byte.is_ascii_digit())
        && token.parse::<u64>().is_ok()
}

#[cfg(all(target_os = "macos", concord_edition))]
pub(crate) use platform::core_bypass_gid;
#[cfg(target_os = "macos")]
pub(super) use platform::{
    disable_strict, enable_strict, engage, hold, open_pause, open_strict, release, repair,
    run_left_behind, status, strict_lan, take_allowance, write_allowance,
};
#[cfg(target_os = "macos")]
pub(crate) use platform::{read_root, remove_root, start_watchdog, write_root};

#[cfg(target_os = "macos")]
mod platform {
    use super::*;
    use crate::killswitch::{
        parse_lan_prefixes, random_u32, GuardState, GuardStatus, CORE_GID_BASE, CORE_GID_SPAN,
        GUARD,
    };
    use crate::service::hub::log_message;
    use once_cell::sync::OnceCell;
    use std::ffi::CString;
    use std::fs::{self, File, OpenOptions};
    use std::io::{self, Read, Write};
    use std::os::fd::AsRawFd;
    use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
    use std::process::{Command, Stdio};
    use std::sync::atomic::{AtomicU64, Ordering};
    use std::sync::{Condvar, Mutex, MutexGuard, PoisonError};
    use std::thread;

    const ALLOWANCE: &str = "/Library/Application Support/Myntra/allow-direct";
    const SSH_PORTS: &str = "/Library/Application Support/Myntra/ssh-ports";
    const RUNTIME_DIR: &str = "/private/var/run";
    const DAEMON_GID: u32 = 1;
    const LOOK_INTERVAL: Duration = Duration::from_millis(100);
    const RETRY_INTERVAL: Duration = Duration::from_secs(2);
    static FILE_SEQUENCE: AtomicU64 = AtomicU64::new(0);
    static CORE_BYPASS_GID: OnceCell<u32> = OnceCell::new();
    static KEPT: Mutex<Option<Kept>> = Mutex::new(None);
    static BLOCK_SET: Condvar = Condvar::new();

    /// The group this Helper gives its Core and lets out. The rule asks for root
    /// as well, so an account group with the same number gains nothing.
    pub(crate) fn core_bypass_gid() -> u32 {
        *CORE_BYPASS_GID.get_or_init(|| CORE_GID_BASE + random_u32() % CORE_GID_SPAN)
    }

    fn run_pfctl(input: &str, args: &[&str]) -> io::Result<(String, String)> {
        let mut child = Command::new("/sbin/pfctl")
            .args(args)
            .env("LC_ALL", "C")
            .stdin(if input.is_empty() {
                Stdio::null()
            } else {
                Stdio::piped()
            })
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .spawn()?;
        let write = child
            .stdin
            .take()
            .map(|mut pipe| pipe.write_all(input.as_bytes()));
        let output = child.wait_with_output()?;
        let stderr = String::from_utf8_lossy(&output.stderr).into_owned();
        if !output.status.success() {
            return Err(io::Error::other(format!(
                "pfctl {}: {}: {}",
                args.join(" "),
                output.status,
                stderr.trim()
            )));
        }
        write.transpose()?;
        Ok((String::from_utf8_lossy(&output.stdout).into_owned(), stderr))
    }

    fn pfctl(input: &str, args: &[&str]) -> io::Result<String> {
        run_pfctl(input, args).map(|(stdout, stderr)| format!("{stdout}\n{stderr}"))
    }

    fn trusted_directory_mode(path: &Path, uid: u32, gid: u32, mode: u32) -> bool {
        let system_runtime = path == Path::new(RUNTIME_DIR) && gid == DAEMON_GID;
        uid == 0 && mode & 0o002 == 0 && (mode & 0o020 == 0 || system_runtime)
    }

    fn root_directory(path: &Path) -> io::Result<PathBuf> {
        let resolved = path.canonicalize()?;
        for dir in resolved.ancestors() {
            let meta = fs::symlink_metadata(dir)?;
            if !meta.is_dir() || !trusted_directory_mode(dir, meta.uid(), meta.gid(), meta.mode()) {
                return Err(io::Error::new(
                    io::ErrorKind::PermissionDenied,
                    format!("{} is not a root-only directory", dir.display()),
                ));
            }
        }
        Ok(resolved)
    }

    fn trusted_path(path: &str, create_parent: bool) -> io::Result<PathBuf> {
        let path = Path::new(path);
        let parent = path.parent().unwrap();
        let directory = match root_directory(parent) {
            Err(error) if create_parent && error.kind() == io::ErrorKind::NotFound => {
                let trusted_parent = root_directory(parent.parent().unwrap())?;
                let path = trusted_parent.join(parent.file_name().unwrap());
                match fs::create_dir(&path) {
                    Err(error) if error.kind() == io::ErrorKind::AlreadyExists => {}
                    result => result?,
                }
                root_directory(&path)?
            }
            result => result?,
        };
        if directory != parent
            && !(parent == Path::new("/var/run") && directory == Path::new(RUNTIME_DIR))
        {
            return Err(io::Error::new(
                io::ErrorKind::PermissionDenied,
                "guard directory is not at its installed path",
            ));
        }
        Ok(directory.join(path.file_name().unwrap()))
    }

    pub(crate) fn read_root(path: &str) -> io::Result<Option<String>> {
        let mut file = match trusted_path(path, false).and_then(|path| {
            OpenOptions::new()
                .read(true)
                .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
                .open(path)
        }) {
            Ok(file) => file,
            Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(None),
            Err(error) => return Err(error),
        };
        let meta = file.metadata()?;
        if !meta.is_file() || meta.uid() != 0 || meta.mode() & 0o022 != 0 {
            return Err(io::Error::new(
                io::ErrorKind::PermissionDenied,
                format!("{path} is not a root-owned file"),
            ));
        }
        let mut content = String::new();
        file.read_to_string(&mut content)?;
        Ok(Some(content))
    }

    pub(crate) fn write_root(path: &str, content: impl AsRef<[u8]>, mode: u32) -> io::Result<()> {
        let path = trusted_path(path, true)?;
        let temp = path.with_extension(format!(
            "{}.{}.tmp",
            std::process::id(),
            FILE_SEQUENCE.fetch_add(1, Ordering::Relaxed)
        ));
        let mut file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(mode)
            .open(&temp)?;
        let result = file
            .write_all(content.as_ref())
            .and_then(|_| file.sync_all())
            .and_then(|_| fs::rename(&temp, &path));
        if result.is_err() {
            let _ = fs::remove_file(&temp);
        }
        result?;
        File::open(path.parent().unwrap())?.sync_all()
    }

    pub(crate) fn remove_root(path: &str) -> io::Result<()> {
        match trusted_path(path, false).and_then(fs::remove_file) {
            Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
            result => result,
        }
    }

    fn current_rules() -> io::Result<String> {
        pfctl("", &["-a", ANCHOR, "-s", "rules"])
    }

    fn main_rules() -> io::Result<String> {
        run_pfctl("", &["-s", "rules"]).map(|(rules, _)| rules)
    }

    fn enabled() -> io::Result<bool> {
        let info = pfctl("", &["-s", "info"])?;
        if info.lines().any(|line| line.starts_with("Status: Enabled")) {
            return Ok(true);
        }
        if info
            .lines()
            .any(|line| line.starts_with("Status: Disabled"))
        {
            return Ok(false);
        }
        Err(io::Error::other("pfctl returned no PF status"))
    }

    fn token() -> io::Result<Option<String>> {
        read_root(TOKEN_FILE)?
            .map(|content| {
                let token = content.trim();
                if valid_token(token) {
                    Ok(token.to_owned())
                } else {
                    Err(io::Error::other("invalid Myntra PF token file"))
                }
            })
            .transpose()
    }

    fn enable() -> io::Result<()> {
        if token()?.is_some() && enabled()? {
            return Ok(());
        }
        let token = parse_pf_token(&pfctl("", &["-E"])?)
            .ok_or_else(|| io::Error::other("pfctl -E returned no token"))?;
        if let Err(error) = write_root(TOKEN_FILE, &token, 0o600) {
            let _ = pfctl("", &["-X", &token]);
            return Err(error);
        }
        Ok(())
    }

    fn kept() -> MutexGuard<'static, Option<Kept>> {
        KEPT.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn in_force() -> io::Result<bool> {
        Ok(stands(&current_rules()?, &main_rules()?, enabled()?))
    }

    fn apply(rules: &str) -> io::Result<()> {
        if kept().as_ref().is_some_and(|kept| kept.rules == rules) {
            return if in_force()? {
                load(rules, false)
            } else {
                put_back(rules)
            };
        }
        *kept() = Some(Kept::new(rules));
        BLOCK_SET.notify_all();
        load(rules, false)
    }

    fn put_back(rules: &str) -> io::Result<()> {
        let may = kept()
            .as_mut()
            .is_some_and(|kept| kept.may_restore(Instant::now()));
        if !may {
            return Err(io::Error::other(
                "another program keeps undoing the block in pf",
            ));
        }
        load(rules, true)
    }

    fn load(rules: &str, undone: bool) -> io::Result<()> {
        pfctl(rules, &["-a", ANCHOR, "-f", "-"])?;
        enable()?;
        let main = main_rules()?;
        let called = calls_block(&main);
        if !called {
            call_block(&main)?;
        }
        // Whatever got out meanwhile may hold a state, and pf asks no rule about those.
        if undone || !called {
            pfctl("", &["-F", "states"])?;
        }
        Ok(())
    }

    /// Another program's rules stay, behind the block, so it has nothing to win back.
    fn call_block(main: &str) -> io::Result<()> {
        pfctl(&with_call(main), &["-R", "-f", "-"])
            .or_else(|_| pfctl("", &["-f", "/etc/pf.conf"]))
            .map(drop)
    }

    /// `struct pfioc_rule` in xnu's `net/pfvar.h`, unchanged from macOS 11 to 26.
    #[repr(C)]
    struct RulesRequest {
        action: u32,
        ticket: u32,
        pool_ticket: u32,
        count: u32,
        anchor: [u8; 1024],
        anchor_call: [u8; 1024],
        rule: [u64; 130],
    }

    #[repr(C)]
    struct PfStatus {
        counters: [u64; 47],
        running: u32,
        rest: [u32; 15],
    }

    const fn pf_request<T>(number: u32) -> u32 {
        0xc000_4400 | (std::mem::size_of::<T>() as u32) << 16 | number
    }

    const GET_RULES: u32 = pf_request::<RulesRequest>(6);
    const GET_STATUS: u32 = pf_request::<PfStatus>(21);

    /// The ticket pf gives rules at each load, and how many there are.
    #[derive(Clone, Copy, Eq, PartialEq)]
    struct Serials {
        running: bool,
        main: Option<(u32, u32)>,
        block: Option<(u32, u32)>,
    }

    fn ask_pf<T>(pf: &File, request: u32, message: &mut T) -> io::Result<()> {
        match unsafe { libc::ioctl(pf.as_raw_fd(), request.into(), message as *mut T) } {
            0 => Ok(()),
            _ => Err(io::Error::last_os_error()),
        }
    }

    fn serial(pf: &File, anchor: &str) -> io::Result<Option<(u32, u32)>> {
        let mut message: RulesRequest = unsafe { std::mem::zeroed() };
        message.anchor[..anchor.len()].copy_from_slice(anchor.as_bytes());
        match ask_pf(pf, GET_RULES, &mut message) {
            Ok(()) => Ok(Some((message.ticket, message.count))),
            Err(error) if error.raw_os_error() == Some(libc::EINVAL) => Ok(None),
            Err(error) => Err(error),
        }
    }

    fn serials() -> io::Result<Serials> {
        let pf = File::open("/dev/pf")?;
        let mut status: PfStatus = unsafe { std::mem::zeroed() };
        ask_pf(&pf, GET_STATUS, &mut status)?;
        Ok(Serials {
            running: status.running != 0,
            main: serial(&pf, "")?,
            block: serial(&pf, ANCHOR)?,
        })
    }

    /// pf tells nobody that its rules changed, so while a block should stand this
    /// asks for their serials, and has `pfctl` look only once those move.
    pub(crate) fn start_watchdog(core: PathBuf) {
        if let Err(error) = keep_what_stands(&core) {
            log_message(format!("Helper could not take over the block: {error}"));
        }
        thread::spawn(|| {
            let mut watch = Watch::default();
            loop {
                let mut kept = kept();
                while kept.is_none() {
                    kept = BLOCK_SET.wait(kept).unwrap_or_else(PoisonError::into_inner);
                }
                drop(kept);
                thread::sleep(watch.look());
            }
        });
    }

    /// The boot script, or a Helper before this one, set it.
    fn keep_what_stands(core: &Path) -> io::Result<()> {
        let _guard = GUARD.lock().unwrap_or_else(PoisonError::into_inner);
        if kept().is_none() && blocks_out(&current_rules()?) && owned()? {
            hold(None, core)?;
        }
        Ok(())
    }

    #[derive(Default)]
    struct Watch {
        seen: Option<Serials>,
        failing: bool,
    }

    impl Watch {
        fn look(&mut self) -> Duration {
            let now = serials().ok();
            if now.is_some() && now == self.seen {
                return LOOK_INTERVAL;
            }
            let _guard = GUARD.lock().unwrap_or_else(PoisonError::into_inner);
            match restore_if_undone() {
                Ok(true) => {
                    log_message("Helper put back the block another program undid in pf".into());
                }
                Ok(false) => {
                    self.seen = now;
                    self.failing = false;
                }
                Err(error) => {
                    if !std::mem::replace(&mut self.failing, true) {
                        log_message(format!("Helper could not put back the block: {error}"));
                    }
                    return RETRY_INTERVAL;
                }
            }
            if now.is_some() {
                LOOK_INTERVAL
            } else {
                RETRY_INTERVAL
            }
        }
    }

    fn restore_if_undone() -> io::Result<bool> {
        let Some(rules) = kept().as_ref().map(|kept| kept.rules.clone()) else {
            return Ok(false);
        };
        if !owned()? {
            *kept() = None;
            return Ok(false);
        }
        if in_force()? {
            return Ok(false);
        }
        put_back(&rules)?;
        // An administrator's release runs in a process of its own.
        if read_root(BOOT_DAEMON)?.is_none() && strict_lan()?.is_none() {
            release()?;
        }
        Ok(true)
    }

    /// A release takes the boot script first, and the other edition puts in its own.
    fn owned() -> io::Result<bool> {
        Ok(!foreign()? && (read_root(BOOT_DAEMON)?.is_some() || strict_lan()?.is_some()))
    }

    /// No Core runs yet at boot, so these rules let none out; its run loads its own.
    fn install_boot(core: &Path, lan: &[IpNet]) -> io::Result<()> {
        let core = core
            .to_str()
            .filter(|_| core.is_absolute())
            .filter(|core| !core.chars().any(char::is_control))
            .ok_or_else(|| {
                io::Error::new(
                    io::ErrorKind::InvalidInput,
                    "the boot guard requires an absolute UTF-8 Core path",
                )
            })?;
        write_root(BOOT_RULES, render_pf_rules(None, lan, None, &[]), 0o644)?;
        write_root(
            BOOT_DAEMON,
            render_boot_daemon_plist(core, BOOT_RULES, STRICT),
            0o644,
        )
    }

    fn local_lan(items: Vec<String>) -> io::Result<Vec<IpNet>> {
        parse_lan_prefixes(&items)
            .map_err(|error| io::Error::new(io::ErrorKind::InvalidData, error))
    }

    fn boot_lan() -> io::Result<Vec<IpNet>> {
        local_lan(
            read_root(BOOT_RULES)?
                .unwrap_or_default()
                .lines()
                .filter_map(|line| line.strip_prefix("pass out quick to ").map(str::to_owned))
                .collect(),
        )
    }

    pub(in crate::killswitch) fn strict_lan() -> io::Result<Option<Vec<IpNet>>> {
        read_root(STRICT)?
            .map(|file| local_lan(file.split_whitespace().map(str::to_owned).collect()))
            .transpose()
    }

    /// An opened block has no run to name the ports, so the last run's are kept.
    fn remember_ssh_ports(ports: &[u16]) -> io::Result<()> {
        let content = ports
            .iter()
            .map(|port| format!("{port}\n"))
            .collect::<String>();
        if read_root(SSH_PORTS)?.as_deref() == Some(content.as_str()) {
            return Ok(());
        }
        write_root(SSH_PORTS, content, 0o644)
    }

    fn stored_ssh_ports() -> io::Result<Vec<u16>> {
        Ok(match read_root(SSH_PORTS)? {
            Some(content) => crate::killswitch::guarded_ssh_ports(
                &content
                    .split_whitespace()
                    .filter_map(|port| port.parse().ok())
                    .collect::<Vec<_>>(),
            ),
            None => crate::killswitch::DEFAULT_SSH_PORTS.to_vec(),
        })
    }

    fn write_strict(lan: &[IpNet]) -> io::Result<()> {
        let entries = lan
            .iter()
            .map(|prefix| format!("{prefix}\n"))
            .collect::<String>();
        write_root(STRICT, entries, 0o644)
    }

    pub(in crate::killswitch) fn run_left_behind() -> io::Result<bool> {
        Ok(current_rules()?
            .lines()
            .any(|line| line.starts_with("pass out quick on utun")))
    }

    fn tun_up(name: &str) -> bool {
        valid_tun(name)
            && CString::new(name)
                .is_ok_and(|name| unsafe { libc::if_nametoindex(name.as_ptr()) != 0 })
    }

    fn active_tun(rules: &str) -> Option<&str> {
        rules
            .lines()
            .filter_map(|line| {
                let mut tokens = line.split_whitespace();
                for keyword in ["pass", "out", "quick", "on"] {
                    if tokens.next()? != keyword {
                        return None;
                    }
                }
                tokens.next()
            })
            .find(|name| tun_up(name))
    }

    fn refused() -> io::Error {
        io::Error::new(
            io::ErrorKind::PermissionDenied,
            "the macOS guard is in strict mode",
        )
    }

    pub(in crate::killswitch) fn engage(
        interface: &str,
        lan: Vec<IpNet>,
        strict: bool,
        core: &Path,
        ssh: &[u16],
    ) -> io::Result<GuardStatus> {
        if !tun_up(interface) {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "expected an existing utun interface",
            ));
        }
        let strict_before = strict_lan()?.is_some();
        remember_ssh_ports(ssh)?;
        let guarded: &[u16] = if strict || strict_before { ssh } else { &[] };
        apply(&render_pf_rules(
            Some(interface),
            &lan,
            Some(core_bypass_gid()),
            guarded,
        ))?;
        install_boot(core, &lan)?;
        if strict && !strict_before {
            write_strict(&lan)?;
        }
        status()
    }

    pub(in crate::killswitch) fn hold(
        lan: Option<Vec<IpNet>>,
        core: &Path,
    ) -> io::Result<GuardStatus> {
        let lan = match lan {
            Some(lan) => lan,
            None => boot_lan()?,
        };
        apply(&render_pf_rules(None, &lan, None, &[]))?;
        install_boot(core, &lan)?;
        status()
    }

    pub(in crate::killswitch) fn open_pause() -> io::Result<GuardStatus> {
        if strict_lan()?.is_some() {
            return Err(refused());
        }
        if installed(&current_rules()?)? {
            pfctl("", &["-a", ANCHOR, "-F", "rules"])?;
        }
        *kept() = None;
        status()
    }

    pub(in crate::killswitch) fn open_strict() -> io::Result<GuardStatus> {
        let lan = strict_lan()?.unwrap_or_default();
        pfctl(
            &opened_rules(&lan, &stored_ssh_ports()?),
            &["-a", ANCHOR, "-f", "-"],
        )?;
        *kept() = None;
        status()
    }

    pub(in crate::killswitch) fn disable_strict() -> io::Result<()> {
        remove_root(STRICT)?;
        remove_root(ALLOWANCE)
    }

    pub(in crate::killswitch) fn write_allowance(at: u64) -> io::Result<()> {
        write_root(ALLOWANCE, format!("{at}\n"), 0o644)
    }

    pub(in crate::killswitch) fn take_allowance() -> io::Result<Option<u64>> {
        let at = read_root(ALLOWANCE)?.and_then(|content| content.trim().parse().ok());
        remove_root(ALLOWANCE)?;
        Ok(at)
    }

    pub(in crate::killswitch) fn release() -> io::Result<GuardStatus> {
        if strict_lan()?.is_some() {
            return Err(refused());
        }
        let token = token()?;
        let installed = installed(&current_rules()?)?;
        // The service's watchdog puts back what is flushed while these stand.
        remove_root(BOOT_DAEMON)?;
        remove_root(BOOT_RULES)?;
        if installed {
            pfctl("", &["-a", ANCHOR, "-F", "rules"])?;
        }
        if let Some(token) = token {
            pfctl("", &["-X", &token])?;
            remove_root(TOKEN_FILE)?;
        }
        remove_root(SSH_PORTS)?;
        *kept() = None;
        status()
    }

    fn foreign() -> io::Result<bool> {
        Ok(read_root(BOOT_DAEMON)?
            .as_deref()
            .and_then(boot_core)
            .is_some_and(|core| other_edition(&core) && core.exists()))
    }

    fn installed(rules: &str) -> io::Result<bool> {
        Ok(blocks_out(rules) || token()?.is_some() || read_root(BOOT_DAEMON)?.is_some())
    }

    pub(in crate::killswitch) fn status() -> io::Result<GuardStatus> {
        let rules = current_rules()?;
        let strict = strict_lan()?.is_some();
        let installed = installed(&rules)?;
        let blocking = blocks_out(&rules);
        let paused =
            installed && !blocking && kept().is_none() && (!strict || rules.contains(OPENED_LABEL));
        let state = if !installed && !strict {
            GuardState::Off
        } else if !stands(&rules, &main_rules()?, enabled()?) {
            GuardState::Exposed
        } else if active_tun(&rules).is_some() {
            GuardState::Protected
        } else {
            GuardState::Blocked
        };
        Ok(GuardStatus {
            state,
            strict,
            installed,
            foreign: foreign()?,
            paused,
            lan: boot_lan()?,
            ..GuardStatus::default()
        })
    }

    pub(in crate::killswitch) fn enable_strict(
        lan: Vec<IpNet>,
        core: &Path,
    ) -> io::Result<GuardStatus> {
        if strict_lan()?.is_some() {
            return status();
        }
        let rules = current_rules()?;
        let interface = active_tun(&rules);
        apply(&render_pf_rules(
            interface,
            &lan,
            interface.map(|_| core_bypass_gid()),
            &stored_ssh_ports()?,
        ))?;
        install_boot(core, &lan)?;
        write_strict(&lan)?;
        status()
    }

    pub(in crate::killswitch) fn repair(core: &Path) -> io::Result<GuardStatus> {
        let rules = current_rules()?;
        let strict = strict_lan()?;
        if !installed(&rules)? && strict.is_none() {
            return status();
        }
        let boot_rules_present = read_root(BOOT_RULES)?.is_some();
        let lan = if boot_rules_present {
            boot_lan()?
        } else {
            strict.clone().unwrap_or_default()
        };
        let interface = active_tun(&rules);
        let ssh = match strict {
            Some(_) => stored_ssh_ports()?,
            None => Vec::new(),
        };
        apply(&render_pf_rules(
            interface,
            &lan,
            interface.map(|_| core_bypass_gid()),
            &ssh,
        ))?;
        install_boot(core, &lan)?;
        status()
    }

    /// Taken from `/sbin/pfctl`; the size is part of the number.
    #[cfg(test)]
    #[test]
    fn pf_is_asked_with_the_numbers_pfctl_uses() {
        assert_eq!(GET_RULES, 0xcc20_4406);
        assert_eq!(GET_STATUS, 0xc1b8_4415);
    }

    #[cfg(test)]
    #[test]
    fn only_the_system_runtime_directory_may_be_group_writable() {
        let runtime = Path::new(RUNTIME_DIR);
        let other = Path::new("/Library/LaunchDaemons");
        assert!(trusted_directory_mode(runtime, 0, DAEMON_GID, 0o775));
        assert!(trusted_directory_mode(other, 0, 0, 0o755));
        assert!(!trusted_directory_mode(runtime, 0, DAEMON_GID, 0o777));
        assert!(!trusted_directory_mode(runtime, 0, 20, 0o775));
        assert!(!trusted_directory_mode(runtime, 501, DAEMON_GID, 0o775));
        assert!(!trusted_directory_mode(other, 0, DAEMON_GID, 0o775));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn running_rules_match_the_macos_exceptions_in_order() {
        let rules = render_pf_rules(Some("utun7"), &[], Some(1_950_000_016), &[]);
        assert_eq!(
            rules,
            concat!(
                "pass quick on lo0 all no state\n",
                "pass out quick on utun7 all\n",
                "pass in quick on utun7 all\n",
                "pass out quick proto { tcp udp } user root group 1950000016\n",
                "pass out quick inet proto udp from any port 68 to 255.255.255.255/32 port 67\n",
                "pass out quick inet proto udp from any port 68 to 10.0.0.0/8 port 67\n",
                "pass out quick inet proto udp from any port 68 to 172.16.0.0/12 port 67\n",
                "pass out quick inet proto udp from any port 68 to 192.168.0.0/16 port 67\n",
                "pass in quick inet proto udp from any port 67 to any port 68 no state\n",
                "pass out quick inet6 proto udp from any port 546 to ff02::1:2/128 port 547\n",
                "pass out quick inet6 proto udp from any port 546 to fe80::/10 port 547\n",
                "pass in quick inet6 proto udp from fe80::/10 port 547 to any port 546 no state\n",
                "pass out quick inet6 proto icmp6 icmp6-type { 133, 135, 136 }\n",
                "pass in quick inet6 proto icmp6 icmp6-type { 134, 135, 136 } no state\n",
                "block return out quick proto { tcp udp } to any port 53\n",
                "block drop in quick proto { tcp udp } to any port 53\n",
                "block drop in quick proto { tcp udp } from any port 53\n",
                "block return out quick all\n",
                "block drop in quick all\n",
            )
        );
    }

    #[test]
    fn strict_hold_keeps_only_explicit_lan_exceptions_after_the_dns_block() {
        let lan = [
            "192.168.3.0/24".parse().unwrap(),
            "fd00::1/128".parse().unwrap(),
        ];
        let rules = render_pf_rules(None, &lan, None, &[]);
        assert!(!rules.contains("user root"));
        assert!(!rules.contains("on utun"));
        assert!(rules.ends_with(concat!(
            "pass in quick inet proto udp from any port 68 to any port 67 no state\n",
            "pass in quick proto { tcp udp } from 192.168.3.0/24 to any port 53\n",
            "pass in quick proto { tcp udp } from fd00::1/128 to any port 53\n",
            "block return out quick proto { tcp udp } to any port 53\n",
            "block drop in quick proto { tcp udp } to any port 53\n",
            "block drop in quick proto { tcp udp } from any port 53\n",
            "pass out quick to 192.168.3.0/24\n",
            "pass in quick from 192.168.3.0/24\n",
            "pass out quick to fd00::1/128\n",
            "pass in quick from fd00::1/128\n",
            "block return out quick all\n",
            "block drop in quick all\n",
        )));
    }

    #[test]
    fn boot_rules_let_out_no_core_tun_or_unrequested_lan() {
        let rules = render_pf_rules(None, &[], None, &[]);
        assert!(!rules.contains("user root"));
        assert!(!rules.contains("pass out quick on "));
        assert!(!rules.contains("pass in quick on "));
        assert!(!rules.contains("pass out quick to "));
        assert!(!rules.contains("pass in quick from "));
        assert!(!rules.contains("to any port 67"));
        assert!(!rules.contains("pass in quick proto"));
        assert_eq!(
            render_pf_rules(Some("utun1\npass out quick all"), &[], None, &[]),
            rules
        );
    }

    #[test]
    fn plist_checks_the_executable_and_escapes_both_paths_as_shell_and_xml() {
        let plist = render_boot_daemon_plist(
            "/Apps/Myntra & <\"It's\">.app/Myntra",
            BOOT_RULES,
            "/strict",
        );
        assert!(plist.contains("[ -e &apos;/Apps/Myntra &amp; &lt;&quot;It&apos;\\&apos;&apos;s&quot;&gt;.app/Myntra&apos; ] || [ -e &apos;/strict&apos; ] || exit 0"));
        assert!(plist.contains("/sbin/pfctl -a com.apple/250.MyntraKillSwitch -f &apos;/Library/Application Support/Myntra/boot-guard.conf&apos;"));
        assert!(plist.contains("2&gt;&amp;1"));
        assert!(plist.contains("<key>RunAtLoad</key>\n  <true/>"));
        assert!(!plist.contains("<\"It"));
        let custom = render_boot_daemon_plist("/path/app", "/rules & <custom>", "/strict");
        assert!(custom.contains("-f &apos;/rules &amp; &lt;custom&gt;&apos;"));
    }

    #[test]
    fn the_boot_script_names_the_core_that_set_the_block() {
        let ours = concat!(
            "/Applications/R&D/Myntra.app/Contents/MacOS/",
            env!("CORE_NAME")
        );
        let core = boot_core(&render_boot_daemon_plist(ours, BOOT_RULES, "/strict")).unwrap();
        assert_eq!(core, Path::new(ours));
        assert!(!other_edition(&core));
        assert!(other_edition(Path::new("/Applications/Other.app/other")));
        let standard = "<string>[ -e &#39;/Applications/R&amp;D/Myntra.app/Contents/MacOS/MyntraCore&#39; ] || [ -e &#39;/strict&#39; ] || exit 0&#xA;";
        assert_eq!(
            boot_core(standard),
            Some("/Applications/R&D/Myntra.app/Contents/MacOS/MyntraCore".into())
        );
        assert_eq!(boot_core("<plist/>"), None);
    }

    #[test]
    fn an_opened_strict_block_lets_traffic_out_and_says_so() {
        let opened = opened_rules(&[], &[]);
        assert_eq!(opened, "pass out all no state label \"myntra-opened\"\n");
        assert!(!blocks(&opened));
        assert!(blocks(&render_pf_rules(None, &[], None, &[])));
    }

    /// What a Helper before this one leaves standing across an update.
    #[test]
    fn a_block_from_an_earlier_helper_is_taken_over_rather_than_read_as_paused() {
        let earlier = concat!(
            "pass quick on lo0 all no state\n",
            "pass out quick inet proto udp from any port = 68 to 10.0.0.0/8 port = 67 keep state\n",
            "block return out quick proto udp from any to any port = 53\n",
            "block return out quick all\n",
        );
        assert!(blocks_out(earlier));
        assert!(!blocks(earlier));
        assert!(blocks_out(&render_pf_rules(None, &[], None, &[])));
        assert!(!blocks_out(&opened_rules(&[], &[22])));
    }

    #[test]
    fn strict_ssh_keeps_to_the_tunnel_and_the_lan_before_the_core_is_let_out() {
        let lan = ["192.168.3.0/24".parse().unwrap()];
        let rules = render_pf_rules(Some("utun7"), &lan, Some(1_950_000_016), &[22, 7608]);
        assert!(rules.starts_with(concat!(
            "pass quick on lo0 all no state\n",
            "pass out quick on utun7 all\n",
            "pass in quick on utun7 all\n",
            "pass out quick proto tcp to 192.168.3.0/24 port { 22 7608 }\n",
            "block return out quick proto tcp to any port { 22 7608 }\n",
            "pass out quick proto { tcp udp } user root group 1950000016\n",
        )));
        assert!(
            !render_pf_rules(Some("utun7"), &lan, Some(1_950_000_016), &[]).contains("port { ")
        );
    }

    #[test]
    fn an_opened_strict_block_still_holds_ssh() {
        let lan = ["192.168.3.0/24".parse().unwrap()];
        let opened = opened_rules(&lan, &[22]);
        assert_eq!(
            opened,
            concat!(
                "pass out quick proto tcp to 192.168.3.0/24 port { 22 }\n",
                "block return out quick proto tcp to any port { 22 }\n",
                "pass out all no state label \"myntra-opened\"\n",
            )
        );
        assert!(!blocks(&opened));
        assert!(!blocks(
            "block return out quick proto tcp from any to any port = 22\n"
        ));
        assert!(!blocks("block return out quick all\n"));
        assert!(!blocks("block drop in quick all\n"));
        assert!(!blocks(
            "block return out quick all\nblock return in quick all\n"
        ));
        assert!(blocks(
            "block return out quick all\nblock drop in quick all\n"
        ));
    }

    #[cfg(target_os = "macos")]
    #[test]
    fn pfctl_parses_rendered_rules() {
        use std::io::Write;
        use std::process::{Command, Stdio};

        if unsafe { libc::geteuid() } == 0 {
            return;
        }
        let lan = [
            "192.168.1.0/24".parse().unwrap(),
            "fd00::1/128".parse().unwrap(),
        ];
        for (name, ruleset) in [
            (
                "running",
                render_pf_rules(Some("utun7"), &lan, Some(1_950_000_016), &[22, 7608]),
            ),
            ("boot", render_pf_rules(None, &lan, None, &[])),
            ("opened", opened_rules(&lan, &[22])),
        ] {
            let mut child = Command::new("/sbin/pfctl")
                .args(["-n", "-f", "-"])
                .stdin(Stdio::piped())
                .stdout(Stdio::piped())
                .stderr(Stdio::piped())
                .spawn()
                .unwrap();
            child
                .stdin
                .take()
                .unwrap()
                .write_all(ruleset.as_bytes())
                .unwrap();
            let output = child.wait_with_output().unwrap();
            assert!(
                output.status.success(),
                "{name}: {}",
                String::from_utf8_lossy(&output.stderr)
            );
        }
    }

    const APPLE_MAIN: &str = concat!(
        "scrub-anchor \"com.apple/*\" all fragment reassemble\n",
        "anchor \"com.apple/*\" all\n",
    );

    #[test]
    fn a_block_stands_only_while_pf_runs_it() {
        let ours = render_pf_rules(Some("utun7"), &[], Some(1_950_000_016), &[]);
        assert!(stands(&ours, APPLE_MAIN, true));
        assert!(!stands(&ours, APPLE_MAIN, false));
        assert!(!stands("", APPLE_MAIN, true));
        assert!(!stands(&ours, "pass all flags S/SA keep state\n", true));
    }

    #[test]
    fn the_main_rules_call_the_block_before_they_let_anything_out() {
        assert!(calls_block(APPLE_MAIN));
        assert!(calls_block(&format!("anchor \"{ANCHOR}\" all\n")));
        assert!(calls_block("anchor \"com.apple/*\"\n"));
        assert!(calls_block(&format!(
            "block drop quick from 192.0.2.1 to any\npass all flags S/SA keep state\n{APPLE_MAIN}"
        )));
        for main in [
            "",
            "scrub-anchor \"com.apple/*\" all fragment reassemble\n",
            "pass all flags S/SA keep state\n",
            "anchor \"com.apple/*\" out on en0 all\n",
            "anchor \"their.firewall/*\" all\n",
            "pass out quick all flags S/SA keep state\nanchor \"com.apple/*\" all\n",
            "pass quick all\nanchor \"com.apple/*\" all\n",
        ] {
            assert!(!calls_block(main), "{main}");
        }
    }

    #[test]
    fn the_call_goes_ahead_of_the_rules_another_program_loaded() {
        assert_eq!(with_call(""), "anchor \"com.apple/*\"\n");
        let theirs = concat!(
            "scrub in all fragment reassemble\n",
            "pass out quick all flags S/SA keep state\n",
            "anchor \"com.apple/*\" all\n",
        );
        let merged = with_call(theirs);
        assert_eq!(
            merged,
            concat!(
                "scrub in all fragment reassemble\n",
                "anchor \"com.apple/*\"\n",
                "pass out quick all flags S/SA keep state\n",
                "anchor \"com.apple/*\" all\n",
            )
        );
        assert!(calls_block(&merged));
    }

    #[test]
    fn a_program_that_keeps_undoing_the_block_is_answered_ever_later() {
        let mut now = Instant::now();
        let mut kept = Kept::new("rules");
        for _ in 0..RESTORES {
            assert!(kept.may_restore(now));
        }
        for wait in [5, 10, 20, 40, 60, 60, 60].map(Duration::from_secs) {
            assert!(!kept.may_restore(now + wait - Duration::from_millis(1)));
            now += wait;
            assert!(kept.may_restore(now));
        }
        now += LONGEST_WAIT * 2;
        for _ in 0..RESTORES {
            assert!(kept.may_restore(now));
        }
        assert!(!kept.may_restore(now));
    }

    #[test]
    fn token_requires_a_standalone_unsigned_decimal_value() {
        assert_eq!(
            parse_pf_token("pf enabled\nToken : 18446744073709551615\r\n"),
            Some("18446744073709551615".into())
        );
        assert_eq!(parse_pf_token("Token: 42\n"), Some("42".into()));
        for bad in [
            "",
            "enable token: 42",
            "Token:",
            "Token: -1",
            "Token: 4; exit",
            "Token: 18446744073709551616",
        ] {
            assert_eq!(parse_pf_token(bad), None, "{bad}");
        }
    }
}

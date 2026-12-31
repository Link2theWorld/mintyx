use crate::api::diagnostics::{DomainJoinStatus, RemoteAccessStatus};

const SSH: &str = "22";
const SCREEN_SHARING: &str = "5900";

/// What `netstat -an -p tcp` says about the two ways macOS lets others in:
/// a listening port is open to them, an established one has someone on it.
pub fn remote_access_of(netstat: &str) -> RemoteAccessStatus {
    let mut open = [false; 2];
    let mut is_remote_session = false;
    for line in netstat.lines() {
        let fields: Vec<&str> = line.split_whitespace().collect();
        let [_, _, _, local, foreign, state, ..] = fields[..] else {
            continue;
        };
        let Some((_, port)) = local.rsplit_once('.') else {
            continue;
        };
        let Some(way) = [SSH, SCREEN_SHARING]
            .iter()
            .position(|known| *known == port)
        else {
            continue;
        };
        match state {
            "LISTEN" => open[way] = true,
            "ESTABLISHED" if !is_local(foreign) => is_remote_session = true,
            _ => {}
        }
    }
    RemoteAccessStatus {
        is_remote_session,
        wts_protocol: 0,
        rdp_enabled: None,
        sshd_running: Some(open[0]),
        screen_sharing: Some(open[1]),
        domain_join: DomainJoinStatus::Unknown,
    }
}

fn is_local(address: &str) -> bool {
    address.starts_with("127.") || address.starts_with("::1.")
}

#[cfg(target_os = "macos")]
pub fn read_remote_access() -> Option<RemoteAccessStatus> {
    let output = std::process::Command::new("/usr/sbin/netstat")
        .args(["-an", "-p", "tcp"])
        .output()
        .ok()?;
    output
        .status
        .success()
        .then(|| remote_access_of(&String::from_utf8_lossy(&output.stdout)))
}

#[cfg(test)]
mod tests {
    use super::*;

    const HEADER: &str = "Active Internet connections (including servers)\n\
        Proto Recv-Q Send-Q  Local Address          Foreign Address        (state)\n";

    #[test]
    fn an_open_way_in_is_not_yet_someone_on_it() {
        let status = remote_access_of(&format!(
            "{HEADER}tcp4 0 0 *.22 *.* LISTEN\ntcp4 0 0 192.0.2.5.52011 198.51.100.7.22 ESTABLISHED\n",
        ));
        assert_eq!(status.sshd_running, Some(true));
        assert_eq!(status.screen_sharing, Some(false));
        assert!(!status.is_remote_session);
    }

    #[test]
    fn someone_on_the_shared_screen_is_a_remote_session() {
        let status = remote_access_of(&format!(
            "{HEADER}tcp46 0 0 *.5900 *.* LISTEN\ntcp4 0 0 192.0.2.5.5900 192.0.2.9.61022 ESTABLISHED\n",
        ));
        assert_eq!(status.screen_sharing, Some(true));
        assert!(status.is_remote_session);
    }

    #[test]
    fn a_connection_from_the_mac_itself_is_nobody_else() {
        let status = remote_access_of("tcp4 0 0 127.0.0.1.22 127.0.0.1.50000 ESTABLISHED\n");
        assert!(!status.is_remote_session);
    }
}

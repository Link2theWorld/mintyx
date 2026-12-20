#[cfg(unix)]
use interprocess::local_socket::tokio::{prelude::*, Stream};
#[cfg(unix)]
use interprocess::local_socket::ListenerOptions;
use std::io;
#[cfg(windows)]
use tokio::net::windows::named_pipe::NamedPipeServer;

/// Linux carries an `fchmod` on the unbound socket over to the file `bind`
/// creates; other Unixes reject it and get `restrict_socket` after `bind`.
#[cfg(unix)]
pub fn owner_only(options: ListenerOptions<'_>) -> ListenerOptions<'_> {
    #[cfg(target_os = "linux")]
    {
        use interprocess::os::unix::local_socket::ListenerOptionsExt as _;

        options.mode(0o600)
    }
    #[cfg(not(target_os = "linux"))]
    {
        options
    }
}

#[cfg(unix)]
pub fn restrict_socket(path: &str) -> io::Result<()> {
    use std::os::unix::fs::PermissionsExt;

    std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o600))
}

/// Reports the admitted peer's process ID where the platform knows it.
#[cfg(unix)]
pub fn admit(stream: &Stream) -> io::Result<Option<u32>> {
    let credentials = stream.peer_creds()?;
    let peer_uid = credentials
        .euid()
        .ok_or_else(|| denied("peer user ID is unavailable".into()))?;
    // SAFETY: geteuid() takes no arguments and cannot fail.
    let own_uid = unsafe { libc::geteuid() };
    if !is_permitted_uid(peer_uid, own_uid) {
        return Err(denied(format!(
            "peer uid {peer_uid} is neither {own_uid} nor root"
        )));
    }
    Ok(credentials.pid().and_then(|pid| u32::try_from(pid).ok()))
}

#[cfg(windows)]
pub fn admit(pipe: &NamedPipeServer) -> io::Result<Option<u32>> {
    use std::os::windows::io::AsRawHandle;
    use windows_sys::Win32::System::Pipes::GetNamedPipeClientProcessId;

    let mut pid = 0;
    if unsafe { GetNamedPipeClientProcessId(pipe.as_raw_handle(), &mut pid) } == 0 {
        return Err(io::Error::last_os_error());
    }
    Ok(Some(pid))
}

#[cfg(unix)]
fn denied(reason: String) -> io::Error {
    io::Error::new(io::ErrorKind::PermissionDenied, reason)
}

#[cfg(unix)]
fn is_permitted_uid(peer_uid: libc::uid_t, own_uid: libc::uid_t) -> bool {
    peer_uid == own_uid || peer_uid == 0
}

#[cfg(all(test, unix))]
mod tests {
    use super::is_permitted_uid;

    #[test]
    fn admits_the_socket_owner() {
        assert!(is_permitted_uid(501, 501));
    }

    #[test]
    fn admits_root_because_the_core_runs_privileged_for_tun() {
        assert!(is_permitted_uid(0, 501));
    }

    #[test]
    fn rejects_every_other_user() {
        assert!(!is_permitted_uid(502, 501));
        assert!(!is_permitted_uid(501, 0));
    }
}

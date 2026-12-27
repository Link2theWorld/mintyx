#[cfg(unix)]
use interprocess::local_socket::tokio::{prelude::*, Stream};
#[cfg(unix)]
use interprocess::local_socket::ListenerOptions;
use std::io;
#[cfg(windows)]
use tokio::net::windows::named_pipe::NamedPipeServer;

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

#[cfg(unix)]
pub fn admit(stream: &Stream) -> io::Result<Option<u32>> {
    let credentials = stream.peer_creds()?;
    let peer_uid = credentials
        .euid()
        .ok_or_else(|| denied("peer user ID is unavailable".into()))?;
    let own_uid = unsafe { libc::geteuid() };
    if !is_permitted_uid(peer_uid, own_uid) {
        return Err(denied(format!(
            "peer uid {peer_uid} is neither {own_uid} nor root"
        )));
    }
    let pid = credentials
        .pid()
        .and_then(|pid| u32::try_from(pid).ok())
        .or_else(|| macos_peer_pid(stream));
    Ok(pid)
}

#[cfg(target_os = "macos")]
fn macos_peer_pid(stream: &Stream) -> Option<u32> {
    use std::os::fd::{AsFd, AsRawFd};

    let Stream::UdSocket(uds) = stream;
    let mut pid: libc::pid_t = 0;
    let mut length = std::mem::size_of::<libc::pid_t>() as libc::socklen_t;
    let status = unsafe {
        libc::getsockopt(
            uds.as_fd().as_raw_fd(),
            libc::SOL_LOCAL,
            libc::LOCAL_PEERPID,
            (&mut pid as *mut libc::pid_t).cast(),
            &mut length,
        )
    };
    if status == 0 && pid > 0 {
        u32::try_from(pid).ok()
    } else {
        None
    }
}

#[cfg(all(unix, not(target_os = "macos")))]
fn macos_peer_pid(_stream: &Stream) -> Option<u32> {
    None
}

#[cfg(any(windows, test))]
pub(crate) fn pipe_sddl(user_sid: &str) -> String {
    format!("D:P(A;;GA;;;SY)(A;;GA;;;{user_sid})")
}

#[cfg(windows)]
pub struct PipeSecurityDescriptor(windows_sys::Win32::Security::PSECURITY_DESCRIPTOR);

#[cfg(windows)]
impl PipeSecurityDescriptor {
    pub fn as_ptr(&self) -> windows_sys::Win32::Security::PSECURITY_DESCRIPTOR {
        self.0
    }
}

#[cfg(windows)]
impl Drop for PipeSecurityDescriptor {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe {
                windows_sys::Win32::Foundation::LocalFree(self.0.cast());
            }
        }
    }
}

#[cfg(windows)]
pub fn pipe_security_descriptor() -> io::Result<PipeSecurityDescriptor> {
    use std::ptr::null_mut;
    use windows_sys::Win32::Security::Authorization::{
        ConvertStringSecurityDescriptorToSecurityDescriptorW, SDDL_REVISION_1,
    };
    use windows_sys::Win32::Security::PSECURITY_DESCRIPTOR;

    let sid = current_user_sid()?;
    let sddl: Vec<u16> = pipe_sddl(&sid)
        .encode_utf16()
        .chain(std::iter::once(0))
        .collect();
    let mut descriptor: PSECURITY_DESCRIPTOR = null_mut();
    let ok = unsafe {
        ConvertStringSecurityDescriptorToSecurityDescriptorW(
            sddl.as_ptr(),
            SDDL_REVISION_1,
            &mut descriptor,
            null_mut(),
        )
    };
    if ok == 0 || descriptor.is_null() {
        return Err(io::Error::last_os_error());
    }
    Ok(PipeSecurityDescriptor(descriptor))
}

#[cfg(windows)]
fn current_user_sid() -> io::Result<String> {
    use std::ffi::c_void;
    use std::ptr::null_mut;
    use windows_sys::Win32::Foundation::{CloseHandle, LocalFree, HANDLE};
    use windows_sys::Win32::Security::Authorization::ConvertSidToStringSidW;
    use windows_sys::Win32::Security::{GetTokenInformation, TokenUser, TOKEN_QUERY, TOKEN_USER};
    use windows_sys::Win32::System::Threading::{GetCurrentProcess, OpenProcessToken};

    struct OwnedHandle(HANDLE);
    impl Drop for OwnedHandle {
        fn drop(&mut self) {
            if !self.0.is_null() {
                unsafe {
                    CloseHandle(self.0);
                }
            }
        }
    }

    let mut token: HANDLE = null_mut();
    if unsafe { OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token) } == 0 {
        return Err(io::Error::last_os_error());
    }
    let token = OwnedHandle(token);

    let mut length = 0u32;
    unsafe {
        GetTokenInformation(token.0, TokenUser, null_mut(), 0, &mut length);
    }
    if length == 0 {
        return Err(io::Error::last_os_error());
    }
    let mut buffer = vec![0u64; (length as usize).div_ceil(8)];
    let ok = unsafe {
        GetTokenInformation(
            token.0,
            TokenUser,
            buffer.as_mut_ptr().cast::<c_void>(),
            length,
            &mut length,
        )
    };
    if ok == 0 {
        return Err(io::Error::last_os_error());
    }
    let user = unsafe { &*(buffer.as_ptr().cast::<TOKEN_USER>()) };
    let mut wide: *mut u16 = null_mut();
    if unsafe { ConvertSidToStringSidW(user.User.Sid, &mut wide) } == 0 || wide.is_null() {
        return Err(io::Error::last_os_error());
    }
    let mut units = 0usize;
    while unsafe { *wide.add(units) } != 0 {
        units += 1;
    }
    let sid = String::from_utf16_lossy(unsafe { std::slice::from_raw_parts(wide, units) });
    unsafe {
        LocalFree(wide.cast());
    }
    Ok(sid)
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

#[cfg(test)]
mod tests {
    use super::pipe_sddl;

    #[test]
    fn builds_protected_sddl_for_system_and_owner_only() {
        assert_eq!(
            pipe_sddl("S-1-5-21-1-2-3-1001"),
            "D:P(A;;GA;;;SY)(A;;GA;;;S-1-5-21-1-2-3-1001)"
        );
    }

    #[cfg(unix)]
    #[test]
    fn admits_the_socket_owner() {
        assert!(super::is_permitted_uid(501, 501));
    }

    #[cfg(unix)]
    #[test]
    fn admits_root_because_the_core_runs_privileged_for_tun() {
        assert!(super::is_permitted_uid(0, 501));
    }

    #[cfg(unix)]
    #[test]
    fn rejects_every_other_user() {
        assert!(!super::is_permitted_uid(502, 501));
        assert!(!super::is_permitted_uid(501, 0));
    }

    #[cfg(windows)]
    #[test]
    fn builds_a_valid_pipe_security_descriptor_for_current_user() {
        let descriptor = super::pipe_security_descriptor().unwrap();
        assert!(!descriptor.as_ptr().is_null());
    }
}

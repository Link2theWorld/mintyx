use crate::edition::{APP_EXECUTABLE, WINDOWS_PIPE_NAME};
use crate::service::hub::{
    beside_helper, ensure_core_sha256_configured, log_message, release_managed_core_on_shutdown,
    routes, serve_guard,
};
use crate::service::owner::{same_image_path, same_sid};
use crate::service::updater::SecurityDescriptor;

use std::ffi::c_void;
use std::future::Future;
use std::io::{Error, Result as IoResult};
use std::os::windows::io::AsRawHandle;
use std::path::{Path, PathBuf};
use std::pin::Pin;
use std::ptr::null_mut;
use std::sync::atomic::{AtomicBool, Ordering};
use std::task::{Context, Poll};
use std::time::Duration;
use tokio::net::windows::named_pipe::{NamedPipeServer, PipeMode, ServerOptions};
use tokio_stream::Stream;
use windows_sys::Win32::Foundation::{CloseHandle, LocalFree, HANDLE};
use windows_sys::Win32::Security::Authorization::ConvertSidToStringSidW;
use windows_sys::Win32::Security::{
    GetTokenInformation, TokenUser, SECURITY_ATTRIBUTES, TOKEN_QUERY, TOKEN_USER,
};
use windows_sys::Win32::System::Pipes::GetNamedPipeClientProcessId;
use windows_sys::Win32::System::Threading::{
    OpenProcess, OpenProcessToken, QueryFullProcessImageNameW, PROCESS_NAME_WIN32,
    PROCESS_QUERY_LIMITED_INFORMATION,
};

const ACCEPT_RETRY_DELAY: Duration = Duration::from_secs(1);
const MAX_IMAGE_PATH: usize = 32_768;

static REJECTION_LOGGED: AtomicBool = AtomicBool::new(false);

pub(super) struct Handle(pub(super) HANDLE);

impl Drop for Handle {
    fn drop(&mut self) {
        unsafe {
            CloseHandle(self.0);
        }
    }
}

fn open_process(pid: u32) -> IoResult<Handle> {
    let process = unsafe { OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) };
    if process == 0 {
        return Err(Error::last_os_error());
    }
    Ok(Handle(process))
}

pub fn process_sid(pid: u32) -> IoResult<String> {
    process_account(&open_process(pid)?)
}

fn process_account(process: &Handle) -> IoResult<String> {
    unsafe {
        let mut token: HANDLE = 0;
        if OpenProcessToken(process.0, TOKEN_QUERY, &mut token) == 0 {
            return Err(Error::last_os_error());
        }
        let token = Handle(token);
        token_sid(token.0)
    }
}

pub(super) fn token_sid(token: HANDLE) -> IoResult<String> {
    unsafe {
        let mut length = 0u32;
        GetTokenInformation(token, TokenUser, null_mut(), 0, &mut length);
        if length == 0 {
            return Err(Error::last_os_error());
        }
        let mut buffer = vec![0u64; (length as usize).div_ceil(8)];
        if GetTokenInformation(
            token,
            TokenUser,
            buffer.as_mut_ptr() as *mut c_void,
            length,
            &mut length,
        ) == 0
        {
            return Err(Error::last_os_error());
        }
        let user = &*(buffer.as_ptr() as *const TOKEN_USER);
        sid_to_string(user.User.Sid)
    }
}

fn process_image(process: &Handle) -> IoResult<String> {
    let mut buffer = vec![0u16; MAX_IMAGE_PATH];
    let mut length = buffer.len() as u32;
    let status = unsafe {
        QueryFullProcessImageNameW(
            process.0,
            PROCESS_NAME_WIN32,
            buffer.as_mut_ptr(),
            &mut length,
        )
    };
    if status == 0 {
        return Err(Error::last_os_error());
    }
    String::from_utf16(&buffer[..length as usize]).map_err(Error::other)
}

/// The client's path is compared as reported, never opened: an image on a share
/// would otherwise make SYSTEM authenticate to it.
fn is_app_image(image: &str, app_image: &Path) -> bool {
    let matches = |path: &Path| {
        path.to_str()
            .is_some_and(|path| same_image_path(image, path))
    };
    matches(app_image) || std::fs::canonicalize(app_image).is_ok_and(|resolved| matches(&resolved))
}

pub(super) unsafe fn sid_to_string(sid: *mut c_void) -> IoResult<String> {
    let mut wide: *mut u16 = null_mut();
    if ConvertSidToStringSidW(sid, &mut wide) == 0 {
        return Err(Error::last_os_error());
    }
    let mut length = 0;
    while *wide.add(length) != 0 {
        length += 1;
    }
    let value = String::from_utf16_lossy(std::slice::from_raw_parts(wide, length));
    LocalFree(wide as *mut c_void);
    Ok(value)
}

/// Reading and writing without FILE_CREATE_PIPE_INSTANCE, which GENERIC_WRITE
/// brings along: with it the owner's programs could serve this pipe themselves.
/// The app opens it with these rights by name (`helper_pipe/windows.rs`).
const CLIENT_ACCESS: u32 = 0x0012_019b;

fn owner_entry(owner_sid: &str) -> String {
    format!("(A;;{CLIENT_ACCESS:#x};;;{owner_sid})")
}

fn pipe_sddl(owner_sid: &str) -> String {
    format!("D:P(A;;GA;;;SY)(A;;GA;;;BA){}", owner_entry(owner_sid))
}

fn create_pipe_instance(
    pipe_name: &str,
    owner_sid: &str,
    first_instance: bool,
) -> IoResult<NamedPipeServer> {
    create_pipe(pipe_name, &pipe_sddl(owner_sid), first_instance)
}

fn create_pipe(pipe_name: &str, sddl: &str, first_instance: bool) -> IoResult<NamedPipeServer> {
    let descriptor = SecurityDescriptor::parse(sddl)?;
    let mut attributes = SECURITY_ATTRIBUTES {
        nLength: std::mem::size_of::<SECURITY_ATTRIBUTES>() as u32,
        lpSecurityDescriptor: descriptor.as_ptr(),
        bInheritHandle: 0,
    };
    let mut options = ServerOptions::new();
    options
        .first_pipe_instance(first_instance)
        .reject_remote_clients(true)
        .pipe_mode(PipeMode::Byte);
    unsafe {
        options.create_with_security_attributes_raw(
            pipe_name,
            (&mut attributes as *mut SECURITY_ATTRIBUTES).cast(),
        )
    }
}

fn pipe_client_pid(server: &NamedPipeServer) -> IoResult<u32> {
    let mut pid = 0u32;
    if unsafe { GetNamedPipeClientProcessId(server.as_raw_handle() as HANDLE, &mut pid) } == 0 {
        return Err(Error::last_os_error());
    }
    if pid == 0 {
        return Err(Error::other("pipe client has no process ID"));
    }
    Ok(pid)
}

fn is_owner_pipe(server: &NamedPipeServer, owner_sid: &str, app_image: &Path) -> bool {
    let Ok(pid) = pipe_client_pid(server) else {
        return false;
    };
    let Ok(process) = open_process(pid) else {
        return false;
    };
    matches!(process_account(&process), Ok(sid) if same_sid(&sid, owner_sid))
        && matches!(process_image(&process), Ok(image) if is_app_image(&image, app_image))
}

async fn wait_for_authorized_client(
    mut server: NamedPipeServer,
    pipe_name: String,
    owner_sid: String,
    app_image: PathBuf,
) -> (NamedPipeServer, NamedPipeServer) {
    loop {
        match server.connect().await {
            Ok(()) => {
                let next = match create_pipe_instance(&pipe_name, &owner_sid, false) {
                    Ok(next) => next,
                    Err(error) => {
                        log_message(format!(
                            "Helper could not create the next pipe instance: {error}"
                        ));
                        let _ = server.disconnect();
                        tokio::time::sleep(ACCEPT_RETRY_DELAY).await;
                        continue;
                    }
                };
                if is_owner_pipe(&server, &owner_sid, &app_image) {
                    return (server, next);
                }
                if !REJECTION_LOGGED.swap(true, Ordering::Relaxed) {
                    log_message(
                        "Helper refused a connection from a process other than its owner's app"
                            .to_string(),
                    );
                }
                let _ = server.disconnect();
                drop(server);
                server = next;
            }
            Err(error) => {
                log_message(format!("Helper could not accept a connection: {error}"));
                tokio::time::sleep(ACCEPT_RETRY_DELAY).await;
                match create_pipe_instance(&pipe_name, &owner_sid, false) {
                    Ok(replacement) => {
                        drop(server);
                        server = replacement;
                    }
                    Err(create_error) => {
                        log_message(format!(
                            "Helper could not recreate the pipe instance: {create_error}"
                        ));
                    }
                }
            }
        }
    }
}

struct AuthorizedPipeIncoming {
    pipe_name: String,
    owner_sid: String,
    app_image: PathBuf,
    pending: Pin<Box<dyn Future<Output = (NamedPipeServer, NamedPipeServer)> + Send>>,
}

impl AuthorizedPipeIncoming {
    fn new(
        initial: NamedPipeServer,
        pipe_name: String,
        owner_sid: String,
        app_image: PathBuf,
    ) -> Self {
        let pending = Box::pin(wait_for_authorized_client(
            initial,
            pipe_name.clone(),
            owner_sid.clone(),
            app_image.clone(),
        ));
        Self {
            pipe_name,
            owner_sid,
            app_image,
            pending,
        }
    }
}

impl Stream for AuthorizedPipeIncoming {
    type Item = IoResult<NamedPipeServer>;

    fn poll_next(mut self: Pin<&mut Self>, context: &mut Context<'_>) -> Poll<Option<Self::Item>> {
        match self.pending.as_mut().poll(context) {
            Poll::Ready((connected, next)) => {
                self.pending = Box::pin(wait_for_authorized_client(
                    next,
                    self.pipe_name.clone(),
                    self.owner_sid.clone(),
                    self.app_image.clone(),
                ));
                Poll::Ready(Some(Ok(connected)))
            }
            Poll::Pending => Poll::Pending,
        }
    }
}

pub(super) async fn serve_until<F, S>(
    owner_sid: String,
    shutdown: F,
    on_started: S,
) -> anyhow::Result<()>
where
    F: Future<Output = ()> + Send + 'static,
    S: FnOnce() -> anyhow::Result<()>,
{
    ensure_core_sha256_configured()?;
    let app_image = beside_helper(APP_EXECUTABLE)
        .map_err(|error| anyhow::anyhow!("locate the app beside the helper: {error}"))?;
    let initial = create_pipe_instance(WINDOWS_PIPE_NAME, &owner_sid, true)
        .map_err(|error| anyhow::anyhow!("bind helper pipe {WINDOWS_PIPE_NAME}: {error}"))?;
    serve_guard();
    on_started()?;
    let incoming =
        AuthorizedPipeIncoming::new(initial, WINDOWS_PIPE_NAME.to_string(), owner_sid, app_image);
    warp::serve(routes())
        .serve_incoming_with_graceful_shutdown(incoming, shutdown)
        .await;
    release_managed_core_on_shutdown();

    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::net::windows::named_pipe::ClientOptions;

    #[test]
    fn pipe_sddl_grants_system_admins_and_owner_only() {
        let sddl = pipe_sddl("S-1-5-21-1-2-3-1001");
        assert_eq!(
            sddl,
            "D:P(A;;GA;;;SY)(A;;GA;;;BA)(A;;0x12019b;;;S-1-5-21-1-2-3-1001)"
        );
        assert!(SecurityDescriptor::parse(&sddl).is_ok());
    }

    /// The tests run as an administrator, so the owner's entry stands alone here.
    #[tokio::test]
    async fn the_owner_may_talk_to_the_pipe_but_not_serve_it() {
        use std::os::windows::fs::OpenOptionsExt;

        let owner = process_sid(std::process::id()).unwrap();
        let sddl = format!("D:P{}", owner_entry(&owner));
        let pipe_name = format!(r"\\.\pipe\MyntraHelperOwnerTest_{}", std::process::id());
        let server = create_pipe(&pipe_name, &sddl, true).unwrap();

        let refused = create_pipe(&pipe_name, &sddl, false).unwrap_err();
        assert_eq!(refused.kind(), std::io::ErrorKind::PermissionDenied);
        let _client = std::fs::OpenOptions::new()
            .access_mode(CLIENT_ACCESS)
            .open(&pipe_name)
            .unwrap();
        server.connect().await.unwrap();
    }

    #[test]
    fn reads_the_account_of_a_process() {
        let sid = process_sid(std::process::id()).unwrap();

        assert!(sid.starts_with("S-1-5-"), "{sid}");
        assert!(process_sid(u32::MAX - 3).is_err());
    }

    #[test]
    fn reads_the_image_of_a_process() {
        let image = process_image(&open_process(std::process::id()).unwrap()).unwrap();
        let own_image = std::env::current_exe().unwrap();

        assert!(is_app_image(&image, &own_image), "{image}");
        assert!(
            is_app_image(&image, &std::fs::canonicalize(&own_image).unwrap()),
            "{image}"
        );
    }

    #[tokio::test]
    async fn admits_only_the_owners_app() {
        let owner = process_sid(std::process::id()).unwrap();
        let pipe_name = format!(r"\\.\pipe\MyntraHelperPeerTest_{}", std::process::id());
        let server = create_pipe_instance(&pipe_name, &owner, true).unwrap();
        let _client = ClientOptions::new().open(&pipe_name).unwrap();
        server.connect().await.unwrap();
        let own_image = std::env::current_exe().unwrap();
        let app_image = beside_helper(APP_EXECUTABLE).unwrap();

        assert_eq!(pipe_client_pid(&server).unwrap(), std::process::id());
        assert!(is_owner_pipe(&server, &owner, &own_image));
        assert!(!is_owner_pipe(&server, "S-1-5-21-1-2-3-1001", &own_image));
        assert!(!is_owner_pipe(&server, &owner, &app_image));
    }
}

use std::fs::OpenOptions;
use std::io;
use std::os::windows::fs::OpenOptionsExt;
use std::os::windows::io::{AsRawHandle, IntoRawHandle};
use std::time::Duration;

use tokio::io::AsyncWriteExt;
use tokio::net::windows::named_pipe::NamedPipeClient;
use windows_sys::Win32::Foundation::ERROR_PIPE_BUSY;
use windows_sys::Win32::Storage::FileSystem::{
    FILE_FLAG_OVERLAPPED, FILE_GENERIC_READ, FILE_WRITE_ATTRIBUTES, FILE_WRITE_DATA, FILE_WRITE_EA,
    SECURITY_IDENTIFICATION,
};
use windows_sys::Win32::System::Pipes::GetNamedPipeServerProcessId;

use super::http;
use crate::api::helper_pipe::HelperPipeResponse;
use crate::diagnostics::service_process_id;

const INITIAL_BUSY_BACKOFF_MS: u64 = 5;
const MAX_BUSY_BACKOFF_MS: u64 = 50;
const PIPE_ROOT: &str = r"\\.\pipe\";
/// GENERIC_WRITE also asks to create further instances of the pipe, which the
/// Helper lets no client do (`CLIENT_ACCESS` in its `peer.rs`).
const ACCESS: u32 = FILE_GENERIC_READ | FILE_WRITE_DATA | FILE_WRITE_EA | FILE_WRITE_ATTRIBUTES;

pub async fn request(
    pipe_name: String,
    method: String,
    path: String,
    headers: Vec<(String, String)>,
    body: Option<Vec<u8>>,
    timeout_ms: u64,
) -> Result<HelperPipeResponse, String> {
    if pipe_name.trim().is_empty() {
        return Err("helper pipe name cannot be empty".to_string());
    }
    let encoded = http::encode_request(&method, &path, &headers, body.as_deref())?;
    let is_head = method.eq_ignore_ascii_case("HEAD");
    let timeout = Duration::from_millis(timeout_ms.max(1));

    tokio::time::timeout(timeout, async move {
        let mut pipe = connect_with_retry(&pipe_name).await?;
        ensure_served_by_service(&pipe, &pipe_name)?;
        pipe.write_all(&encoded)
            .await
            .map_err(|error| format!("failed to write helper pipe request: {error}"))?;
        pipe.flush()
            .await
            .map_err(|error| format!("failed to flush helper pipe request: {error}"))?;
        http::read_response(&mut pipe, is_head).await
    })
    .await
    .map_err(|_| format!("helper pipe request timed out after {timeout_ms}ms"))?
}

async fn connect_with_retry(pipe_name: &str) -> Result<NamedPipeClient, String> {
    let mut backoff_ms = INITIAL_BUSY_BACKOFF_MS;
    loop {
        match open(pipe_name) {
            Ok(client) => return Ok(client),
            Err(error) if error.raw_os_error() == Some(ERROR_PIPE_BUSY as i32) => {
                tokio::time::sleep(Duration::from_millis(backoff_ms)).await;
                backoff_ms = (backoff_ms * 2).min(MAX_BUSY_BACKOFF_MS);
            }
            Err(error) => {
                return Err(format!("failed to connect to helper pipe: {error}"));
            }
        }
    }
}

fn open(pipe_name: &str) -> io::Result<NamedPipeClient> {
    let file = OpenOptions::new()
        .access_mode(ACCESS)
        .custom_flags(FILE_FLAG_OVERLAPPED)
        .security_qos_flags(SECURITY_IDENTIFICATION)
        .open(pipe_name)?;
    // SAFETY: the handle is a pipe opened for overlapped I/O, and this owns it.
    unsafe { NamedPipeClient::from_raw_handle(file.into_raw_handle()) }
}

/// Any program can take the name while the Helper is not running, and would be
/// handed what the app asks for. Only an administrator can register the service
/// that has the pipe's name, so its process is the one to talk to.
fn ensure_served_by_service(pipe: &NamedPipeClient, pipe_name: &str) -> Result<(), String> {
    let mut server = 0u32;
    // SAFETY: the handle is open for as long as `pipe` is borrowed.
    if unsafe { GetNamedPipeServerProcessId(pipe.as_raw_handle(), &mut server) } == 0 {
        return Err(format!(
            "failed to read who serves the helper pipe: {}",
            io::Error::last_os_error()
        ));
    }
    let service = pipe_name.strip_prefix(PIPE_ROOT).unwrap_or(pipe_name);
    match service_process_id(service) {
        Some(process) if process != 0 && process == server => Ok(()),
        _ => Err(format!(
            "the helper pipe is served by process {server}, not by the {service} service"
        )),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::net::windows::named_pipe::ServerOptions;

    #[test]
    fn asks_for_no_right_to_serve_the_pipe() {
        assert_eq!(ACCESS, 0x0012_019b);
    }

    #[tokio::test]
    async fn refuses_a_pipe_that_no_service_serves() {
        let pipe_name = format!(r"\\.\pipe\MyntraPipeClientTest_{}", std::process::id());
        let _server = ServerOptions::new()
            .first_pipe_instance(true)
            .create(&pipe_name)
            .unwrap();

        let refused = request(
            pipe_name,
            "GET".into(),
            "/ping".into(),
            Vec::new(),
            None,
            2_000,
        )
        .await
        .unwrap_err();

        assert!(
            refused.contains(&std::process::id().to_string()),
            "{refused}"
        );
    }
}

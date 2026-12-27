#[cfg(any(windows, test))]
pub mod http;
#[cfg(windows)]
mod windows;

use crate::api::helper_pipe::HelperPipeResponse;

pub async fn request(
    pipe_name: String,
    method: String,
    path: String,
    headers: Vec<(String, String)>,
    body: Option<Vec<u8>>,
    timeout_ms: u64,
) -> Result<HelperPipeResponse, String> {
    #[cfg(windows)]
    {
        windows::request(pipe_name, method, path, headers, body, timeout_ms).await
    }
    #[cfg(not(windows))]
    {
        let _ = (pipe_name, method, path, headers, body, timeout_ms);
        Err("Windows named pipe is not supported on this platform".to_string())
    }
}

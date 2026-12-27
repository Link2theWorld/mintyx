#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HelperPipeResponse {
    pub status: u16,
    pub headers: Vec<(String, String)>,
    pub body: Vec<u8>,
}

pub async fn helper_pipe_request(
    pipe_name: String,
    method: String,
    path: String,
    headers: Vec<(String, String)>,
    body: Option<Vec<u8>>,
    timeout_ms: u64,
) -> Result<HelperPipeResponse, String> {
    crate::helper_pipe::request(pipe_name, method, path, headers, body, timeout_ms).await
}

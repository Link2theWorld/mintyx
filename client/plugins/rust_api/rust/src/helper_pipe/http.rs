use crate::api::helper_pipe::HelperPipeResponse;

const MAX_HEADER_BYTES: usize = 64 * 1024;
const MAX_BODY_BYTES: usize = 16 * 1024 * 1024;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ResponseFraming {
    NoBody,
    ContentLength(usize),
    Chunked,
    UntilEof,
}

#[derive(Debug, PartialEq, Eq)]
enum ChunkedDecode {
    Complete(Vec<u8>),
    Incomplete,
}

pub fn encode_request(
    method: &str,
    path: &str,
    headers: &[(String, String)],
    body: Option<&[u8]>,
) -> Result<Vec<u8>, String> {
    if method.is_empty()
        || !method
            .bytes()
            .all(|byte| byte.is_ascii_graphic() && !matches!(byte, b':' | b'(' | b')'))
    {
        return Err("invalid HTTP method".to_string());
    }
    if path.is_empty()
        || (!path.starts_with('/') && path != "*")
        || path
            .bytes()
            .any(|byte| byte.is_ascii_control() || byte.is_ascii_whitespace())
    {
        return Err("invalid HTTP request path".to_string());
    }

    let mut has_host = false;
    let mut validated_headers = Vec::with_capacity(headers.len());
    for (name, value) in headers {
        if name.is_empty()
            || !name
                .bytes()
                .all(|byte| byte.is_ascii_graphic() && byte != b':')
        {
            return Err(format!("invalid HTTP header name: {name}"));
        }
        if value.bytes().any(|byte| matches!(byte, b'\r' | b'\n' | 0)) {
            return Err(format!("invalid HTTP header value for {name}"));
        }
        if name.eq_ignore_ascii_case("connection") || name.eq_ignore_ascii_case("content-length") {
            continue;
        }
        if name.eq_ignore_ascii_case("host") {
            has_host = true;
        }
        validated_headers.push((name.as_str(), value.as_str()));
    }

    let body_len = body.map_or(0, <[u8]>::len);
    let mut out = Vec::with_capacity(128 + body_len);
    out.extend_from_slice(method.as_bytes());
    out.push(b' ');
    out.extend_from_slice(path.as_bytes());
    out.extend_from_slice(b" HTTP/1.1\r\n");
    if !has_host {
        out.extend_from_slice(b"Host: localhost\r\n");
    }
    out.extend_from_slice(b"Connection: close\r\n");
    if let Some(bytes) = body {
        out.extend_from_slice(format!("Content-Length: {}\r\n", bytes.len()).as_bytes());
    }
    for (name, value) in validated_headers {
        out.extend_from_slice(name.as_bytes());
        out.extend_from_slice(b": ");
        out.extend_from_slice(value.as_bytes());
        out.extend_from_slice(b"\r\n");
    }
    out.extend_from_slice(b"\r\n");
    if let Some(bytes) = body {
        out.extend_from_slice(bytes);
    }
    Ok(out)
}

#[cfg(test)]
pub fn parse_response(raw: &[u8]) -> Result<HelperPipeResponse, String> {
    parse_response_for_method(raw, false)
}

#[cfg(test)]
pub fn parse_response_for_method(raw: &[u8], is_head: bool) -> Result<HelperPipeResponse, String> {
    let head_end = find_header_end(raw)
        .ok_or_else(|| "malformed HTTP response: missing header terminator".to_string())?;
    if head_end > MAX_HEADER_BYTES {
        return Err("HTTP response headers exceed limit".to_string());
    }
    let (status, headers) = parse_head(&raw[..head_end])?;
    let framing = response_framing(status, &headers, is_head)?;
    let tail = &raw[head_end + 4..];
    let body = match framing {
        ResponseFraming::NoBody => Vec::new(),
        ResponseFraming::ContentLength(len) => {
            if len > MAX_BODY_BYTES {
                return Err("HTTP response body exceeds limit".to_string());
            }
            if tail.len() < len {
                return Err("truncated HTTP response body".to_string());
            }
            tail[..len].to_vec()
        }
        ResponseFraming::Chunked => match try_decode_chunked(tail)? {
            ChunkedDecode::Complete(decoded) => decoded,
            ChunkedDecode::Incomplete => {
                return Err("truncated chunked HTTP response".to_string());
            }
        },
        ResponseFraming::UntilEof => {
            if tail.len() > MAX_BODY_BYTES {
                return Err("HTTP response body exceeds limit".to_string());
            }
            tail.to_vec()
        }
    };
    Ok(HelperPipeResponse {
        status,
        headers,
        body,
    })
}

#[cfg(not(any(target_os = "android", target_os = "ios")))]
pub async fn read_response<R: tokio::io::AsyncRead + Unpin>(
    reader: &mut R,
    is_head: bool,
) -> Result<HelperPipeResponse, String> {
    use tokio::io::AsyncReadExt;

    let mut buffer = Vec::new();
    let mut chunk = [0u8; 4096];
    let head_end = loop {
        if let Some(pos) = find_header_end(&buffer) {
            break pos;
        }
        if buffer.len() > MAX_HEADER_BYTES {
            return Err("HTTP response headers exceed limit".to_string());
        }
        let read = reader
            .read(&mut chunk)
            .await
            .map_err(|error| format!("failed to read HTTP response headers: {error}"))?;
        if read == 0 {
            return Err("unexpected EOF while reading HTTP response headers".to_string());
        }
        buffer.extend_from_slice(&chunk[..read]);
    };

    if head_end > MAX_HEADER_BYTES {
        return Err("HTTP response headers exceed limit".to_string());
    }
    let (status, headers) = parse_head(&buffer[..head_end])?;
    let framing = response_framing(status, &headers, is_head)?;
    let mut body_buf = buffer.split_off(head_end + 4);

    let body = match framing {
        ResponseFraming::NoBody => Vec::new(),
        ResponseFraming::ContentLength(len) => {
            if len > MAX_BODY_BYTES {
                return Err("HTTP response body exceeds limit".to_string());
            }
            while body_buf.len() < len {
                let read = reader
                    .read(&mut chunk)
                    .await
                    .map_err(|error| format!("failed to read HTTP response body: {error}"))?;
                if read == 0 {
                    return Err("truncated HTTP response body".to_string());
                }
                body_buf.extend_from_slice(&chunk[..read]);
            }
            body_buf.truncate(len);
            body_buf
        }
        ResponseFraming::Chunked => loop {
            match try_decode_chunked(&body_buf)? {
                ChunkedDecode::Complete(decoded) => break decoded,
                ChunkedDecode::Incomplete => {
                    if body_buf.len() > MAX_BODY_BYTES + MAX_HEADER_BYTES {
                        return Err("chunked HTTP response exceeds limit".to_string());
                    }
                    let read = reader.read(&mut chunk).await.map_err(|error| {
                        format!("failed to read chunked HTTP response: {error}")
                    })?;
                    if read == 0 {
                        return Err("truncated chunked HTTP response".to_string());
                    }
                    body_buf.extend_from_slice(&chunk[..read]);
                }
            }
        },
        ResponseFraming::UntilEof => {
            loop {
                if body_buf.len() > MAX_BODY_BYTES {
                    return Err("HTTP response body exceeds limit".to_string());
                }
                let read = reader
                    .read(&mut chunk)
                    .await
                    .map_err(|error| format!("failed to read HTTP response body: {error}"))?;
                if read == 0 {
                    break;
                }
                body_buf.extend_from_slice(&chunk[..read]);
            }
            body_buf
        }
    };

    Ok(HelperPipeResponse {
        status,
        headers,
        body,
    })
}

fn find_header_end(data: &[u8]) -> Option<usize> {
    data.windows(4).position(|window| window == b"\r\n\r\n")
}

fn parse_head(head_bytes: &[u8]) -> Result<(u16, Vec<(String, String)>), String> {
    let head = std::str::from_utf8(head_bytes)
        .map_err(|_| "HTTP response headers are not valid UTF-8".to_string())?;
    let mut lines = head.split("\r\n");
    let status_line = lines
        .next()
        .ok_or_else(|| "empty HTTP status line".to_string())?;
    let status = parse_status_line(status_line)?;

    let mut headers = Vec::new();
    for line in lines {
        let Some((name, value)) = line.split_once(':') else {
            return Err(format!("malformed HTTP header line: {line}"));
        };
        let name = name.trim();
        if name.is_empty() {
            return Err("empty HTTP header name".to_string());
        }
        headers.push((name.to_string(), value.trim().to_string()));
    }
    Ok((status, headers))
}

fn parse_status_line(line: &str) -> Result<u16, String> {
    let mut parts = line.splitn(3, ' ');
    let version = parts.next().unwrap_or_default();
    let code = parts.next().unwrap_or_default();
    if !matches!(version, "HTTP/1.1" | "HTTP/1.0") {
        return Err(format!("unsupported HTTP version: {version}"));
    }
    if code.len() != 3 || !code.bytes().all(|byte| byte.is_ascii_digit()) {
        return Err(format!("invalid HTTP status code: {code}"));
    }
    let status: u16 = code
        .parse()
        .map_err(|_| format!("invalid HTTP status code: {code}"))?;
    if !(100..=599).contains(&status) {
        return Err(format!("HTTP status out of range: {status}"));
    }
    Ok(status)
}

fn response_framing(
    status: u16,
    headers: &[(String, String)],
    is_head: bool,
) -> Result<ResponseFraming, String> {
    if is_head || (100..200).contains(&status) || matches!(status, 204 | 304) {
        return Ok(ResponseFraming::NoBody);
    }
    let is_chunked = headers.iter().any(|(name, value)| {
        name.eq_ignore_ascii_case("transfer-encoding")
            && value
                .split(',')
                .any(|token| token.trim().eq_ignore_ascii_case("chunked"))
    });
    if is_chunked {
        return Ok(ResponseFraming::Chunked);
    }
    let mut content_length: Option<usize> = None;
    for (name, value) in headers {
        if name.eq_ignore_ascii_case("content-length") {
            let parsed = value
                .trim()
                .parse::<usize>()
                .map_err(|_| format!("invalid Content-Length header: {value}"))?;
            if let Some(existing) = content_length {
                if existing != parsed {
                    return Err("conflicting Content-Length headers".to_string());
                }
            } else {
                content_length = Some(parsed);
            }
        }
    }
    Ok(match content_length {
        Some(len) => ResponseFraming::ContentLength(len),
        None => ResponseFraming::UntilEof,
    })
}

fn try_decode_chunked(data: &[u8]) -> Result<ChunkedDecode, String> {
    let mut cursor = 0usize;
    let mut decoded = Vec::new();
    loop {
        let Some(rel_end) = data[cursor..].windows(2).position(|w| w == b"\r\n") else {
            return Ok(ChunkedDecode::Incomplete);
        };
        let size_line = std::str::from_utf8(&data[cursor..cursor + rel_end])
            .map_err(|_| "invalid UTF-8 in chunk size line".to_string())?;
        let size_hex = size_line.split(';').next().unwrap_or_default().trim();
        if size_hex.is_empty() {
            return Err("empty chunk size".to_string());
        }
        let chunk_size = usize::from_str_radix(size_hex, 16)
            .map_err(|_| format!("invalid chunk size: {size_hex}"))?;
        cursor += rel_end + 2;

        if chunk_size == 0 {
            if data[cursor..].starts_with(b"\r\n") {
                return Ok(ChunkedDecode::Complete(decoded));
            }
            if let Some(trailer_end) = find_header_end(&data[cursor..]) {
                let _ = trailer_end;
                return Ok(ChunkedDecode::Complete(decoded));
            }
            return Ok(ChunkedDecode::Incomplete);
        }

        if decoded.len().saturating_add(chunk_size) > MAX_BODY_BYTES {
            return Err("chunked HTTP response body exceeds limit".to_string());
        }
        let needed = cursor.saturating_add(chunk_size).saturating_add(2);
        if data.len() < needed {
            return Ok(ChunkedDecode::Incomplete);
        }
        decoded.extend_from_slice(&data[cursor..cursor + chunk_size]);
        if &data[cursor + chunk_size..cursor + chunk_size + 2] != b"\r\n" {
            return Err("missing CRLF after chunk payload".to_string());
        }
        cursor += chunk_size + 2;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encodes_get_request_with_default_host_and_close() {
        let encoded = encode_request("GET", "/ping", &[], None).unwrap();
        assert_eq!(
            String::from_utf8(encoded).unwrap(),
            "GET /ping HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"
        );
    }

    #[test]
    fn encodes_post_request_with_body_and_overrides_framing_headers() {
        let headers = vec![
            ("Host".to_string(), "myntra.local".to_string()),
            ("Connection".to_string(), "keep-alive".to_string()),
            ("Content-Length".to_string(), "999".to_string()),
            ("Content-Type".to_string(), "application/json".to_string()),
        ];
        let encoded = encode_request("POST", "/start", &headers, Some(b"{\"ok\":true}")).unwrap();
        let text = String::from_utf8(encoded).unwrap();
        assert!(text.starts_with("POST /start HTTP/1.1\r\n"));
        assert!(text.contains("Connection: close\r\n"));
        assert!(!text.contains("keep-alive"));
        assert!(text.contains("Content-Length: 11\r\n"));
        assert!(!text.contains("Content-Length: 999"));
        assert!(text.contains("Host: myntra.local\r\n"));
        assert!(!text.contains("Host: localhost\r\n"));
        assert!(text.contains("Content-Type: application/json\r\n"));
        assert!(text.ends_with("\r\n\r\n{\"ok\":true}"));
    }

    #[test]
    fn rejects_crlf_injection_in_request_fields() {
        assert!(encode_request("GET\r\n", "/ping", &[], None).is_err());
        assert!(encode_request("GET", "/ping\r\nEvil: 1", &[], None).is_err());
        assert!(encode_request(
            "GET",
            "/ping",
            &[("X-Test".to_string(), "a\r\nB: c".to_string())],
            None
        )
        .is_err());
        assert!(encode_request(
            "GET",
            "/ping",
            &[("Bad:Name".to_string(), "v".to_string())],
            None
        )
        .is_err());
    }

    #[test]
    fn parses_content_length_response_with_headers() {
        let raw = b"HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 14\r\n\r\n{\"ready\":true}";
        let response = parse_response(raw).unwrap();
        assert_eq!(response.status, 200);
        assert_eq!(
            response.headers,
            vec![
                ("Content-Type".to_string(), "application/json".to_string()),
                ("Content-Length".to_string(), "14".to_string()),
            ]
        );
        assert_eq!(response.body, b"{\"ready\":true}");
    }

    #[test]
    fn parses_chunked_response_with_extensions_and_trailers() {
        let raw = concat!(
            "HTTP/1.1 200 OK\r\n",
            "Transfer-Encoding: chunked\r\n",
            "\r\n",
            "5;ext=1\r\nhello\r\n",
            "6\r\n world\r\n",
            "0\r\n",
            "X-Checksum: abc\r\n",
            "\r\n"
        );
        let response = parse_response(raw.as_bytes()).unwrap();
        assert_eq!(response.status, 200);
        assert_eq!(response.body, b"hello world");
    }

    #[test]
    fn parses_eof_framed_and_no_body_responses() {
        let eof = b"HTTP/1.0 200\r\nX-Mode: plain\r\n\r\nbody-until-eof";
        let response = parse_response(eof).unwrap();
        assert_eq!(response.status, 200);
        assert_eq!(response.body, b"body-until-eof");

        let no_content = b"HTTP/1.1 204 No Content\r\nContent-Length: 99\r\n\r\n";
        let response = parse_response(no_content).unwrap();
        assert_eq!(response.status, 204);
        assert!(response.body.is_empty());

        let head = b"HTTP/1.1 200 OK\r\nContent-Length: 42\r\n\r\n";
        let response = parse_response_for_method(head, true).unwrap();
        assert_eq!(response.status, 200);
        assert!(response.body.is_empty());
    }

    #[test]
    fn rejects_malformed_and_truncated_responses() {
        assert!(parse_response(b"not http at all").is_err());
        assert!(parse_response(b"HTTP/2 200 OK\r\n\r\n").is_err());
        assert!(parse_response(b"HTTP/1.1 999 Odd\r\n\r\n").is_err());
        assert!(parse_response(b"HTTP/1.1 200 OK\r\nBrokenHeader\r\n\r\n").is_err());
        assert!(parse_response(b"HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nshort").is_err());
        assert!(parse_response(
            b"HTTP/1.1 200 OK\r\nContent-Length: 5\r\nContent-Length: 6\r\n\r\n123456"
        )
        .is_err());
        assert!(
            parse_response(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nabc")
                .is_err()
        );
        assert!(parse_response(
            b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nZZ\r\nab\r\n"
        )
        .is_err());
    }

    #[cfg(not(any(target_os = "android", target_os = "ios")))]
    #[test]
    fn async_read_response_handles_fragmented_content_length_and_chunked_streams() {
        use tokio::io::AsyncWriteExt;

        let runtime = tokio::runtime::Builder::new_current_thread()
            .enable_all()
            .build()
            .unwrap();
        runtime.block_on(async {
            let (mut writer, mut reader) = tokio::io::duplex(64);
            let task = tokio::spawn(async move {
                writer
                    .write_all(b"HTTP/1.1 201 Created\r\nContent-Le")
                    .await
                    .unwrap();
                writer.write_all(b"ngth: 4\r\n\r\npo").await.unwrap();
                writer.write_all(b"ng").await.unwrap();
            });
            let response = read_response(&mut reader, false).await.unwrap();
            task.await.unwrap();
            assert_eq!(response.status, 201);
            assert_eq!(response.body, b"pong");

            let (mut writer, mut reader) = tokio::io::duplex(64);
            let task = tokio::spawn(async move {
                writer
                    .write_all(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n")
                    .await
                    .unwrap();
                writer.write_all(b"3\r\nabc\r\n").await.unwrap();
                writer.write_all(b"0\r\n\r\n").await.unwrap();
            });
            let response = read_response(&mut reader, false).await.unwrap();
            task.await.unwrap();
            assert_eq!(response.status, 200);
            assert_eq!(response.body, b"abc");
        });
    }
}

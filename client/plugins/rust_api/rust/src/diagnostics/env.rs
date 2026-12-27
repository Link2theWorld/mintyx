use crate::api::diagnostics::{EnvFlag, EnvFlagCategory, EnvScope};

const PROXY_ENV_VARS: &[&str] = &[
    "HTTP_PROXY",
    "HTTPS_PROXY",
    "ALL_PROXY",
    "NO_PROXY",
    "FTP_PROXY",
];

const TLS_OVERRIDE_ENV_VARS: &[&str] = &[
    "NODE_TLS_REJECT_UNAUTHORIZED",
    "NODE_EXTRA_CA_CERTS",
    "SSL_CERT_FILE",
    "REQUESTS_CA_BUNDLE",
];

const AI_RELAY_ENV_VARS: &[&str] = &["ANTHROPIC_BASE_URL", "ANTHROPIC_API_URL"];

const NODE_ELECTRON_ENV_VARS: &[&str] =
    &["NODE_OPTIONS", "ELECTRON_RUN_AS_NODE", "ELECTRON_NO_ASAR"];

const MAX_PREVIEW_CHARS: usize = 64;

pub fn classify_env_var(name: &str) -> Option<EnvFlagCategory> {
    let trimmed = name.trim();
    if PROXY_ENV_VARS
        .iter()
        .any(|var| var.eq_ignore_ascii_case(trimmed))
    {
        return Some(EnvFlagCategory::Proxy);
    }
    if TLS_OVERRIDE_ENV_VARS
        .iter()
        .any(|var| var.eq_ignore_ascii_case(trimmed))
    {
        return Some(EnvFlagCategory::TlsOverride);
    }
    if AI_RELAY_ENV_VARS
        .iter()
        .any(|var| var.eq_ignore_ascii_case(trimmed))
    {
        return Some(EnvFlagCategory::AiRelay);
    }
    if NODE_ELECTRON_ENV_VARS
        .iter()
        .any(|var| var.eq_ignore_ascii_case(trimmed))
    {
        return Some(EnvFlagCategory::NodeElectron);
    }
    None
}

#[cfg(any(windows, test))]
pub fn is_removable_user_env_var(name: &str) -> bool {
    let trimmed = name.trim();
    PROXY_ENV_VARS
        .iter()
        .any(|var| var.eq_ignore_ascii_case(trimmed))
}

pub fn collect_env_flags<I, K, V>(scope: EnvScope, pairs: I) -> Vec<EnvFlag>
where
    I: IntoIterator<Item = (K, V)>,
    K: AsRef<str>,
    V: AsRef<str>,
{
    let mut flags = Vec::new();
    for (key, value) in pairs {
        let name = key.as_ref().trim();
        let val = value.as_ref().trim();
        if val.is_empty() {
            continue;
        }
        let Some(category) = classify_env_var(name) else {
            continue;
        };
        flags.push(EnvFlag {
            name: name.to_string(),
            scope,
            category,
            redacted_preview: redact_env_preview(name, category, val),
        });
    }
    flags.sort_by(|left, right| {
        left.name
            .to_ascii_uppercase()
            .cmp(&right.name.to_ascii_uppercase())
            .then_with(|| left.name.cmp(&right.name))
    });
    flags
}

pub fn collect_process_env_flags() -> Vec<EnvFlag> {
    collect_env_flags(EnvScope::Process, std::env::vars())
}

pub fn redact_env_preview(name: &str, category: EnvFlagCategory, value: &str) -> String {
    let trimmed = value.trim();
    if trimmed.is_empty() {
        return String::new();
    }
    match category {
        EnvFlagCategory::Proxy | EnvFlagCategory::AiRelay => {
            if let Some(sanitized) = sanitize_url_preview(trimmed) {
                truncate_preview(&sanitized)
            } else {
                truncate_preview(&redact_inline_credentials(trimmed))
            }
        }
        EnvFlagCategory::TlsOverride => {
            if name.eq_ignore_ascii_case("NODE_TLS_REJECT_UNAUTHORIZED") {
                truncate_preview(trimmed)
            } else {
                let file_name = trimmed
                    .rsplit(['\\', '/'])
                    .find(|segment| !segment.is_empty())
                    .unwrap_or(trimmed);
                truncate_preview(file_name)
            }
        }
        EnvFlagCategory::NodeElectron => truncate_preview(&redact_inline_credentials(trimmed)),
    }
}

fn sanitize_url_preview(value: &str) -> Option<String> {
    let (scheme, rest) = value.split_once("://")?;
    if !scheme
        .bytes()
        .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'+' | b'-' | b'.'))
    {
        return None;
    }
    let authority_end = rest.find(['/', '?', '#']).unwrap_or(rest.len());
    let authority = &rest[..authority_end];
    let host_part = match authority.rsplit_once('@') {
        Some((_, host)) => format!("***@{host}"),
        None => authority.to_string(),
    };
    Some(format!("{scheme}://{host_part}"))
}

fn redact_inline_credentials(value: &str) -> String {
    value
        .split_whitespace()
        .map(|token| {
            let lower = token.to_ascii_lowercase();
            if lower.contains("token=")
                || lower.contains("key=")
                || lower.contains("secret=")
                || lower.contains("password=")
                || lower.contains("auth=")
            {
                if let Some((prefix, _)) = token.split_once('=') {
                    return format!("{prefix}=***");
                }
            }
            if let Some(sanitized) = sanitize_url_preview(token) {
                return sanitized;
            }
            token.to_string()
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn truncate_preview(value: &str) -> String {
    let mut chars = value.chars();
    let preview: String = chars.by_ref().take(MAX_PREVIEW_CHARS).collect();
    if chars.next().is_some() {
        format!("{preview}...")
    } else {
        preview
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn ignores_secret_api_keys_and_tokens() {
        let flags = collect_env_flags(
            EnvScope::Process,
            [
                ("ANTHROPIC_API_KEY", "sk-ant-secret-value"),
                ("ANTHROPIC_AUTH_TOKEN", "secret-token"),
                ("OPENAI_API_KEY", "sk-openai"),
                ("HTTP_PROXY", "http://alice:hunter2@127.0.0.1:7890/path?k=v"),
                ("ANTHROPIC_BASE_URL", "https://relay.example.com/v1?key=abc"),
                ("NODE_TLS_REJECT_UNAUTHORIZED", "0"),
                ("SSL_CERT_FILE", r"C:\Users\alice\corp-root.pem"),
                (
                    "NODE_OPTIONS",
                    "--inspect=9229 --env-file=foo token=supersecret",
                ),
            ],
        );

        let names: Vec<&str> = flags.iter().map(|flag| flag.name.as_str()).collect();
        assert_eq!(
            names,
            vec![
                "ANTHROPIC_BASE_URL",
                "HTTP_PROXY",
                "NODE_OPTIONS",
                "NODE_TLS_REJECT_UNAUTHORIZED",
                "SSL_CERT_FILE",
            ]
        );
        assert_eq!(flags[0].redacted_preview, "https://relay.example.com");
        assert_eq!(flags[1].redacted_preview, "http://***@127.0.0.1:7890");
        assert!(!flags[1].redacted_preview.contains("hunter2"));
        assert_eq!(
            flags[2].redacted_preview,
            "--inspect=9229 --env-file=foo token=***"
        );
        assert_eq!(flags[3].redacted_preview, "0");
        assert_eq!(flags[4].redacted_preview, "corp-root.pem");
    }

    #[test]
    fn allowlists_only_proxy_vars_for_user_removal() {
        assert!(is_removable_user_env_var("HTTP_PROXY"));
        assert!(is_removable_user_env_var("https_proxy"));
        assert!(is_removable_user_env_var("ALL_PROXY"));
        assert!(is_removable_user_env_var("no_proxy"));
        assert!(is_removable_user_env_var("FTP_PROXY"));
        assert!(!is_removable_user_env_var("PATH"));
        assert!(!is_removable_user_env_var("ANTHROPIC_BASE_URL"));
        assert!(!is_removable_user_env_var("NODE_OPTIONS"));
    }
}

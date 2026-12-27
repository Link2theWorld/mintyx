use std::path::PathBuf;

use crate::api::diagnostics::HostOverride;

const MONITORED_DOMAINS: &[&str] = &[
    "anthropic.com",
    "claude.ai",
    "claude.com",
    "claudeusercontent.com",
    "cloudflare.com",
    "challenges.cloudflare.com",
    "sentry.io",
    "datadoghq.com",
    "datadoghq.eu",
    "browser-intake-datadoghq.com",
    "statsig.com",
    "statsigapi.net",
    "featureassets.org",
    "featuregates.org",
    "prodregistryv2.org",
    "beyondwickedmapping.org",
    "stripe.com",
    "stripe.network",
    "fpcdn.io",
    "fpjs.io",
    "fptls.com",
    "withpersona.com",
];

pub fn hosts_file_path() -> PathBuf {
    #[cfg(windows)]
    {
        let root = std::env::var_os("SystemRoot")
            .filter(|value| !value.is_empty())
            .map(PathBuf::from)
            .unwrap_or_else(|| PathBuf::from(r"C:\Windows"));
        root.join("System32")
            .join("drivers")
            .join("etc")
            .join("hosts")
    }
    #[cfg(not(windows))]
    {
        PathBuf::from("/etc/hosts")
    }
}

pub fn read_system_hosts_overrides() -> Vec<HostOverride> {
    let Ok(bytes) = std::fs::read(hosts_file_path()) else {
        return Vec::new();
    };
    parse_hosts(&String::from_utf8_lossy(&bytes))
}

pub fn parse_hosts(content: &str) -> Vec<HostOverride> {
    let mut overrides = Vec::new();
    for (index, raw_line) in content.lines().enumerate() {
        let stripped = raw_line.split('#').next().unwrap_or_default().trim();
        if stripped.is_empty() {
            continue;
        }
        let mut tokens = stripped.split_whitespace();
        let Some(ip) = tokens.next() else {
            continue;
        };
        let line_number = u32::try_from(index + 1).unwrap_or(u32::MAX);
        for host in tokens {
            let normalized = host.trim_end_matches('.').to_ascii_lowercase();
            if is_monitored_domain(&normalized) {
                overrides.push(HostOverride {
                    domain: normalized,
                    ip: ip.to_string(),
                    line: line_number,
                });
            }
        }
    }
    overrides
}

pub fn is_monitored_domain(host: &str) -> bool {
    if host.is_empty() {
        return false;
    }
    MONITORED_DOMAINS.iter().any(|domain| {
        host == *domain
            || (host.len() > domain.len()
                && host.ends_with(domain)
                && host.as_bytes()[host.len() - domain.len() - 1] == b'.')
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_exact_and_subdomain_overrides_and_ignores_comments() {
        let content = concat!(
            "# 127.0.0.1 api.anthropic.com\n",
            "127.0.0.1 localhost\n",
            "0.0.0.0 api.anthropic.com claude.ai. # inline comment\n",
            "::1 o12345.ingest.sentry.io browser-intake-datadoghq.com\n",
            "127.0.0.1 statsigapi.net js.stripe.com fpcdn.io withpersona.com\n",
            "127.0.0.1 challenges.cloudflare.com\n",
            "127.0.0.1 evil-anthropic.com notclaude.ai\n",
        );

        let result = parse_hosts(content);
        let domains: Vec<(&str, &str, u32)> = result
            .iter()
            .map(|item| (item.domain.as_str(), item.ip.as_str(), item.line))
            .collect();

        assert_eq!(
            domains,
            vec![
                ("api.anthropic.com", "0.0.0.0", 3),
                ("claude.ai", "0.0.0.0", 3),
                ("o12345.ingest.sentry.io", "::1", 4),
                ("browser-intake-datadoghq.com", "::1", 4),
                ("statsigapi.net", "127.0.0.1", 5),
                ("js.stripe.com", "127.0.0.1", 5),
                ("fpcdn.io", "127.0.0.1", 5),
                ("withpersona.com", "127.0.0.1", 5),
                ("challenges.cloudflare.com", "127.0.0.1", 6),
            ]
        );
    }

    #[test]
    fn does_not_match_suffix_lookalikes() {
        assert!(!is_monitored_domain("myanthropic.com"));
        assert!(!is_monitored_domain("fakefpjs.io"));
        assert!(!is_monitored_domain("example.com"));
        assert!(is_monitored_domain("sub.fptls.com"));
    }
}

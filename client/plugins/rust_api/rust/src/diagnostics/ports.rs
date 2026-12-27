use crate::api::diagnostics::{ListeningPort, ListeningPortCategory};

const PROXY_PORTS: &[u16] = &[
    1080, 1081, 2080, 2081, 3128, 6152, 6153, 7890, 7891, 7892, 7893, 7897, 8118, 8888, 8889, 9090,
    9097, 10808, 10809, 10810, 15732, 20170, 20171, 20172, 47890,
];

const DEBUG_PORTS: &[u16] = &[4444, 9222, 9229, 9515];
const REMOTE_ACCESS_PORTS: &[u16] = &[22, 3389, 5900];

const PROXY_PROCESS_MARKERS: &[&str] = &[
    "clash",
    "mihomo",
    "v2ray",
    "xray",
    "sing-box",
    "singbox",
    "hiddify",
    "nekoray",
    "nekobox",
    "fiddler",
    "charles",
    "proxyman",
    "mitmproxy",
    "mitmdump",
    "mitmweb",
    "cli-proxy-api",
    "cliproxyapi",
    "new-api",
    "one-api",
    "claude-code-router",
    "privoxy",
    "shadowsocks",
    "sslocal",
    "trojan",
    "naive",
    "surge",
    "flclashcore",
    "myntracore",
    "concord",
];

pub fn classify_listening_port(
    port: u16,
    process_name: Option<&str>,
    custom_rdp_port: Option<u16>,
) -> Option<ListeningPortCategory> {
    if DEBUG_PORTS.contains(&port) {
        return Some(ListeningPortCategory::DebugAutomation);
    }
    if REMOTE_ACCESS_PORTS.contains(&port) || custom_rdp_port == Some(port) {
        return Some(ListeningPortCategory::RemoteAccess);
    }
    if PROXY_PORTS.contains(&port) {
        return Some(ListeningPortCategory::ProxyTunnel);
    }
    if process_name.is_some_and(is_proxy_or_relay_process) {
        return Some(ListeningPortCategory::ProxyTunnel);
    }
    None
}

pub fn is_proxy_or_relay_process(process_name: &str) -> bool {
    let base = process_name
        .rsplit(['\\', '/'])
        .next()
        .unwrap_or(process_name)
        .to_ascii_lowercase();
    let stem = base.strip_suffix(".exe").unwrap_or(&base);
    PROXY_PROCESS_MARKERS
        .iter()
        .any(|marker| stem == *marker || stem.contains(marker))
}

pub fn normalize_listening_ports(mut ports: Vec<ListeningPort>) -> Vec<ListeningPort> {
    ports.sort_by(|left, right| {
        left.port
            .cmp(&right.port)
            .then_with(|| left.address.cmp(&right.address))
            .then_with(|| left.pid.cmp(&right.pid))
    });
    ports.dedup_by(|left, right| {
        left.port == right.port && left.address == right.address && left.pid == right.pid
    });
    ports
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn classifies_proxy_debug_remote_and_custom_rdp_ports() {
        assert_eq!(
            classify_listening_port(7890, Some("mihomo.exe"), None),
            Some(ListeningPortCategory::ProxyTunnel)
        );
        assert_eq!(
            classify_listening_port(10808, None, None),
            Some(ListeningPortCategory::ProxyTunnel)
        );
        assert_eq!(
            classify_listening_port(9222, Some("chrome.exe"), None),
            Some(ListeningPortCategory::DebugAutomation)
        );
        assert_eq!(
            classify_listening_port(3389, Some("svchost.exe"), None),
            Some(ListeningPortCategory::RemoteAccess)
        );
        assert_eq!(
            classify_listening_port(33389, Some("svchost.exe"), Some(33389)),
            Some(ListeningPortCategory::RemoteAccess)
        );
        assert_eq!(
            classify_listening_port(22, Some("sshd.exe"), None),
            Some(ListeningPortCategory::RemoteAccess)
        );
    }

    #[test]
    fn ignores_ordinary_dev_servers_unless_owned_by_proxy_or_relay() {
        assert_eq!(classify_listening_port(3000, Some("node.exe"), None), None);
        assert_eq!(classify_listening_port(5173, Some("vite.exe"), None), None);
        assert_eq!(
            classify_listening_port(5432, Some("postgres.exe"), None),
            None
        );
        assert_eq!(
            classify_listening_port(3000, Some("cli-proxy-api.exe"), None),
            Some(ListeningPortCategory::ProxyTunnel)
        );
        assert_eq!(
            classify_listening_port(8317, Some("claude-code-router.exe"), None),
            Some(ListeningPortCategory::ProxyTunnel)
        );
    }

    #[test]
    fn sorts_and_deduplicates_listening_ports() {
        let ports = normalize_listening_ports(vec![
            ListeningPort {
                port: 7890,
                address: "127.0.0.1".into(),
                pid: 100,
                process_name: Some("clash.exe".into()),
                category: ListeningPortCategory::ProxyTunnel,
            },
            ListeningPort {
                port: 22,
                address: "0.0.0.0".into(),
                pid: 50,
                process_name: Some("sshd.exe".into()),
                category: ListeningPortCategory::RemoteAccess,
            },
            ListeningPort {
                port: 7890,
                address: "127.0.0.1".into(),
                pid: 100,
                process_name: Some("clash.exe".into()),
                category: ListeningPortCategory::ProxyTunnel,
            },
        ]);
        assert_eq!(ports.len(), 2);
        assert_eq!(ports[0].port, 22);
        assert_eq!(ports[1].port, 7890);
    }
}

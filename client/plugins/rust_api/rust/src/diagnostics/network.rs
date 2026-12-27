use std::net::IpAddr;
use std::str::FromStr;

use crate::api::diagnostics::{DomainJoinStatus, NtpStatus};

const CHINESE_DNS_IPS: &[&str] = &[
    "114.114.114.114",
    "114.114.115.115",
    "114.114.114.119",
    "114.114.115.119",
    "223.5.5.5",
    "223.6.6.6",
    "119.29.29.29",
    "119.28.28.28",
    "182.254.116.116",
    "180.76.76.76",
    "1.2.4.8",
    "210.2.4.8",
    "101.226.4.6",
    "218.30.118.6",
    "123.125.81.6",
    "140.207.198.6",
    "180.184.1.1",
    "180.184.2.2",
    "2400:3200::1",
    "2400:3200:baba::1",
    "2402:4e00::",
    "240c::6666",
    "240c::6644",
];

const CONFLICTING_ADAPTER_MARKERS: &[&str] = &[
    "clash",
    "flclash",
    "mihomo",
    "metacubex",
    "sing-box",
    "singbox",
    "v2rayn",
    "v2ray",
    "sstap",
    "netch",
    "tap-windows",
    "radmin",
    "zerotier",
    "tailscale",
    "wireguard",
    "openvpn",
    "hiddify",
    "nekoray",
    "nekobox",
    "tun2socks",
    "shadowsocks",
];

const CHINESE_NTP_DOMAINS: &[&str] = &[
    "aliyun.com",
    "tencent.com",
    "cn.pool.ntp.org",
    "ntp.ntsc.ac.cn",
    "time.edu.cn",
    "ntp.tuna.tsinghua.edu.cn",
    "ntp.ustc.edu.cn",
];

pub fn is_chinese_dns(ip: &str) -> bool {
    let Ok(parsed) = IpAddr::from_str(ip.trim()) else {
        return false;
    };
    CHINESE_DNS_IPS
        .iter()
        .filter_map(|candidate| IpAddr::from_str(candidate).ok())
        .any(|candidate| candidate == parsed)
}

pub fn is_physical_nic_type(if_type: u32) -> bool {
    !matches!(if_type, 24 | 53 | 131)
}

pub fn is_conflicting_virtual_adapter(friendly: &str, description: &str) -> bool {
    let friendly_lower = friendly.trim().to_ascii_lowercase();
    if friendly_lower.starts_with("myntra") {
        return false;
    }
    let description_lower = description.trim().to_ascii_lowercase();
    if description_lower.contains("myntra") {
        return false;
    }
    if has_standalone_token(&friendly_lower, "meta") {
        return true;
    }
    CONFLICTING_ADAPTER_MARKERS
        .iter()
        .any(|marker| friendly_lower.contains(marker) || description_lower.contains(marker))
}

fn has_standalone_token(text: &str, expected: &str) -> bool {
    text.split(|ch: char| !ch.is_ascii_alphanumeric())
        .any(|token| token == expected)
}

pub fn classify_ntp(
    service_running: Option<bool>,
    sync_type: Option<String>,
    raw_server: Option<String>,
) -> NtpStatus {
    let server = raw_server
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty());
    let is_chinese_ntp = server.as_deref().is_some_and(is_chinese_ntp_config);
    NtpStatus {
        service_running,
        sync_type: sync_type
            .map(|value| value.trim().to_string())
            .filter(|value| !value.is_empty()),
        server,
        is_chinese_ntp,
    }
}

pub fn is_chinese_ntp_config(raw: &str) -> bool {
    raw.split_whitespace().any(|entry| {
        let host = entry
            .split(',')
            .next()
            .unwrap_or_default()
            .trim()
            .trim_end_matches('.')
            .to_ascii_lowercase();
        if host.is_empty() {
            return false;
        }
        if host.ends_with(".cn") {
            return true;
        }
        CHINESE_NTP_DOMAINS.iter().any(|domain| {
            host == *domain
                || (host.len() > domain.len()
                    && host.ends_with(domain)
                    && host.as_bytes()[host.len() - domain.len() - 1] == b'.')
        })
    })
}

pub fn classify_domain_join(ad_joined: Option<bool>, entra_joined: bool) -> DomainJoinStatus {
    match (ad_joined, entra_joined) {
        (Some(true), true) => DomainJoinStatus::Hybrid,
        (Some(true), false) => DomainJoinStatus::ActiveDirectory,
        (Some(false), true) | (None, true) => DomainJoinStatus::EntraId,
        (Some(false), false) => DomainJoinStatus::Workgroup,
        (None, false) => DomainJoinStatus::Unknown,
    }
}

pub fn classify_remote_tool_process(exe_name: &str) -> Option<&'static str> {
    let base = exe_name
        .rsplit(['\\', '/'])
        .next()
        .unwrap_or(exe_name)
        .to_ascii_lowercase();
    let stem = base.strip_suffix(".exe").unwrap_or(&base);
    if stem == "todesk" || stem.starts_with("todesk_") {
        return Some("ToDesk");
    }
    if stem.contains("sunlogin") || stem == "awesun" || stem.starts_with("oray") {
        return Some("Sunlogin");
    }
    if stem == "rustdesk" {
        return Some("RustDesk");
    }
    if stem == "anydesk" {
        return Some("AnyDesk");
    }
    if stem == "teamviewer" || stem == "teamviewer_service" {
        return Some("TeamViewer");
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recognizes_chinese_ipv4_and_ipv6_dns_servers() {
        assert!(is_chinese_dns("114.114.114.114"));
        assert!(is_chinese_dns("223.5.5.5"));
        assert!(is_chinese_dns("119.29.29.29"));
        assert!(is_chinese_dns("180.76.76.76"));
        assert!(is_chinese_dns("2400:3200:0000::1"));
        assert!(!is_chinese_dns("1.1.1.1"));
        assert!(!is_chinese_dns("8.8.8.8"));
        assert!(!is_chinese_dns("not-an-ip"));
        assert!(is_physical_nic_type(6));
        assert!(is_physical_nic_type(71));
        assert!(!is_physical_nic_type(24));
        assert!(!is_physical_nic_type(53));
        assert!(!is_physical_nic_type(131));
    }

    #[test]
    fn flags_conflicting_virtual_adapters_while_excluding_myntra() {
        assert!(!is_conflicting_virtual_adapter(
            "MyntraConcordHelper",
            "Wintun Userspace Tunnel"
        ));
        assert!(!is_conflicting_virtual_adapter(
            "Myntra",
            "Wintun Userspace Tunnel"
        ));
        assert!(is_conflicting_virtual_adapter(
            "Clash",
            "Wintun Userspace Tunnel"
        ));
        assert!(is_conflicting_virtual_adapter(
            "Ethernet 3",
            "TAP-Windows Adapter V9"
        ));
        assert!(is_conflicting_virtual_adapter(
            "Tailscale",
            "WireGuard Tunnel"
        ));
        assert!(is_conflicting_virtual_adapter("Meta", "Wintun"));
        assert!(!is_conflicting_virtual_adapter(
            "Ethernet",
            "Intel(R) Ethernet Connection"
        ));
    }

    #[test]
    fn detects_chinese_ntp_servers_and_ignores_global_ones() {
        assert!(is_chinese_ntp_config("ntp.aliyun.com,0x9"));
        assert!(is_chinese_ntp_config(
            "time.windows.com,0x9 cn.pool.ntp.org,0x9"
        ));
        assert!(is_chinese_ntp_config("ntp.ntsc.ac.cn,0x1"));
        assert!(is_chinese_ntp_config("time1.cloud.tencent.com,0x9"));
        assert!(!is_chinese_ntp_config("time.windows.com,0x9"));
        assert!(!is_chinese_ntp_config("time.cloudflare.com,0x9"));

        let cn = classify_ntp(
            Some(true),
            Some("NTP".into()),
            Some(" ntp.aliyun.com,0x9 ".into()),
        );
        assert!(cn.is_chinese_ntp);
        assert_eq!(cn.server.as_deref(), Some("ntp.aliyun.com,0x9"));
        assert_eq!(cn.sync_type.as_deref(), Some("NTP"));
        assert_eq!(cn.service_running, Some(true));

        let global = classify_ntp(Some(false), Some("NoSync".into()), Some("".into()));
        assert!(!global.is_chinese_ntp);
        assert_eq!(global.server, None);
    }

    #[test]
    fn classifies_domain_join_and_remote_tools() {
        assert_eq!(
            classify_domain_join(Some(false), false),
            DomainJoinStatus::Workgroup
        );
        assert_eq!(
            classify_domain_join(Some(true), false),
            DomainJoinStatus::ActiveDirectory
        );
        assert_eq!(
            classify_domain_join(Some(false), true),
            DomainJoinStatus::EntraId
        );
        assert_eq!(
            classify_domain_join(Some(true), true),
            DomainJoinStatus::Hybrid
        );
        assert_eq!(
            classify_remote_tool_process("ToDesk_Service.exe"),
            Some("ToDesk")
        );
        assert_eq!(
            classify_remote_tool_process("SunloginClient.exe"),
            Some("Sunlogin")
        );
        assert_eq!(
            classify_remote_tool_process("rustdesk.exe"),
            Some("RustDesk")
        );
        assert_eq!(classify_remote_tool_process("AnyDesk.exe"), Some("AnyDesk"));
        assert_eq!(
            classify_remote_tool_process("TeamViewer_Service.exe"),
            Some("TeamViewer")
        );
        assert_eq!(classify_remote_tool_process("explorer.exe"), None);
    }
}

use crate::api::diagnostics::SecuritySuite;

const CODEINTEGRITY_OPTION_ENABLED: u32 = 0x0001;
const CODEINTEGRITY_OPTION_TESTSIGN: u32 = 0x0002;
const CODEINTEGRITY_OPTION_DEBUGMODE_ENABLED: u32 = 0x0080;
const CODEINTEGRITY_OPTION_HVCI_KMCI_ENABLED: u32 = 0x0400;

const WINDOWS_EPOCH_DIFF_SECS: u64 = 11_644_473_600;

pub const KNOWN_AV_SERVICES: &[(&str, &str, bool)] = &[
    ("360Safe", "360 Security", true),
    ("zhudongfangyu", "360 Security", true),
    ("360rp", "360 Security", true),
    ("QQPCRTP", "Tencent PC Manager", true),
    ("HipsDaemon", "Huorong Security", true),
    ("Sysdiag", "Huorong Security", true),
    ("kxescore", "Kingsoft Antivirus", true),
    ("KSafeSvc", "Kingsoft Antivirus", true),
    ("2345SafeCenterSvc", "2345 Security", true),
    ("RsTray", "Rising Antivirus", true),
    ("AVP", "Kaspersky", false),
    ("ekrn", "ESET", false),
    ("MBAMService", "Malwarebytes", false),
    ("vsserv", "Bitdefender", false),
    ("aswBcc", "Avast", false),
    ("McAfeeFramework", "McAfee", false),
    ("NortonSecurity", "Norton", false),
    ("CSFalconService", "CrowdStrike", false),
    ("SentinelAgent", "SentinelOne", false),
];

const PUBLIC_KMS_EMULATOR_HOSTS: &[&str] = &[
    "kms.03k.org",
    "kms8.msguides.com",
    "kms9.msguides.com",
    "kms.loli.beer",
    "kms.v0v.bid",
    "kms.xspace.in",
    "zh.us.to",
    "kms.digiboy.ir",
    "kms.cangshui.net",
    "kms.lotro.cc",
    "kms.mrxn.net",
    "kms.moerats.com",
    "kms.bige0.com",
    "kms.shuax.com",
    "kms.chinancce.com",
    "kms.luody.info",
    "kms.0t.net.cn",
    "kms.library.hk",
    "kms.catqu.com",
    "cy2617.jios.org",
    "kms.qkeke.com",
];

const TRUSTED_MODULE_PATH_MARKERS: &[&str] = &[
    r"\windowsapps\",
    r"\microsoft\edgewebview\",
    r"\program files\windows defender\",
    r"\program files\common files\microsoft shared\",
    r"\program files (x86)\common files\microsoft shared\",
    r"\driverstore\",
    r"\nvidia corporation\",
    r"\amd\",
    r"\intel\",
];

pub fn parse_code_integrity_options(options: u32) -> (bool, bool, bool, bool) {
    (
        options & CODEINTEGRITY_OPTION_ENABLED != 0,
        options & CODEINTEGRITY_OPTION_TESTSIGN != 0,
        options & CODEINTEGRITY_OPTION_DEBUGMODE_ENABLED != 0,
        options & CODEINTEGRITY_OPTION_HVCI_KMCI_ENABLED != 0,
    )
}

pub fn filetime_age_days(filetime_le: &[u8], now_unix_secs: u64) -> Option<u32> {
    let raw: [u8; 8] = filetime_le.try_into().ok()?;
    let ticks = u64::from_le_bytes(raw);
    if ticks == 0 {
        return None;
    }
    let unix_secs = (ticks / 10_000_000).checked_sub(WINDOWS_EPOCH_DIFF_SECS)?;
    let elapsed_secs = now_unix_secs.saturating_sub(unix_secs);
    u32::try_from(elapsed_secs / 86_400).ok()
}

pub fn is_local_kms_host(raw_host: &str) -> bool {
    let trimmed = raw_host.trim();
    if trimmed.is_empty() {
        return false;
    }
    let host = if let Some(rest) = trimmed.strip_prefix('[') {
        rest.split(']').next().unwrap_or_default()
    } else if trimmed.matches(':').count() == 1 {
        trimmed.split(':').next().unwrap_or_default()
    } else {
        trimmed
    }
    .trim()
    .trim_end_matches('.')
    .to_ascii_lowercase();

    if host == "localhost"
        || host == "::1"
        || host == "0.0.0.0"
        || host.starts_with("127.")
        || host.ends_with(".localhost")
    {
        return true;
    }
    PUBLIC_KMS_EMULATOR_HOSTS
        .iter()
        .any(|candidate| host == *candidate)
}

pub fn classify_av_service(service_name: &str) -> Option<SecuritySuite> {
    let trimmed = service_name.trim();
    KNOWN_AV_SERVICES
        .iter()
        .find(|(service, _, _)| service.eq_ignore_ascii_case(trimmed))
        .map(|(_, display, is_chinese)| SecuritySuite {
            name: (*display).to_string(),
            is_chinese: *is_chinese,
        })
}

pub fn is_unexpected_loaded_module(
    module_path: &str,
    system_root: &str,
    app_dir: Option<&str>,
) -> Option<String> {
    let normalized = normalize_win_path(module_path);
    if normalized.is_empty() {
        return None;
    }
    let sys_prefix = ensure_trailing_backslash(&normalize_win_path(system_root));
    if !sys_prefix.is_empty() && normalized.starts_with(&sys_prefix) {
        return None;
    }
    if let Some(dir) = app_dir {
        let app_prefix = ensure_trailing_backslash(&normalize_win_path(dir));
        if !app_prefix.is_empty() && normalized.starts_with(&app_prefix) {
            return None;
        }
    }
    if TRUSTED_MODULE_PATH_MARKERS
        .iter()
        .any(|marker| normalized.contains(marker))
    {
        return None;
    }
    let file_name = module_path
        .rsplit(['\\', '/'])
        .next()
        .unwrap_or(module_path)
        .trim();
    (!file_name.is_empty()).then(|| file_name.to_string())
}

fn normalize_win_path(path: &str) -> String {
    let replaced = path.trim().replace('/', "\\");
    let stripped = replaced.strip_prefix(r"\\?\").unwrap_or(&replaced);
    stripped.to_ascii_lowercase()
}

fn ensure_trailing_backslash(path: &str) -> String {
    if path.is_empty() {
        return String::new();
    }
    if path.ends_with('\\') {
        path.to_string()
    } else {
        format!("{path}\\")
    }
}

pub fn is_builtin_admin_account(sid: Option<&str>, username: Option<&str>) -> bool {
    sid.is_some_and(|value| value.trim().ends_with("-500"))
        || username.is_some_and(|value| value.trim().eq_ignore_ascii_case("administrator"))
}

pub fn has_cjk_chars(text: &str) -> bool {
    text.chars().any(|ch| {
        ('\u{3400}'..='\u{4DBF}').contains(&ch)
            || ('\u{4E00}'..='\u{9FFF}').contains(&ch)
            || ('\u{F900}'..='\u{FAFF}').contains(&ch)
    })
}

pub fn is_defender_tamper_enabled(value: u32) -> Option<bool> {
    match value {
        1 | 5 => Some(true),
        0 | 4 => Some(false),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn decodes_code_integrity_flags() {
        assert_eq!(
            parse_code_integrity_options(0x0401),
            (true, false, false, true)
        );
        assert_eq!(
            parse_code_integrity_options(0x0083),
            (true, true, true, false)
        );
        assert_eq!(
            parse_code_integrity_options(0x0000),
            (false, false, false, false)
        );
    }

    #[test]
    fn calculates_defender_signature_age_from_filetime() {
        let now_unix = 1_735_000_000u64;
        let five_days_ago_unix = now_unix - 5 * 86_400;
        let ticks = (five_days_ago_unix + WINDOWS_EPOCH_DIFF_SECS) * 10_000_000;
        assert_eq!(filetime_age_days(&ticks.to_le_bytes(), now_unix), Some(5));
        assert_eq!(filetime_age_days(&[0; 8], now_unix), None);
        assert_eq!(filetime_age_days(&[1, 2, 3], now_unix), None);
    }

    #[test]
    fn classifies_local_and_emulator_kms_hosts() {
        assert!(is_local_kms_host("127.0.0.1"));
        assert!(is_local_kms_host("127.0.0.2:1688"));
        assert!(is_local_kms_host("localhost"));
        assert!(is_local_kms_host("[::1]:1688"));
        assert!(is_local_kms_host("kms.03k.org"));
        assert!(is_local_kms_host("kms8.msguides.com:1688"));
        assert!(!is_local_kms_host("kms.corp.example.com"));
        assert!(!is_local_kms_host(""));
    }

    #[test]
    fn classifies_third_party_and_chinese_av_services() {
        assert_eq!(
            classify_av_service("360Safe"),
            Some(SecuritySuite {
                name: "360 Security".into(),
                is_chinese: true,
            })
        );
        assert_eq!(
            classify_av_service("HipsDaemon"),
            Some(SecuritySuite {
                name: "Huorong Security".into(),
                is_chinese: true,
            })
        );
        assert_eq!(
            classify_av_service("ekrn"),
            Some(SecuritySuite {
                name: "ESET".into(),
                is_chinese: false,
            })
        );
        assert_eq!(classify_av_service("WinDefend"), None);
    }

    #[test]
    fn filters_system_and_app_modules_but_flags_injected_third_party_dlls() {
        let app_dir = Some(r"C:\Program Files\Myntra");
        assert_eq!(
            is_unexpected_loaded_module(r"C:\Windows\System32\ntdll.dll", r"C:\Windows", app_dir),
            None
        );
        assert_eq!(
            is_unexpected_loaded_module(
                r"C:\Program Files\Myntra\flutter_windows.dll",
                r"C:\Windows",
                app_dir
            ),
            None
        );
        assert_eq!(
            is_unexpected_loaded_module(
                r"C:\Program Files (x86)\360\360Safe\safemon\safemon64.dll",
                r"C:\Windows",
                app_dir
            ),
            Some("safemon64.dll".to_string())
        );
    }

    #[test]
    fn detects_builtin_admin_cjk_username_and_tamper_state() {
        assert!(is_builtin_admin_account(
            Some("S-1-5-21-123-456-789-500"),
            Some("alice")
        ));
        assert!(is_builtin_admin_account(
            Some("S-1-5-21-123-456-789-1001"),
            Some("Administrator")
        ));
        assert!(!is_builtin_admin_account(
            Some("S-1-5-21-123-456-789-1001"),
            Some("alice")
        ));
        assert!(has_cjk_chars("张三"));
        assert!(!has_cjk_chars("alice"));
        assert_eq!(is_defender_tamper_enabled(5), Some(true));
        assert_eq!(is_defender_tamper_enabled(4), Some(false));
        assert_eq!(is_defender_tamper_enabled(0), Some(false));
    }
}

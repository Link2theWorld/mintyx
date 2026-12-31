use std::collections::{HashMap, HashSet};
use std::ffi::{c_void, CStr};
use std::mem::{size_of, zeroed};
use std::net::{Ipv4Addr, Ipv6Addr};
use std::ptr::{null, null_mut};
use std::sync::OnceLock;
use std::time::{SystemTime, UNIX_EPOCH};

use windows_sys::core::GUID;
use windows_sys::Win32::Foundation::{
    CloseHandle, GetLastError, LocalFree, ERROR_BAD_LENGTH, ERROR_BUFFER_OVERFLOW,
    ERROR_FILE_NOT_FOUND, ERROR_INSUFFICIENT_BUFFER, ERROR_MORE_DATA, ERROR_NO_MORE_ITEMS,
    ERROR_SERVICE_DOES_NOT_EXIST, ERROR_SUCCESS, HANDLE, HMODULE, INVALID_HANDLE_VALUE, LPARAM,
    NO_ERROR,
};
use windows_sys::Win32::Graphics::Gdi::{
    EnumDisplayDevicesW, DISPLAY_DEVICEW, DISPLAY_DEVICE_ACTIVE,
};
use windows_sys::Win32::NetworkManagement::IpHelper::{
    GetAdaptersAddresses, GetExtendedTcpTable, GAA_FLAG_SKIP_ANYCAST, GAA_FLAG_SKIP_MULTICAST,
    GAA_FLAG_SKIP_UNICAST, IP_ADAPTER_ADDRESSES_LH, MIB_TCP6ROW_OWNER_PID, MIB_TCPROW_OWNER_PID,
    TCP_TABLE_OWNER_PID_LISTENER,
};
use windows_sys::Win32::NetworkManagement::Ndis::IfOperStatusUp;
use windows_sys::Win32::NetworkManagement::NetManagement::{
    NetApiBufferFree, NetGetJoinInformation, NetSetupDomainName, NetSetupUnjoined,
    NetSetupWorkgroupName, NETSETUP_JOIN_STATUS,
};
use windows_sys::Win32::Networking::WinSock::{
    AF_INET, AF_INET6, AF_UNSPEC, SOCKADDR_IN, SOCKADDR_IN6,
};
use windows_sys::Win32::Security::Authorization::ConvertSidToStringSidW;
use windows_sys::Win32::Security::{GetTokenInformation, TokenUser, TOKEN_QUERY, TOKEN_USER};
use windows_sys::Win32::System::Diagnostics::ToolHelp::{
    CreateToolhelp32Snapshot, Module32FirstW, Module32NextW, Process32FirstW, Process32NextW,
    MODULEENTRY32W, PROCESSENTRY32W, TH32CS_SNAPMODULE, TH32CS_SNAPPROCESS,
};
use windows_sys::Win32::System::LibraryLoader::{
    GetProcAddress, LoadLibraryExW, LOAD_LIBRARY_SEARCH_SYSTEM32,
};
use windows_sys::Win32::System::Power::{GetSystemPowerStatus, SYSTEM_POWER_STATUS};
use windows_sys::Win32::System::Registry::{
    RegCloseKey, RegDeleteValueW, RegEnumKeyExW, RegEnumValueW, RegGetValueW, RegOpenKeyExW, HKEY,
    HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE, KEY_READ, KEY_SET_VALUE, REG_EXPAND_SZ,
    REG_ROUTINE_FLAGS, REG_SZ, RRF_NOEXPAND, RRF_RT_REG_BINARY, RRF_RT_REG_DWORD,
    RRF_RT_REG_EXPAND_SZ, RRF_RT_REG_MULTI_SZ, RRF_RT_REG_SZ,
};
use windows_sys::Win32::System::RemoteDesktop::{
    WTSClientProtocolType, WTSFreeMemory, WTSQuerySessionInformationW, WTSSessionInfoEx,
    WTSINFOEXW, WTS_CURRENT_SERVER_HANDLE, WTS_CURRENT_SESSION, WTS_SESSIONSTATE_LOCK,
};
use windows_sys::Win32::System::Services::{
    CloseServiceHandle, OpenSCManagerW, OpenServiceW, QueryServiceStatusEx, SC_HANDLE,
    SC_MANAGER_CONNECT, SC_STATUS_PROCESS_INFO, SERVICE_QUERY_STATUS, SERVICE_RUNNING,
    SERVICE_STATUS_PROCESS,
};
use windows_sys::Win32::System::SystemInformation::GetTickCount64;
use windows_sys::Win32::System::Threading::{
    GetCurrentProcess, OpenProcess, OpenProcessToken, QueryFullProcessImageNameW,
    PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
};
use windows_sys::Win32::System::WindowsProgramming::GetUserNameW;
use windows_sys::Win32::UI::Input::KeyboardAndMouse::{GetLastInputInfo, LASTINPUTINFO};
use windows_sys::Win32::UI::WindowsAndMessaging::{
    GetSystemMetrics, SendMessageTimeoutW, HWND_BROADCAST, SMTO_ABORTIFHUNG, SM_REMOTESESSION,
    WM_SETTINGCHANGE,
};

use super::{env, hardware, hosts, network, ports, security};
use crate::api::diagnostics::{
    AdapterDns, EnvFlag, EnvScope, HostDiagnostics, ListeningPort, NtpStatus, RemoteAccessStatus,
    SecuritySuite, SessionActivity, WindowsHardwarePosture, WindowsSecurityPosture,
};

const SYSTEM_CODE_INTEGRITY_INFORMATION: u32 = 0x67;
const TBS_E_TPM_NOT_FOUND: u32 = 0x8028_400F;
const WINDOWS_SLID: GUID = GUID {
    data1: 0x55c9_2734,
    data2: 0xd682,
    data3: 0x4d71,
    data4: [0x98, 0x3e, 0xd6, 0xec, 0x3f, 0x16, 0x05, 0x9f],
};

#[repr(C)]
struct SystemCodeIntegrityInformation {
    length: u32,
    code_integrity_options: u32,
}

#[repr(C)]
struct TpmDeviceInfo {
    struct_version: u32,
    tpm_version: u32,
    tpm_interface_type: u32,
    tpm_imp_revision: u32,
}

pub async fn read_host_diagnostics() -> HostDiagnostics {
    tokio::task::spawn_blocking(collect_host_diagnostics)
        .await
        .unwrap_or_else(|_| super::empty_host_diagnostics())
}

pub async fn read_session_activity() -> SessionActivity {
    tokio::task::spawn_blocking(collect_session_activity)
        .await
        .unwrap_or_else(|_| super::empty_session_activity())
}

pub async fn remove_user_env_vars(names: Vec<String>) -> Result<Vec<String>, String> {
    tokio::task::spawn_blocking(move || delete_user_env_vars(&names))
        .await
        .map_err(|error| error.to_string())?
}

fn collect_host_diagnostics() -> HostDiagnostics {
    let hosts_overrides = hosts::read_system_hosts_overrides();
    let listening_ports = collect_listening_ports();
    let env_flags = collect_all_env_flags();
    let (chinese_dns_servers, extra_virtual_adapters) = collect_adapter_diagnostics();
    let ntp = Some(collect_ntp_status());
    let remote_access = Some(collect_remote_access_status());
    let security = Some(collect_security_posture());
    let hardware = Some(collect_hardware_posture());
    let software = Some(super::software::windows::collect());

    HostDiagnostics {
        hosts_overrides,
        listening_ports,
        env_flags,
        chinese_dns_servers,
        extra_virtual_adapters,
        ntp,
        remote_access,
        security,
        hardware,
        software,
    }
}

fn collect_session_activity() -> SessionActivity {
    let uptime = unsafe { GetTickCount64() };
    let idle_ms = read_idle_ms(uptime);
    let is_screen_locked = is_session_locked();
    let wts_protocol = read_wts_client_protocol();
    let is_remote_session = unsafe { GetSystemMetrics(SM_REMOTESESSION) != 0 } || wts_protocol != 0;
    let on_battery = read_power_status().and_then(|status| match status.ACLineStatus {
        0 => Some(true),
        1 => Some(false),
        _ => None,
    });

    SessionActivity {
        idle_ms,
        uptime_ms: Some(uptime),
        is_screen_locked,
        is_remote_session,
        on_battery,
    }
}

fn delete_user_env_vars(names: &[String]) -> Result<Vec<String>, String> {
    let mut validated = Vec::new();
    for name in names {
        let trimmed = name.trim();
        if trimmed.is_empty() {
            continue;
        }
        if !env::is_removable_user_env_var(trimmed) {
            return Err(format!(
                "environment variable '{trimmed}' is not in the proxy removal allowlist"
            ));
        }
        if !validated
            .iter()
            .any(|existing: &String| existing.eq_ignore_ascii_case(trimmed))
        {
            validated.push(trimmed.to_string());
        }
    }
    if validated.is_empty() {
        return Ok(Vec::new());
    }
    let key = RegKey::open_with(HKEY_CURRENT_USER, "Environment", KEY_READ | KEY_SET_VALUE)
        .ok_or_else(|| "failed to open HKCU\\Environment".to_string())?;
    let mut removed = Vec::new();
    for name in validated {
        let wide_name = wide(&name);
        let status = unsafe { RegDeleteValueW(key.0, wide_name.as_ptr()) };
        if status == ERROR_SUCCESS {
            removed.push(name);
        } else if status != ERROR_FILE_NOT_FOUND {
            return Err(format!(
                "failed to delete HKCU\\Environment\\{name} (error {status})"
            ));
        }
    }
    if !removed.is_empty() {
        let env_param = wide("Environment");
        unsafe {
            SendMessageTimeoutW(
                HWND_BROADCAST,
                WM_SETTINGCHANGE,
                0,
                env_param.as_ptr() as LPARAM,
                SMTO_ABORTIFHUNG,
                2000,
                null_mut(),
            );
        }
    }
    Ok(removed)
}

fn read_idle_ms(uptime_ms: u64) -> Option<u64> {
    let mut info = LASTINPUTINFO {
        cbSize: size_of::<LASTINPUTINFO>() as u32,
        dwTime: 0,
    };
    if unsafe { GetLastInputInfo(&mut info) } == 0 {
        return None;
    }
    let now_tick = uptime_ms as u32;
    Some(u64::from(now_tick.wrapping_sub(info.dwTime)))
}

fn read_wts_client_protocol() -> u16 {
    let mut buffer = null_mut();
    let mut bytes = 0u32;
    let ok = unsafe {
        WTSQuerySessionInformationW(
            WTS_CURRENT_SERVER_HANDLE,
            WTS_CURRENT_SESSION,
            WTSClientProtocolType,
            &mut buffer,
            &mut bytes,
        )
    };
    if ok == 0 || buffer.is_null() {
        return 0;
    }
    let _guard = WtsMem(buffer.cast());
    if (bytes as usize) < size_of::<u16>() {
        return 0;
    }
    unsafe { *(buffer.cast::<u16>()) }
}

fn is_session_locked() -> bool {
    let mut buffer = null_mut();
    let mut bytes = 0u32;
    let ok = unsafe {
        WTSQuerySessionInformationW(
            WTS_CURRENT_SERVER_HANDLE,
            WTS_CURRENT_SESSION,
            WTSSessionInfoEx,
            &mut buffer,
            &mut bytes,
        )
    };
    if ok == 0 || buffer.is_null() {
        return false;
    }
    let _guard = WtsMem(buffer.cast());
    if (bytes as usize) < size_of::<WTSINFOEXW>() {
        return false;
    }
    let info = unsafe { &*(buffer.cast::<WTSINFOEXW>()) };
    info.Level == 1
        && (unsafe { info.Data.WTSInfoExLevel1.SessionFlags } as u32) == WTS_SESSIONSTATE_LOCK
}

fn read_power_status() -> Option<SYSTEM_POWER_STATUS> {
    let mut status: SYSTEM_POWER_STATUS = unsafe { zeroed() };
    (unsafe { GetSystemPowerStatus(&mut status) } != 0).then_some(status)
}

fn collect_all_env_flags() -> Vec<EnvFlag> {
    let mut flags = Vec::new();
    if let Some(key) = RegKey::open(HKEY_CURRENT_USER, "Environment") {
        flags.extend(env::collect_env_flags(
            EnvScope::User,
            key.enum_string_values(),
        ));
    }
    if let Some(key) = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment",
    ) {
        flags.extend(env::collect_env_flags(
            EnvScope::Machine,
            key.enum_string_values(),
        ));
    }
    flags.extend(env::collect_process_env_flags());
    flags
}

fn collect_listening_ports() -> Vec<ListeningPort> {
    let custom_rdp_port = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp",
    )
    .and_then(|key| key.dword("PortNumber"))
    .and_then(|port| u16::try_from(port).ok())
    .filter(|&port| port != 0);

    let mut pid_names: HashMap<u32, Option<String>> = HashMap::new();
    let mut found = Vec::new();

    for (port, address, pid) in read_tcp_listeners(u32::from(AF_INET))
        .into_iter()
        .chain(read_tcp_listeners(u32::from(AF_INET6)))
    {
        let process_name = pid_names
            .entry(pid)
            .or_insert_with(|| read_process_basename(pid))
            .clone();
        if let Some(category) =
            ports::classify_listening_port(port, process_name.as_deref(), custom_rdp_port)
        {
            found.push(ListeningPort {
                port,
                address,
                pid,
                process_name,
                category,
            });
        }
    }
    ports::normalize_listening_ports(found)
}

fn read_tcp_listeners(family: u32) -> Vec<(u16, String, u32)> {
    let mut buffer: Vec<u32> = Vec::new();
    let mut size = 0u32;
    let mut result = ERROR_INSUFFICIENT_BUFFER;
    for _ in 0..4 {
        if result != ERROR_INSUFFICIENT_BUFFER {
            break;
        }
        buffer.resize((size as usize).div_ceil(size_of::<u32>()), 0);
        let ptr = if buffer.is_empty() {
            null_mut()
        } else {
            buffer.as_mut_ptr().cast::<c_void>()
        };
        result = unsafe {
            GetExtendedTcpTable(ptr, &mut size, 0, family, TCP_TABLE_OWNER_PID_LISTENER, 0)
        };
    }
    if result != NO_ERROR || buffer.is_empty() {
        return Vec::new();
    }
    let count = buffer[0] as usize;
    let mut entries = Vec::with_capacity(count);
    unsafe {
        if family == u32::from(AF_INET) {
            let needed_bytes =
                size_of::<u32>() + count.saturating_mul(size_of::<MIB_TCPROW_OWNER_PID>());
            if buffer.len() * size_of::<u32>() < needed_bytes {
                return Vec::new();
            }
            let rows = std::slice::from_raw_parts(
                buffer.as_ptr().add(1).cast::<MIB_TCPROW_OWNER_PID>(),
                count,
            );
            for row in rows {
                let port = u16::from_be(row.dwLocalPort as u16);
                let addr = Ipv4Addr::from(u32::from_be(row.dwLocalAddr)).to_string();
                entries.push((port, addr, row.dwOwningPid));
            }
        } else {
            let needed_bytes =
                size_of::<u32>() + count.saturating_mul(size_of::<MIB_TCP6ROW_OWNER_PID>());
            if buffer.len() * size_of::<u32>() < needed_bytes {
                return Vec::new();
            }
            let rows = std::slice::from_raw_parts(
                buffer.as_ptr().add(1).cast::<MIB_TCP6ROW_OWNER_PID>(),
                count,
            );
            for row in rows {
                let port = u16::from_be(row.dwLocalPort as u16);
                let addr = Ipv6Addr::from(row.ucLocalAddr).to_string();
                entries.push((port, addr, row.dwOwningPid));
            }
        }
    }
    entries
}

fn read_process_basename(pid: u32) -> Option<String> {
    process_path(pid)?
        .rsplit(['\\', '/'])
        .next()
        .filter(|name| !name.is_empty())
        .map(ToOwned::to_owned)
}

pub(super) fn process_path(pid: u32) -> Option<String> {
    if pid == 0 {
        return None;
    }
    let handle = unsafe { OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid) };
    if handle.is_null() {
        return None;
    }
    let _owned = OwnedHandle(handle);
    let mut buffer = vec![0u16; 1024];
    let mut length = buffer.len() as u32;
    let ok = unsafe {
        QueryFullProcessImageNameW(handle, PROCESS_NAME_WIN32, buffer.as_mut_ptr(), &mut length)
    };
    if ok == 0 || length == 0 {
        return None;
    }
    Some(String::from_utf16_lossy(&buffer[..length as usize]))
}

fn collect_adapter_diagnostics() -> (Vec<AdapterDns>, Vec<String>) {
    let flags = GAA_FLAG_SKIP_UNICAST | GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST;
    let mut size = 32 * 1024u32;
    let mut buffer: Vec<u64> = Vec::new();
    for _ in 0..4 {
        buffer.resize((size as usize).div_ceil(8), 0);
        let first = buffer.as_mut_ptr().cast::<IP_ADAPTER_ADDRESSES_LH>();
        let status =
            unsafe { GetAdaptersAddresses(u32::from(AF_UNSPEC), flags, null(), first, &mut size) };
        if status == ERROR_BUFFER_OVERFLOW {
            continue;
        }
        if status != ERROR_SUCCESS {
            return (Vec::new(), Vec::new());
        }
        let mut chinese_dns = Vec::new();
        let mut extra_virtual = Vec::new();
        let mut adapter = first.cast_const();
        while let Some(current) = unsafe { adapter.as_ref() } {
            if current.OperStatus == IfOperStatusUp {
                let friendly = unsafe { wide_ptr_to_string(current.FriendlyName) };
                let description = unsafe { wide_ptr_to_string(current.Description) };
                if network::is_conflicting_virtual_adapter(&friendly, &description) {
                    let label = if !friendly.is_empty() {
                        friendly.clone()
                    } else {
                        description.clone()
                    };
                    if !extra_virtual.contains(&label) {
                        extra_virtual.push(label);
                    }
                }
                if network::is_physical_nic_type(current.IfType) {
                    let mut cn_servers = Vec::new();
                    let mut dns = current.FirstDnsServerAddress.cast_const();
                    while let Some(entry) = unsafe { dns.as_ref() } {
                        if let Some(ip) = unsafe { sockaddr_to_ip(&entry.Address) } {
                            if network::is_chinese_dns(&ip) && !cn_servers.contains(&ip) {
                                cn_servers.push(ip);
                            }
                        }
                        dns = entry.Next.cast_const();
                    }
                    if !cn_servers.is_empty() {
                        chinese_dns.push(AdapterDns {
                            adapter: if !friendly.is_empty() {
                                friendly
                            } else {
                                description
                            },
                            servers: cn_servers,
                        });
                    }
                }
            }
            adapter = current.Next.cast_const();
        }
        extra_virtual.sort();
        return (chinese_dns, extra_virtual);
    }
    (Vec::new(), Vec::new())
}

unsafe fn sockaddr_to_ip(
    address: &windows_sys::Win32::Networking::WinSock::SOCKET_ADDRESS,
) -> Option<String> {
    if address.lpSockaddr.is_null() {
        return None;
    }
    let family = (*address.lpSockaddr).sa_family;
    if family == AF_INET && (address.iSockaddrLength as usize) >= size_of::<SOCKADDR_IN>() {
        let sin = &*(address.lpSockaddr.cast::<SOCKADDR_IN>());
        let bytes = sin.sin_addr.S_un.S_addr.to_ne_bytes();
        return Some(Ipv4Addr::from(bytes).to_string());
    }
    if family == AF_INET6 && (address.iSockaddrLength as usize) >= size_of::<SOCKADDR_IN6>() {
        let sin6 = &*(address.lpSockaddr.cast::<SOCKADDR_IN6>());
        let bytes = sin6.sin6_addr.u.Byte;
        return Some(Ipv6Addr::from(bytes).to_string());
    }
    None
}

fn collect_ntp_status() -> NtpStatus {
    let service_running = query_service_running("W32Time");
    let params = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Services\W32Time\Parameters",
    );
    let sync_type = params.as_ref().and_then(|key| key.string("Type"));
    let server = params.as_ref().and_then(|key| key.string("NtpServer"));
    network::classify_ntp(service_running, sync_type, server)
}

fn collect_remote_access_status() -> RemoteAccessStatus {
    let wts_protocol = read_wts_client_protocol();
    let is_remote_session = unsafe { GetSystemMetrics(SM_REMOTESESSION) != 0 } || wts_protocol != 0;
    let rdp_enabled = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Control\Terminal Server",
    )
    .and_then(|key| key.dword("fDenyTSConnections"))
    .map(|value| value == 0);
    let sshd_running = query_service_running("sshd");
    let ad_joined = read_ad_join_status();
    let entra_joined = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Control\CloudDomainJoin\JoinInfo",
    )
    .is_some_and(|key| key.has_subkeys());
    let domain_join = network::classify_domain_join(ad_joined, entra_joined);

    RemoteAccessStatus {
        is_remote_session,
        wts_protocol,
        rdp_enabled,
        sshd_running,
        screen_sharing: None,
        domain_join,
    }
}

fn read_ad_join_status() -> Option<bool> {
    let mut name = null_mut();
    let mut status: NETSETUP_JOIN_STATUS = 0;
    let code = unsafe { NetGetJoinInformation(null(), &mut name, &mut status) };
    if !name.is_null() {
        unsafe {
            NetApiBufferFree(name.cast());
        }
    }
    if code != ERROR_SUCCESS {
        return None;
    }
    if status == NetSetupDomainName {
        Some(true)
    } else if status == NetSetupWorkgroupName || status == NetSetupUnjoined {
        Some(false)
    } else {
        None
    }
}

/// The id and file name of every process.
pub(super) fn running_processes() -> Vec<(u32, String)> {
    let snapshot = unsafe { CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0) };
    if snapshot.is_null() || snapshot == INVALID_HANDLE_VALUE {
        return Vec::new();
    }
    let _owned = OwnedHandle(snapshot);
    let mut entry = PROCESSENTRY32W {
        dwSize: size_of::<PROCESSENTRY32W>() as u32,
        ..Default::default()
    };
    let mut processes = Vec::new();
    if unsafe { Process32FirstW(snapshot, &mut entry) } != 0 {
        loop {
            processes.push((entry.th32ProcessID, wide_slice_to_string(&entry.szExeFile)));
            if unsafe { Process32NextW(snapshot, &mut entry) } == 0 {
                break;
            }
        }
    }
    processes
}

fn collect_security_posture() -> WindowsSecurityPosture {
    let secure_boot = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Control\SecureBoot\State",
    )
    .and_then(|key| key.dword("UEFISecureBootEnabled"))
    .map(|value| value != 0);

    let defender_running = query_service_running("WinDefend");
    let defender_rtp_enabled = read_defender_rtp_enabled(defender_running);
    let defender_tamper_enabled = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Microsoft\Windows Defender\Features",
    )
    .and_then(|key| key.dword("TamperProtection"))
    .and_then(security::is_defender_tamper_enabled);
    let now_unix = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |duration| duration.as_secs());
    let defender_sig_age_days = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Microsoft\Windows Defender\Signature Updates",
    )
    .and_then(|key| key.binary("SignaturesLastUpdated"))
    .and_then(|bytes| security::filetime_age_days(&bytes, now_unix));

    let (code_integrity_enabled, test_signing, kernel_debug, hvci_from_ci) = query_code_integrity();
    let hvci_reg = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity",
    )
    .and_then(|key| key.dword("Enabled"))
    .map(|value| value != 0);
    let hvci_enabled = match (hvci_from_ci, hvci_reg) {
        (Some(true), _) | (_, Some(true)) => Some(true),
        (Some(false), _) | (_, Some(false)) => Some(false),
        _ => None,
    };

    let kms_host = read_kms_host();
    let is_local_kms = kms_host.as_deref().is_some_and(security::is_local_kms_host);
    let is_genuine = query_windows_genuine();

    let developer_mode = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock",
    )
    .and_then(|key| key.dword("AllowDevelopmentWithoutDevLicense"))
    .map(|value| value != 0);

    let insider_ring = read_insider_ring();
    let bitlocker_enabled = read_bitlocker_status();
    let third_party_av = collect_third_party_av();
    let injected_hooks = collect_injected_hooks();

    let username = read_username();
    let current_sid = current_user_sid();
    let is_builtin_admin =
        security::is_builtin_admin_account(current_sid.as_deref(), username.as_deref());
    let uac_disabled = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System",
    )
    .and_then(|key| key.dword("EnableLUA"))
    .is_some_and(|value| value == 0);
    let has_cjk_username = username.as_deref().is_some_and(security::has_cjk_chars);

    WindowsSecurityPosture {
        secure_boot,
        defender_running,
        defender_rtp_enabled,
        defender_tamper_enabled,
        defender_sig_age_days,
        code_integrity_enabled,
        test_signing,
        kernel_debug,
        hvci_enabled,
        kms_host,
        is_local_kms,
        is_genuine,
        developer_mode,
        insider_ring,
        bitlocker_enabled,
        third_party_av,
        injected_hooks,
        username,
        is_builtin_admin,
        uac_disabled,
        has_cjk_username,
    }
}

fn read_defender_rtp_enabled(defender_running: Option<bool>) -> Option<bool> {
    let policy_disabled = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Policies\Microsoft\Windows Defender",
    )
    .and_then(|key| key.dword("DisableAntiSpyware"))
    .is_some_and(|value| value != 0);
    if policy_disabled {
        return Some(false);
    }
    let policy_rtp_disabled = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Policies\Microsoft\Windows Defender\Real-Time Protection",
    )
    .and_then(|key| key.dword("DisableRealtimeMonitoring"))
    .is_some_and(|value| value != 0);
    if policy_rtp_disabled {
        return Some(false);
    }
    if let Some(disabled) = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Microsoft\Windows Defender\Real-Time Protection",
    )
    .and_then(|key| key.dword("DisableRealtimeMonitoring"))
    {
        return Some(disabled == 0);
    }
    defender_running
}

fn query_code_integrity() -> (Option<bool>, bool, bool, Option<bool>) {
    type NtQuerySystemInformation =
        unsafe extern "system" fn(u32, *mut c_void, u32, *mut u32) -> i32;

    static SYMBOL: OnceLock<Option<NtQuerySystemInformation>> = OnceLock::new();
    let Some(query) = *SYMBOL.get_or_init(|| {
        load_system_symbol::<NtQuerySystemInformation>("ntdll.dll", c"NtQuerySystemInformation")
    }) else {
        return (None, false, false, None);
    };
    let mut info = SystemCodeIntegrityInformation {
        length: size_of::<SystemCodeIntegrityInformation>() as u32,
        code_integrity_options: 0,
    };
    let mut returned = 0u32;
    let status = unsafe {
        query(
            SYSTEM_CODE_INTEGRITY_INFORMATION,
            (&mut info as *mut SystemCodeIntegrityInformation).cast(),
            size_of::<SystemCodeIntegrityInformation>() as u32,
            &mut returned,
        )
    };
    if status < 0 {
        return (None, false, false, None);
    }
    let (enabled, test_signing, kernel_debug, hvci) =
        security::parse_code_integrity_options(info.code_integrity_options);
    (Some(enabled), test_signing, kernel_debug, Some(hvci))
}

fn read_kms_host() -> Option<String> {
    let base = r"SOFTWARE\Microsoft\Windows NT\CurrentVersion\SoftwareProtectionPlatform";
    let os_subkey = format!(r"{base}\55c92734-d682-4d71-983e-d6ec3f16059f");
    let host = RegKey::open(HKEY_LOCAL_MACHINE, &os_subkey)
        .and_then(|key| key.string("KeyManagementServiceName"))
        .or_else(|| {
            RegKey::open(HKEY_LOCAL_MACHINE, base)
                .and_then(|key| key.string("KeyManagementServiceName"))
        })?;
    let trimmed = host.trim();
    if trimmed.is_empty() {
        return None;
    }
    let port = RegKey::open(HKEY_LOCAL_MACHINE, &os_subkey)
        .and_then(|key| key.string("KeyManagementServicePort"))
        .or_else(|| {
            RegKey::open(HKEY_LOCAL_MACHINE, base)
                .and_then(|key| key.string("KeyManagementServicePort"))
        })
        .map(|value| value.trim().to_string())
        .filter(|value| !value.is_empty());
    Some(match port {
        Some(port) => format!("{trimmed}:{port}"),
        None => trimmed.to_string(),
    })
}

fn query_windows_genuine() -> Option<bool> {
    type SlIsGenuineLocalEx = unsafe extern "system" fn(*const GUID, *const GUID, *mut u32) -> i32;

    static SYMBOL: OnceLock<Option<SlIsGenuineLocalEx>> = OnceLock::new();
    let query = (*SYMBOL.get_or_init(|| {
        load_system_symbol::<SlIsGenuineLocalEx>("slc.dll", c"SLIsGenuineLocalEx")
    }))?;
    let mut state = 0u32;
    let hr = unsafe { query(&WINDOWS_SLID, null(), &mut state) };
    if hr != 0 {
        return None;
    }
    match state {
        0 => Some(true),
        1 | 2 => Some(false),
        _ => None,
    }
}

fn read_insider_ring() -> Option<String> {
    let key = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Microsoft\WindowsSelfHost\Applicability",
    )?;
    if key.dword("EnablePreviewBuilds").unwrap_or(0) == 0 {
        return None;
    }
    key.string("Ring")
        .or_else(|| key.string("BranchName"))
        .filter(|value| !value.trim().is_empty())
        .or_else(|| Some("Preview".to_string()))
}

fn read_bitlocker_status() -> Option<bool> {
    let key = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SYSTEM\CurrentControlSet\Control\BitLocker\Status",
    )?;
    key.dword("BootStatus")
        .or_else(|| key.dword("ConversionStatus"))
        .map(|value| value != 0)
}

fn collect_third_party_av() -> Vec<SecuritySuite> {
    let mut seen = HashSet::new();
    let mut suites = Vec::new();
    for &(service_name, _, _) in security::KNOWN_AV_SERVICES {
        let active = query_service_running(service_name) == Some(true)
            || RegKey::open(
                HKEY_LOCAL_MACHINE,
                &format!(r"SYSTEM\CurrentControlSet\Services\{service_name}"),
            )
            .and_then(|key| key.dword("Start"))
            .is_some_and(|start| start != 4);
        if active {
            if let Some(suite) = security::classify_av_service(service_name) {
                if seen.insert(suite.name.clone()) {
                    suites.push(suite);
                }
            }
        }
    }
    suites
}

fn collect_injected_hooks() -> Vec<String> {
    let mut hooks = Vec::new();
    for path in [
        r"SOFTWARE\Microsoft\Windows NT\CurrentVersion\Windows",
        r"SOFTWARE\WOW6432Node\Microsoft\Windows NT\CurrentVersion\Windows",
    ] {
        if let Some(key) = RegKey::open(HKEY_LOCAL_MACHINE, path) {
            if key.dword("LoadAppInit_DLLs").unwrap_or(0) != 0 {
                if let Some(dlls) = key.string("AppInit_DLLs") {
                    for entry in dlls
                        .split([',', ' '])
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                    {
                        let label = format!("AppInit_DLLs:{entry}");
                        if !hooks.contains(&label) {
                            hooks.push(label);
                        }
                    }
                }
            }
        }
    }
    if let Some(debugger) = RegKey::open(
        HKEY_LOCAL_MACHINE,
        r"SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\claude.exe",
    )
    .and_then(|key| key.string("Debugger"))
    {
        let trimmed = debugger.trim();
        if !trimmed.is_empty() {
            hooks.push(format!("IFEO:claude.exe:{trimmed}"));
        }
    }

    let system_root = std::env::var("SystemRoot").unwrap_or_else(|_| r"C:\Windows".to_string());
    let app_dir = std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(|dir| dir.to_string_lossy().into_owned()));

    let mut snapshot = INVALID_HANDLE_VALUE;
    for _ in 0..3 {
        snapshot = unsafe { CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, 0) };
        if !snapshot.is_null() && snapshot != INVALID_HANDLE_VALUE {
            break;
        }
        if unsafe { GetLastError() } != ERROR_BAD_LENGTH {
            break;
        }
    }
    if !snapshot.is_null() && snapshot != INVALID_HANDLE_VALUE {
        let _owned = OwnedHandle(snapshot);
        let mut entry = MODULEENTRY32W {
            dwSize: size_of::<MODULEENTRY32W>() as u32,
            ..Default::default()
        };
        if unsafe { Module32FirstW(snapshot, &mut entry) } != 0 {
            loop {
                let path = wide_slice_to_string(&entry.szExePath);
                if let Some(name) =
                    security::is_unexpected_loaded_module(&path, &system_root, app_dir.as_deref())
                {
                    if !hooks.contains(&name) {
                        hooks.push(name);
                    }
                }
                if unsafe { Module32NextW(snapshot, &mut entry) } == 0 {
                    break;
                }
            }
        }
    }
    hooks
}

fn collect_hardware_posture() -> WindowsHardwarePosture {
    let mut smbios_owned = Vec::new();
    if let Some(bios) = RegKey::open(HKEY_LOCAL_MACHINE, r"HARDWARE\DESCRIPTION\System\BIOS") {
        for field in [
            "SystemManufacturer",
            "SystemProductName",
            "BaseBoardManufacturer",
            "BaseBoardProduct",
            "BIOSVendor",
        ] {
            if let Some(value) = bios.string(field) {
                smbios_owned.push((field, value));
            }
        }
    }
    let mut gpu_owned = Vec::new();
    for index in 0..10 {
        let path = format!(
            r"SYSTEM\CurrentControlSet\Control\Class\{{4d36e968-e325-11ce-bfc1-08002be10318}}\{index:04}"
        );
        let Some(key) = RegKey::open(HKEY_LOCAL_MACHINE, &path) else {
            continue;
        };
        let desc = key.string("DriverDesc").unwrap_or_default();
        let hw_id = key
            .string("MatchingDeviceId")
            .or_else(|| key.multi_string("HardwareID"))
            .unwrap_or_default();
        if !desc.is_empty() || !hw_id.is_empty() {
            gpu_owned.push((desc, hw_id));
        }
    }

    let smbios_refs: Vec<(&str, &str)> = smbios_owned
        .iter()
        .map(|(field, value)| (*field, value.as_str()))
        .collect();
    let gpu_refs: Vec<(&str, &str)> = gpu_owned
        .iter()
        .map(|(desc, hw_id)| (desc.as_str(), hw_id.as_str()))
        .collect();
    let vm_indicators = hardware::detect_vm_indicators(&smbios_refs, &gpu_refs);

    let (tpm_present, tpm_version) = query_tpm_readiness();
    let active_adapters = enumerate_active_displays();
    let (active_displays, has_virtual_display_only) = hardware::classify_displays(&active_adapters);
    let uptime_hours = unsafe { GetTickCount64() } / 3_600_000;
    let has_battery = read_power_status().and_then(|status| {
        if status.BatteryFlag == 255 {
            None
        } else {
            Some(status.BatteryFlag & 128 == 0)
        }
    });

    WindowsHardwarePosture {
        vm_indicators,
        tpm_present,
        tpm_version,
        active_displays,
        has_virtual_display_only,
        uptime_hours,
        has_battery,
    }
}

fn query_tpm_readiness() -> (Option<bool>, Option<u32>) {
    type TbsiGetDeviceInfo = unsafe extern "system" fn(u32, *mut c_void) -> u32;

    static SYMBOL: OnceLock<Option<TbsiGetDeviceInfo>> = OnceLock::new();
    let Some(query) = *SYMBOL
        .get_or_init(|| load_system_symbol::<TbsiGetDeviceInfo>("tbs.dll", c"Tbsi_GetDeviceInfo"))
    else {
        return (None, None);
    };
    let mut info = TpmDeviceInfo {
        struct_version: 0,
        tpm_version: 0,
        tpm_interface_type: 0,
        tpm_imp_revision: 0,
    };
    let status = unsafe {
        query(
            size_of::<TpmDeviceInfo>() as u32,
            (&mut info as *mut TpmDeviceInfo).cast(),
        )
    };
    if status == 0 {
        (Some(true), Some(info.tpm_version))
    } else if status == TBS_E_TPM_NOT_FOUND {
        (Some(false), None)
    } else {
        (None, None)
    }
}

fn enumerate_active_displays() -> Vec<String> {
    let mut active = Vec::new();
    for index in 0..64u32 {
        let mut device = DISPLAY_DEVICEW {
            cb: size_of::<DISPLAY_DEVICEW>() as u32,
            ..Default::default()
        };
        if unsafe { EnumDisplayDevicesW(null(), index, &mut device, 0) } == 0 {
            break;
        }
        if device.StateFlags & DISPLAY_DEVICE_ACTIVE != 0 {
            active.push(wide_slice_to_string(&device.DeviceString));
        }
    }
    active
}

fn query_service_running(name: &str) -> Option<bool> {
    match service_status(name) {
        Ok(status) => Some(status.dwCurrentState == SERVICE_RUNNING),
        Err(ERROR_SERVICE_DOES_NOT_EXIST) => Some(false),
        Err(_) => None,
    }
}

/// Zero while the service has no process.
pub(crate) fn service_process_id(name: &str) -> Option<u32> {
    service_status(name).ok().map(|status| status.dwProcessId)
}

fn service_status(name: &str) -> Result<SERVICE_STATUS_PROCESS, u32> {
    let scm = unsafe { OpenSCManagerW(null(), null(), SC_MANAGER_CONNECT) };
    if scm.is_null() {
        return Err(unsafe { GetLastError() });
    }
    let _scm_guard = ServiceHandle(scm);
    let service_name = wide(name);
    let service = unsafe { OpenServiceW(scm, service_name.as_ptr(), SERVICE_QUERY_STATUS) };
    if service.is_null() {
        return Err(unsafe { GetLastError() });
    }
    let _svc_guard = ServiceHandle(service);
    let mut status: SERVICE_STATUS_PROCESS = unsafe { zeroed() };
    let mut needed = 0u32;
    let ok = unsafe {
        QueryServiceStatusEx(
            service,
            SC_STATUS_PROCESS_INFO,
            (&mut status as *mut SERVICE_STATUS_PROCESS).cast::<u8>(),
            size_of::<SERVICE_STATUS_PROCESS>() as u32,
            &mut needed,
        )
    };
    if ok == 0 {
        return Err(unsafe { GetLastError() });
    }
    Ok(status)
}

fn read_username() -> Option<String> {
    let mut buffer = [0u16; 257];
    let mut len = buffer.len() as u32;
    if unsafe { GetUserNameW(buffer.as_mut_ptr(), &mut len) } != 0 && len > 1 {
        return Some(String::from_utf16_lossy(&buffer[..(len as usize - 1)]));
    }
    std::env::var("USERNAME")
        .ok()
        .filter(|value| !value.is_empty())
}

fn current_user_sid() -> Option<String> {
    let mut token: HANDLE = null_mut();
    if unsafe { OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &mut token) } == 0 {
        return None;
    }
    let _token = OwnedHandle(token);
    let mut length = 0u32;
    unsafe {
        GetTokenInformation(token, TokenUser, null_mut(), 0, &mut length);
    }
    if length == 0 {
        return None;
    }
    let mut buffer = vec![0u64; (length as usize).div_ceil(8)];
    if unsafe {
        GetTokenInformation(
            token,
            TokenUser,
            buffer.as_mut_ptr().cast::<c_void>(),
            length,
            &mut length,
        )
    } == 0
    {
        return None;
    }
    let user = unsafe { &*(buffer.as_ptr().cast::<TOKEN_USER>()) };
    let mut wide_sid = null_mut();
    if unsafe { ConvertSidToStringSidW(user.User.Sid, &mut wide_sid) } == 0 || wide_sid.is_null() {
        return None;
    }
    let sid = unsafe { wide_ptr_to_string(wide_sid) };
    unsafe {
        LocalFree(wide_sid.cast());
    }
    (!sid.is_empty()).then_some(sid)
}

fn load_system_symbol<F: Copy>(dll_name: &str, symbol_name: &CStr) -> Option<F> {
    let wide_dll = wide(dll_name);
    let module: HMODULE =
        unsafe { LoadLibraryExW(wide_dll.as_ptr(), null_mut(), LOAD_LIBRARY_SEARCH_SYSTEM32) };
    if module.is_null() {
        return None;
    }
    let address = unsafe { GetProcAddress(module, symbol_name.as_ptr().cast()) }?;
    Some(unsafe { std::mem::transmute_copy::<unsafe extern "system" fn() -> isize, F>(&address) })
}

fn wide(value: &str) -> Vec<u16> {
    value.encode_utf16().chain(std::iter::once(0)).collect()
}

fn wide_slice_to_string(slice: &[u16]) -> String {
    let end = slice
        .iter()
        .position(|&unit| unit == 0)
        .unwrap_or(slice.len());
    String::from_utf16_lossy(&slice[..end])
}

unsafe fn wide_ptr_to_string(ptr: *const u16) -> String {
    if ptr.is_null() {
        return String::new();
    }
    let mut len = 0usize;
    while *ptr.add(len) != 0 {
        len += 1;
    }
    String::from_utf16_lossy(std::slice::from_raw_parts(ptr, len))
}

struct OwnedHandle(HANDLE);
impl Drop for OwnedHandle {
    fn drop(&mut self) {
        if !self.0.is_null() && self.0 != INVALID_HANDLE_VALUE {
            unsafe {
                CloseHandle(self.0);
            }
        }
    }
}

struct ServiceHandle(SC_HANDLE);
impl Drop for ServiceHandle {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe {
                CloseServiceHandle(self.0);
            }
        }
    }
}

struct WtsMem(*mut c_void);
impl Drop for WtsMem {
    fn drop(&mut self) {
        if !self.0.is_null() {
            unsafe {
                WTSFreeMemory(self.0);
            }
        }
    }
}

pub(super) struct RegKey(HKEY);

impl RegKey {
    pub(super) fn open(root: HKEY, path: &str) -> Option<Self> {
        Self::open_with(root, path, KEY_READ)
    }

    fn open_with(root: HKEY, path: &str, access: u32) -> Option<Self> {
        let wide_path = wide(path);
        let mut key: HKEY = null_mut();
        let status = unsafe { RegOpenKeyExW(root, wide_path.as_ptr(), 0, access, &mut key) };
        (status == ERROR_SUCCESS).then_some(Self(key))
    }

    fn read(&self, name: &str, flags: REG_ROUTINE_FLAGS) -> Option<Vec<u8>> {
        let wide_name = wide(name);
        let mut buffer = Vec::<u8>::new();
        loop {
            let mut size = buffer.len() as u32;
            let ptr = if buffer.is_empty() {
                null_mut()
            } else {
                buffer.as_mut_ptr().cast::<c_void>()
            };
            let status = unsafe {
                RegGetValueW(
                    self.0,
                    null(),
                    wide_name.as_ptr(),
                    flags,
                    null_mut(),
                    ptr,
                    &mut size,
                )
            };
            match status {
                ERROR_SUCCESS if !buffer.is_empty() || size == 0 => {
                    buffer.truncate(size as usize);
                    return Some(buffer);
                }
                ERROR_SUCCESS | ERROR_MORE_DATA => buffer.resize(size as usize, 0),
                _ => return None,
            }
        }
    }

    fn dword(&self, name: &str) -> Option<u32> {
        let bytes = self.read(name, RRF_RT_REG_DWORD)?;
        Some(u32::from_le_bytes(bytes.try_into().ok()?))
    }

    fn binary(&self, name: &str) -> Option<Vec<u8>> {
        self.read(name, RRF_RT_REG_BINARY)
    }

    pub(super) fn string(&self, name: &str) -> Option<String> {
        let bytes = self.read(name, RRF_RT_REG_SZ | RRF_RT_REG_EXPAND_SZ | RRF_NOEXPAND)?;
        decode_utf16_string(&bytes)
    }

    fn multi_string(&self, name: &str) -> Option<String> {
        let bytes = self.read(name, RRF_RT_REG_MULTI_SZ)?;
        let units: Vec<u16> = bytes
            .chunks_exact(2)
            .map(|pair| u16::from_le_bytes([pair[0], pair[1]]))
            .collect();
        let parts: Vec<String> = units
            .split(|&unit| unit == 0)
            .filter(|part| !part.is_empty())
            .map(String::from_utf16_lossy)
            .collect();
        (!parts.is_empty()).then(|| parts.join(";"))
    }

    pub(super) fn has_subkeys(&self) -> bool {
        let mut name = [0u16; 256];
        let mut len = name.len() as u32;
        let status = unsafe {
            RegEnumKeyExW(
                self.0,
                0,
                name.as_mut_ptr(),
                &mut len,
                null(),
                null_mut(),
                null_mut(),
                null_mut(),
            )
        };
        status == ERROR_SUCCESS || status == ERROR_MORE_DATA
    }

    pub(super) fn subkeys(&self) -> Vec<String> {
        let mut names = Vec::new();
        let mut name = [0u16; 256];
        for index in 0.. {
            let mut len = name.len() as u32;
            let status = unsafe {
                RegEnumKeyExW(
                    self.0,
                    index,
                    name.as_mut_ptr(),
                    &mut len,
                    null(),
                    null_mut(),
                    null_mut(),
                    null_mut(),
                )
            };
            match status {
                ERROR_SUCCESS => names.push(String::from_utf16_lossy(&name[..len as usize])),
                ERROR_MORE_DATA => {}
                _ => break,
            }
        }
        names
    }

    fn enum_string_values(&self) -> Vec<(String, String)> {
        let mut result = Vec::new();
        let mut index = 0u32;
        let mut name_buf = vec![0u16; 512];
        let mut data_buf = vec![0u8; 4096];
        loop {
            let mut name_len = name_buf.len() as u32;
            let mut data_len = data_buf.len() as u32;
            let mut value_type = 0u32;
            let status = unsafe {
                RegEnumValueW(
                    self.0,
                    index,
                    name_buf.as_mut_ptr(),
                    &mut name_len,
                    null(),
                    &mut value_type,
                    data_buf.as_mut_ptr(),
                    &mut data_len,
                )
            };
            match status {
                ERROR_NO_MORE_ITEMS => break,
                ERROR_MORE_DATA => {
                    if (data_len as usize) > data_buf.len() {
                        data_buf.resize(data_len as usize, 0);
                        continue;
                    }
                    index += 1;
                }
                ERROR_SUCCESS => {
                    index += 1;
                    if value_type == REG_SZ || value_type == REG_EXPAND_SZ {
                        let name = String::from_utf16_lossy(&name_buf[..name_len as usize]);
                        if let Some(value) = decode_utf16_string(&data_buf[..data_len as usize]) {
                            result.push((name, value));
                        }
                    }
                }
                _ => break,
            }
        }
        result
    }
}

impl Drop for RegKey {
    fn drop(&mut self) {
        unsafe {
            RegCloseKey(self.0);
        }
    }
}

fn decode_utf16_string(bytes: &[u8]) -> Option<String> {
    let units: Vec<u16> = bytes
        .chunks_exact(2)
        .map(|pair| u16::from_le_bytes([pair[0], pair[1]]))
        .collect();
    let end = units
        .iter()
        .position(|&unit| unit == 0)
        .unwrap_or(units.len());
    String::from_utf16(&units[..end]).ok()
}

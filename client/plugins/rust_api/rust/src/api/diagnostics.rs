#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ListeningPortCategory {
    ProxyTunnel,
    DebugAutomation,
    RemoteAccess,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EnvScope {
    User,
    Machine,
    Process,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum EnvFlagCategory {
    Proxy,
    TlsOverride,
    AiRelay,
    NodeElectron,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DomainJoinStatus {
    Workgroup,
    ActiveDirectory,
    EntraId,
    Hybrid,
    Unknown,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HostOverride {
    pub domain: String,
    pub ip: String,
    pub line: u32,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ListeningPort {
    pub port: u16,
    pub address: String,
    pub pid: u32,
    pub process_name: Option<String>,
    pub category: ListeningPortCategory,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct EnvFlag {
    pub name: String,
    pub scope: EnvScope,
    pub category: EnvFlagCategory,
    pub redacted_preview: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AdapterDns {
    pub adapter: String,
    pub servers: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct NtpStatus {
    pub service_running: Option<bool>,
    pub sync_type: Option<String>,
    pub server: Option<String>,
    pub is_chinese_ntp: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RemoteAccessStatus {
    pub is_remote_session: bool,
    pub wts_protocol: u16,
    pub rdp_enabled: Option<bool>,
    pub sshd_running: Option<bool>,
    pub screen_sharing: Option<bool>,
    pub domain_join: DomainJoinStatus,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SecuritySuite {
    pub name: String,
    pub is_chinese: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WindowsSecurityPosture {
    pub secure_boot: Option<bool>,
    pub defender_running: Option<bool>,
    pub defender_rtp_enabled: Option<bool>,
    pub defender_tamper_enabled: Option<bool>,
    pub defender_sig_age_days: Option<u32>,
    pub code_integrity_enabled: Option<bool>,
    pub test_signing: bool,
    pub kernel_debug: bool,
    pub hvci_enabled: Option<bool>,
    pub kms_host: Option<String>,
    pub is_local_kms: bool,
    pub is_genuine: Option<bool>,
    pub developer_mode: Option<bool>,
    pub insider_ring: Option<String>,
    pub bitlocker_enabled: Option<bool>,
    pub third_party_av: Vec<SecuritySuite>,
    pub injected_hooks: Vec<String>,
    pub username: Option<String>,
    pub is_builtin_admin: bool,
    pub uac_disabled: bool,
    pub has_cjk_username: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct WindowsHardwarePosture {
    pub vm_indicators: Vec<String>,
    pub tpm_present: Option<bool>,
    pub tpm_version: Option<u32>,
    pub active_displays: u32,
    pub has_virtual_display_only: bool,
    pub uptime_hours: u64,
    pub has_battery: Option<bool>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SoftwareKind {
    Emulator,
    MultiAccount,
    CloneTool,
    Macro,
    Cheat,
    RemoteControl,
    VirtualMachine,
    Proxy,
    PrivateNetwork,
    GameBooster,
    WorkplaceAccess,
    PacketCapture,
    DevTool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HostSoftware {
    pub id: String,
    pub name: String,
    pub chinese_name: Option<String>,
    pub kind: SoftwareKind,
    pub path: Option<String>,
    pub is_running: bool,
    /// The iPhone edition, which a Mac runs too.
    pub is_phone_edition: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HostDiagnostics {
    pub hosts_overrides: Vec<HostOverride>,
    pub listening_ports: Vec<ListeningPort>,
    pub env_flags: Vec<EnvFlag>,
    pub chinese_dns_servers: Vec<AdapterDns>,
    pub extra_virtual_adapters: Vec<String>,
    pub ntp: Option<NtpStatus>,
    pub remote_access: Option<RemoteAccessStatus>,
    pub security: Option<WindowsSecurityPosture>,
    pub hardware: Option<WindowsHardwarePosture>,
    pub software: Option<Vec<HostSoftware>>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SessionActivity {
    pub idle_ms: Option<u64>,
    pub uptime_ms: Option<u64>,
    pub is_screen_locked: bool,
    pub is_remote_session: bool,
    pub on_battery: Option<bool>,
}

pub async fn read_host_diagnostics() -> HostDiagnostics {
    crate::diagnostics::read_host_diagnostics().await
}

pub async fn read_session_activity() -> SessionActivity {
    crate::diagnostics::read_session_activity().await
}

pub async fn remove_user_env_vars(names: Vec<String>) -> Result<Vec<String>, String> {
    crate::diagnostics::remove_user_env_vars(names).await
}

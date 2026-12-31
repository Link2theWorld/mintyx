use super::{empty_host_diagnostics, env, hosts};
use crate::api::diagnostics::HostDiagnostics;

pub async fn read_host_diagnostics() -> HostDiagnostics {
    tokio::task::spawn_blocking(|| HostDiagnostics {
        hosts_overrides: hosts::read_system_hosts_overrides(),
        env_flags: env::collect_process_env_flags(),
        #[cfg(target_os = "macos")]
        remote_access: super::remote::read_remote_access(),
        #[cfg(target_os = "macos")]
        extra_virtual_adapters: super::vpn::connected(),
        #[cfg(target_os = "macos")]
        software: Some(super::software::macos::collect()),
        ..empty_host_diagnostics()
    })
    .await
    .unwrap_or_else(|_| empty_host_diagnostics())
}

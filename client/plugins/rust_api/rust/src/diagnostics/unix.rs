use super::{empty_host_diagnostics, env, hosts};
use crate::api::diagnostics::HostDiagnostics;

pub async fn read_host_diagnostics() -> HostDiagnostics {
    tokio::task::spawn_blocking(|| HostDiagnostics {
        hosts_overrides: hosts::read_system_hosts_overrides(),
        env_flags: env::collect_process_env_flags(),
        ..empty_host_diagnostics()
    })
    .await
    .unwrap_or_else(|_| empty_host_diagnostics())
}

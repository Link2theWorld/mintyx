/// The names of the connected services in what `scutil --nc list` prints.
fn connected_in(list: &str) -> Vec<String> {
    list.lines()
        .filter(|line| line.contains("(Connected)"))
        .filter_map(|line| {
            let (_, rest) = line.split_once('"')?;
            let (name, _) = rest.rsplit_once('"')?;
            Some(name.to_string())
        })
        .collect()
}

#[cfg(target_os = "macos")]
pub fn connected() -> Vec<String> {
    std::process::Command::new("/usr/sbin/scutil")
        .args(["--nc", "list"])
        .output()
        .ok()
        .filter(|output| output.status.success())
        .map(|output| connected_in(&String::from_utf8_lossy(&output.stdout)))
        .unwrap_or_default()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_a_service_that_is_up_counts() {
        let list = [
            "Available network connection services in the current set (*=enabled):",
            r#"* (Connected)      1F VPN (io.tailscale.ipn.macsys) "Tailscale" [VPN:io.tailscale.ipn.macsys]"#,
            r#"* (Disconnected)   2E PPP --> L2TP "Office" [PPP:L2TP]"#,
        ]
        .join("\n");
        assert_eq!(connected_in(&list), ["Tailscale"]);
        assert!(connected_in("").is_empty());
    }
}

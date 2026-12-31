mod catalog;
#[cfg(any(target_os = "macos", test))]
#[cfg_attr(not(target_os = "macos"), allow(dead_code))]
pub(crate) mod macos;
#[cfg(any(windows, test))]
#[cfg_attr(not(windows), allow(dead_code))]
pub(crate) mod windows;

use crate::api::diagnostics::HostSoftware;
use catalog::{Product, PRODUCTS};

const LINUX_ON_WINDOWS: &str = "wsl";

fn found(product: &Product, path: Option<String>, is_running: bool) -> HostSoftware {
    HostSoftware {
        id: product.id.to_string(),
        name: product.name.to_string(),
        chinese_name: product.chinese_name.map(str::to_string),
        kind: product.kind,
        path,
        is_running,
        is_phone_edition: false,
    }
}

fn is_named(patterns: &[&str], name: &str) -> bool {
    let name = name.to_lowercase();
    patterns.iter().any(|pattern| {
        pattern
            .strip_suffix('*')
            .map_or(name == *pattern, |start| name.starts_with(start))
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::HashSet;

    #[test]
    fn every_product_can_be_told_and_is_listed_once() {
        let mut ids = HashSet::new();
        for product in PRODUCTS {
            assert!(ids.insert(product.id), "{} is listed twice", product.id);
            let told = [
                product.bundles,
                product.phone_bundles,
                product.mac_paths,
                product.entries,
                product.processes,
            ];
            assert!(
                product.id == LINUX_ON_WINDOWS || told.iter().any(|names| !names.is_empty()),
                "{} cannot be told",
                product.id,
            );
            for name in [
                product.bundles,
                product.phone_bundles,
                product.entries,
                product.processes,
            ]
            .concat()
            {
                assert_eq!(name, name.to_lowercase(), "{}", product.id);
            }
        }
    }

    #[test]
    fn no_name_is_claimed_by_two_products() {
        for names in [|p: &Product| p.bundles, |p: &Product| p.processes] {
            let mut seen = HashSet::new();
            for name in PRODUCTS.iter().flat_map(names) {
                assert!(seen.insert(name), "{name} is claimed twice");
            }
        }
    }

    #[test]
    fn a_star_stands_for_the_rest_of_a_name() {
        assert!(is_named(
            &["com.netease.mumu.nemux*"],
            "com.netease.mumu.nemux-global"
        ));
        assert!(is_named(&["tv.parsec.www"], "tv.parsec.www"));
        assert!(!is_named(&["tv.parsec.www"], "com.apple.parsecd"));
        assert!(!is_named(&["com.follow.clashx"], "com.follow.clash"));
    }
}

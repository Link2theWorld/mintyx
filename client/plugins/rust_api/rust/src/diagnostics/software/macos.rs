use super::{found, is_named, Product, PRODUCTS};
use crate::api::diagnostics::HostSoftware;
use std::path::{Path, PathBuf};

/// An app as its bundle tells it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct App {
    pub path: PathBuf,
    pub bundle: String,
}

/// The programs of the catalog among `apps`, or kept where a service of theirs
/// lives; what runs is told by where its process was started from.
pub fn detect(
    apps: &[App],
    processes: &[PathBuf],
    running: &[App],
    exists: impl Fn(&Path) -> bool,
) -> Vec<HostSoftware> {
    PRODUCTS
        .iter()
        .filter_map(|product| detect_one(product, apps, processes, running, &exists))
        .collect()
}

fn detect_one(
    product: &Product,
    apps: &[App],
    processes: &[PathBuf],
    running: &[App],
    exists: impl Fn(&Path) -> bool,
) -> Option<HostSoftware> {
    let of = |names: &'static [&'static str], apps: &[App]| -> Vec<PathBuf> {
        names
            .iter()
            .flat_map(|name| apps.iter().filter(|app| is_named(&[name], &app.bundle)))
            .map(|app| app.path.clone())
            .collect()
    };
    let mut homes = of(product.bundles, apps);
    homes.extend(
        product
            .mac_paths
            .iter()
            .map(PathBuf::from)
            .filter(|path| exists(path)),
    );
    let started = of(product.bundles, running);
    if let Some(path) = homes.first().or(started.first()) {
        let is_running = !started.is_empty()
            || processes
                .iter()
                .any(|process| homes.iter().any(|home| process.starts_with(home)));
        return Some(found(product, Some(path.display().to_string()), is_running));
    }
    let phone = of(product.phone_bundles, apps);
    let started = of(product.phone_bundles, running);
    let path = phone.first().or(started.first())?;
    Some(HostSoftware {
        is_phone_edition: true,
        ..found(
            product,
            Some(path.display().to_string()),
            !started.is_empty(),
        )
    })
}

/// Where an app keeps its `Info.plist`: an iPhone app is wrapped, and its own
/// bundle is flat.
pub fn info_plists(app: &Path) -> [PathBuf; 3] {
    [
        app.join("Contents/Info.plist"),
        app.join("WrappedBundle/Info.plist"),
        app.join("Info.plist"),
    ]
}

#[cfg(target_os = "macos")]
pub fn collect() -> Vec<HostSoftware> {
    use crate::app_icon::outermost_bundle;
    use std::collections::BTreeSet;

    let processes = native::process_paths();
    let bundles: BTreeSet<PathBuf> = processes
        .iter()
        .filter(|path| !path.starts_with("/System"))
        .filter_map(|path| outermost_bundle(path))
        .collect();
    let running: Vec<App> = bundles.into_iter().filter_map(native::app).collect();
    detect(
        &native::installed_apps(),
        &processes,
        &running,
        Path::exists,
    )
}

#[cfg(target_os = "macos")]
mod native {
    use super::{info_plists, App};
    use objc2_foundation::{ns_string, NSDictionary, NSString, NSURL};
    use std::ffi::OsStr;
    use std::os::unix::ffi::OsStrExt;
    use std::path::{Path, PathBuf};

    pub fn installed_apps() -> Vec<App> {
        let home = std::env::var_os("HOME").map(|home| Path::new(&home).join("Applications"));
        let mut apps = Vec::new();
        for root in [Some(PathBuf::from("/Applications")), home]
            .into_iter()
            .flatten()
        {
            for entry in children(&root) {
                if is_app(&entry) {
                    apps.push(entry);
                } else if entry.is_dir() {
                    apps.extend(children(&entry).into_iter().filter(|child| is_app(child)));
                }
            }
        }
        apps.sort();
        apps.into_iter().filter_map(app).collect()
    }

    fn children(dir: &Path) -> Vec<PathBuf> {
        std::fs::read_dir(dir)
            .map(|entries| entries.flatten().map(|entry| entry.path()).collect())
            .unwrap_or_default()
    }

    fn is_app(path: &Path) -> bool {
        path.extension().is_some_and(|extension| extension == "app")
    }

    pub fn app(path: PathBuf) -> Option<App> {
        let bundle = info_plists(&path)
            .iter()
            .filter(|plist| plist.is_file())
            .find_map(|plist| bundle_id(plist))?;
        Some(App { path, bundle })
    }

    fn bundle_id(plist: &Path) -> Option<String> {
        objc2::rc::autoreleasepool(|_| {
            let url = NSURL::fileURLWithPath(&NSString::from_str(&plist.to_string_lossy()));
            // SAFETY: a property list has strings for keys, and the value is
            // checked before it is read as one.
            let info = unsafe {
                NSDictionary::<NSString, objc2::runtime::AnyObject>::dictionaryWithContentsOfURL_error(&url)
            }
            .ok()?;
            let value = info.objectForKey(ns_string!("CFBundleIdentifier"))?;
            Some(value.downcast_ref::<NSString>()?.to_string())
        })
    }

    pub fn process_paths() -> Vec<PathBuf> {
        // SAFETY: a null buffer asks for how many there are.
        let count = unsafe { libc::proc_listallpids(std::ptr::null_mut(), 0) };
        let Ok(count) = usize::try_from(count) else {
            return Vec::new();
        };
        let mut pids = vec![0 as libc::pid_t; count + 64];
        let size = std::mem::size_of_val(pids.as_slice()) as libc::c_int;
        // SAFETY: the buffer is as long as it is said to be.
        let read = unsafe { libc::proc_listallpids(pids.as_mut_ptr().cast(), size) };
        pids.truncate(usize::try_from(read).unwrap_or_default());
        pids.into_iter().filter_map(process_path).collect()
    }

    fn process_path(pid: libc::pid_t) -> Option<PathBuf> {
        let mut path = [0u8; libc::PROC_PIDPATHINFO_MAXSIZE as usize];
        // SAFETY: the buffer is as long as it is said to be.
        let written =
            unsafe { libc::proc_pidpath(pid, path.as_mut_ptr().cast(), path.len() as u32) };
        let length = usize::try_from(written).ok().filter(|&length| length > 0)?;
        Some(PathBuf::from(OsStr::from_bytes(&path[..length])))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::api::diagnostics::SoftwareKind;

    fn app(path: &str, bundle: &str) -> App {
        App {
            path: path.into(),
            bundle: bundle.into(),
        }
    }

    fn detect_among(apps: &[App], processes: &[&str], running: &[App]) -> Vec<HostSoftware> {
        let processes: Vec<PathBuf> = processes.iter().map(PathBuf::from).collect();
        detect(apps, &processes, running, |_| false)
    }

    #[test]
    fn an_installed_app_is_running_once_a_process_starts_from_it() {
        let apps = [app("/Applications/RustDesk.app", "com.carriez.rustdesk")];
        let idle = detect_among(&apps, &["/usr/libexec/rapportd"], &[]);
        assert_eq!(idle.len(), 1);
        assert_eq!(idle[0].id, "rustdesk");
        assert_eq!(idle[0].kind, SoftwareKind::RemoteControl);
        assert!(!idle[0].is_running);

        let busy = detect_among(
            &apps,
            &["/Applications/RustDesk.app/Contents/MacOS/service"],
            &[],
        );
        assert!(busy[0].is_running);
    }

    #[test]
    fn an_app_started_from_elsewhere_is_found_too() {
        let running = [app("/Volumes/AnyDesk/AnyDesk.app", "com.philandro.anydesk")];
        let found = detect_among(&[], &[], &running);
        assert_eq!(
            found[0].path.as_deref(),
            Some("/Volumes/AnyDesk/AnyDesk.app")
        );
        assert!(found[0].is_running);
    }

    #[test]
    fn the_program_itself_comes_before_what_ships_with_it() {
        let apps = [
            app(
                "/Applications/BlueStacks Air multi-instance manager.app",
                "com.now.gg.BlueStacksAirMIM",
            ),
            app("/Applications/BlueStacks.app", "com.now.gg.BlueStacks"),
        ];
        let found = detect_among(&apps, &[], &[]);
        assert_eq!(found.len(), 1);
        assert_eq!(
            found[0].path.as_deref(),
            Some("/Applications/BlueStacks.app")
        );
    }

    #[test]
    fn the_iphone_edition_is_told_apart() {
        let apps = [app("/Applications/ToDesk.app", "com.youqu.ios.ToDesk")];
        let found = detect_among(&apps, &[], &[]);
        assert_eq!(found[0].id, "todesk");
        assert!(found[0].is_phone_edition);
    }

    #[test]
    fn a_service_without_an_app_is_told_by_where_it_is_kept() {
        let host = "/Library/PrivilegedHelperTools/ChromeRemoteDesktopHost.bundle";
        let process = PathBuf::from(format!("{host}/Contents/MacOS/remoting_me2me_host"));
        let found = detect(&[], &[process], &[], |path| path == Path::new(host));
        assert_eq!(found[0].id, "chromeremotedesktop");
        assert!(found[0].is_running);
    }

    #[test]
    fn what_belongs_to_the_system_or_to_myntra_is_left_alone() {
        let apps = [
            app("/Applications/Myntra.app", "io.github.link2theworld.myntra"),
            app("/Applications/Safari.app", "com.apple.Safari"),
        ];
        let parsec = "/System/Library/PrivateFrameworks/CoreParsec.framework/parsecd";
        assert!(detect_among(&apps, &[parsec], &apps).is_empty());
    }
}

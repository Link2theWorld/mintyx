use super::{found, is_named, Product, LINUX_ON_WINDOWS, PRODUCTS};
use crate::api::diagnostics::HostSoftware;

/// A program as the list of installed ones tells it.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Entry {
    pub name: String,
    pub icon: Option<String>,
    pub folder: Option<String>,
}

/// A Microsoft Store app and the folder it is kept in.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Package {
    pub name: String,
    pub folder: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Process {
    pub exe: String,
    /// Null for one that Windows keeps to itself.
    pub path: Option<String>,
}

#[derive(Debug, Default)]
pub struct Machine {
    pub entries: Vec<Entry>,
    pub packages: Vec<Package>,
    pub processes: Vec<Process>,
    pub has_linux: bool,
}

pub fn detect(machine: &Machine, is_file: impl Fn(&str) -> bool) -> Vec<HostSoftware> {
    PRODUCTS
        .iter()
        .filter_map(|product| detect_one(product, machine, &is_file))
        .collect()
}

fn detect_one(
    product: &Product,
    machine: &Machine,
    is_file: impl Fn(&str) -> bool,
) -> Option<HostSoftware> {
    if product.id == LINUX_ON_WINDOWS {
        return machine.has_linux.then(|| found(product, None, false));
    }
    let entries: Vec<&Entry> = machine
        .entries
        .iter()
        .filter(|entry| {
            let name = format!("{} ", entry.name.trim().to_lowercase());
            product.entries.iter().any(|start| name.starts_with(start))
        })
        .collect();
    let package = machine.packages.iter().find(|package| {
        product
            .package
            .is_some_and(|name| package.name.eq_ignore_ascii_case(name))
    });
    let mut started: Vec<(usize, &Process)> = machine
        .processes
        .iter()
        .filter(|process| !process.path.as_deref().is_some_and(is_system_file))
        .filter_map(|process| Some((rank_of(product, process)?, process)))
        .collect();
    started.sort_by_key(|(rank, _)| *rank);
    if entries.is_empty() && package.is_none() && started.is_empty() {
        return None;
    }
    let path = started
        .iter()
        .find_map(|(_, process)| process.path.clone())
        .or_else(|| {
            entries
                .iter()
                .find_map(|entry| program_of(entry, product, &is_file))
        })
        .or_else(|| programs_in(product, &package?.folder).find(|path| is_file(path)));
    Some(found(product, path, !started.is_empty()))
}

/// Which of the processes of `product` this one is.
fn rank_of(product: &Product, process: &Process) -> Option<usize> {
    let exe = stem_of(&process.exe);
    let path = process.path.as_deref().map(stem_of).unwrap_or_default();
    product.processes.iter().position(|name| {
        if name.contains('\\') {
            path.ends_with(&format!("\\{name}"))
        } else {
            is_named(&[name], &exe)
        }
    })
}

/// Whether a process called `exe` is worth asking for its path.
fn may_be_known(exe: &str) -> bool {
    let exe = stem_of(exe);
    PRODUCTS
        .iter()
        .flat_map(|product| product.processes)
        .any(|name| is_named(&[name.rsplit('\\').next().unwrap_or(name)], &exe))
}

fn stem_of(exe: &str) -> String {
    let exe = exe.to_lowercase();
    exe.strip_suffix(".exe").unwrap_or(&exe).to_string()
}

/// The files `product` may have in `folder`.
fn programs_in<'a>(product: &'a Product, folder: &'a str) -> impl Iterator<Item = String> + 'a {
    let folder = folder.trim_end_matches('\\');
    product
        .processes
        .iter()
        .filter(|name| !name.ends_with('*'))
        .map(move |name| {
            let file = name.rsplit('\\').next().unwrap_or(name);
            format!("{folder}\\{file}.exe")
        })
}

/// The executable with the program's own icon; an installer's or an
/// uninstaller's is not it.
fn program_of(entry: &Entry, product: &Product, is_file: impl Fn(&str) -> bool) -> Option<String> {
    let icon = entry.icon.as_deref().map(icon_file);
    let folders = [
        entry
            .folder
            .as_deref()
            .map(|folder| folder.trim().trim_matches('"')),
        icon.as_deref()
            .and_then(|icon| icon.rsplit_once('\\'))
            .map(|(folder, _)| folder),
    ];
    let program = folders
        .into_iter()
        .flatten()
        .filter(|folder| !folder.is_empty())
        .flat_map(|folder| programs_in(product, folder))
        .chain(icon.clone().filter(|icon| is_own_icon(icon)))
        .find(|path| is_file(path));
    program
}

fn is_own_icon(path: &str) -> bool {
    let file = path.rsplit('\\').next().unwrap_or(path).to_lowercase();
    file.ends_with(".exe")
        && !["unins", "setup", "install"]
            .iter()
            .any(|word| file.contains(word))
}

/// `C:\x\y.exe` for `"C:\x\y.exe",0`.
fn icon_file(icon: &str) -> String {
    let icon = icon.trim();
    let file = match icon.rsplit_once(',') {
        Some((file, index)) if index.trim().parse::<i32>().is_ok() => file,
        _ => icon,
    };
    file.trim().trim_matches('"').to_string()
}

fn is_system_file(path: &str) -> bool {
    path.to_lowercase().contains(":\\windows\\")
}

/// `XK72.Charles` for `XK72.Charles_5.2.4.1_x64__dtzq29nva69ra`.
fn package_name(full_name: &str) -> &str {
    full_name.split('_').next().unwrap_or(full_name)
}

#[cfg(windows)]
pub fn collect() -> Vec<HostSoftware> {
    let processes = crate::diagnostics::windows::running_processes()
        .into_iter()
        .map(|(id, exe)| Process {
            path: may_be_known(&exe)
                .then(|| crate::diagnostics::windows::process_path(id))
                .flatten(),
            exe,
        })
        .collect();
    let machine = Machine {
        entries: native::entries(),
        packages: native::packages(),
        processes,
        has_linux: native::has_linux(),
    };
    detect(&machine, |path| std::path::Path::new(path).is_file())
}

#[cfg(windows)]
mod native {
    use super::{package_name, Entry, Package};
    use crate::diagnostics::windows::RegKey;
    use windows_sys::Win32::System::Registry::{HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE};

    const PROGRAMS: &str = r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall";
    const PROGRAMS_32: &str = r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall";
    const PACKAGES: &str = r"Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages";
    const LINUX: &str = r"Software\Microsoft\Windows\CurrentVersion\Lxss";

    pub fn entries() -> Vec<Entry> {
        [
            (HKEY_LOCAL_MACHINE, PROGRAMS),
            (HKEY_LOCAL_MACHINE, PROGRAMS_32),
            (HKEY_CURRENT_USER, PROGRAMS),
        ]
        .into_iter()
        .filter_map(|(root, path)| Some((root, path, RegKey::open(root, path)?)))
        .flat_map(|(root, path, key)| {
            key.subkeys()
                .into_iter()
                .filter_map(move |name| RegKey::open(root, &format!("{path}\\{name}")))
        })
        .filter_map(|key| {
            Some(Entry {
                name: key.string("DisplayName")?,
                icon: key.string("DisplayIcon"),
                folder: key.string("InstallLocation"),
            })
        })
        .collect()
    }

    pub fn packages() -> Vec<Package> {
        let Some(key) = RegKey::open(HKEY_CURRENT_USER, PACKAGES) else {
            return Vec::new();
        };
        key.subkeys()
            .into_iter()
            .filter_map(|name| {
                let key = RegKey::open(HKEY_CURRENT_USER, &format!("{PACKAGES}\\{name}"))?;
                Some(Package {
                    name: package_name(&name).to_string(),
                    folder: key.string("PackageRootFolder")?,
                })
            })
            .collect()
    }

    pub fn has_linux() -> bool {
        RegKey::open(HKEY_CURRENT_USER, LINUX).is_some_and(|key| key.has_subkeys())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn entry(name: &str, icon: &str, folder: &str) -> Entry {
        let some = |value: &str| (!value.is_empty()).then(|| value.to_string());
        Entry {
            name: name.into(),
            icon: some(icon),
            folder: some(folder),
        }
    }

    fn detect_entries(entries: Vec<Entry>) -> Vec<HostSoftware> {
        detect(
            &Machine {
                entries,
                ..Machine::default()
            },
            |_| true,
        )
    }

    /// As these programs registered themselves on Windows Server 2025.
    #[test]
    fn programs_are_told_by_the_entries_they_leave() {
        let found = detect_entries(vec![
            entry(
                "UU远程",
                r#""C:\Program Files\Netease\GameViewer\GameViewer.exe""#,
                "",
            ),
            entry(
                "AdsPower Global 8.12.17",
                r"C:\Program Files\AdsPower Global\uninstallerIcon.ico",
                "",
            ),
            entry(
                "Sandboxie-Plus v1.19.2",
                r"C:\Program Files\Sandboxie-Plus\SandMan.exe",
                "",
            ),
            entry("Oracle VirtualBox 7.2.24", "", ""),
            entry(
                "雷神加速器",
                r"C:\Program Files (x86)\LeiGod_Acc\leigod_launcher.exe,0",
                "",
            ),
            entry(
                "FlClash version 0.9.7+2026122018",
                "",
                r"C:\Program Files\FlClash\",
            ),
        ]);
        let told: Vec<(&str, Option<&str>)> = found
            .iter()
            .map(|item| (item.id.as_str(), item.path.as_deref()))
            .collect();
        assert_eq!(
            told,
            [
                (
                    "adspower",
                    Some(r"C:\Program Files\AdsPower Global\adspower global.exe")
                ),
                (
                    "sandboxie",
                    Some(r"C:\Program Files\Sandboxie-Plus\sandman.exe")
                ),
                (
                    "uuremote",
                    Some(r"C:\Program Files\Netease\GameViewer\gameviewer.exe")
                ),
                ("virtualbox", None),
                ("flclash", Some(r"C:\Program Files\FlClash\flclash.exe")),
                (
                    "leigod",
                    Some(r"C:\Program Files (x86)\LeiGod_Acc\leigod.exe")
                ),
            ],
        );
        assert!(found.iter().all(|item| !item.is_running));
    }

    #[test]
    fn an_uninstaller_does_not_lend_its_icon() {
        assert!(!is_own_icon(
            r"C:\Program Files\Parsec Virtual USB Adapter Driver\uninstall.exe"
        ));
        assert!(is_own_icon(r"C:\Program Files\Wireshark\Wireshark.exe"));
        assert_eq!(icon_file(r#""C:\a, b\c.exe",-101"#), r"C:\a, b\c.exe");
        assert_eq!(icon_file(r"C:\a, b\c.exe"), r"C:\a, b\c.exe");
    }

    #[test]
    fn a_service_whose_path_is_withheld_still_counts_as_running() {
        let machine = Machine {
            processes: vec![Process {
                exe: "TeamViewer_Service.exe".into(),
                path: None,
            }],
            ..Machine::default()
        };
        let found = detect(&machine, |_| true);
        assert_eq!(found[0].id, "teamviewer");
        assert!(found[0].is_running);
    }

    #[test]
    fn a_name_that_only_looks_alike_is_left_alone() {
        let machine = Machine {
            entries: vec![
                entry("Charlesworth Fonts", "", ""),
                entry("Memurai Developer", "", ""),
                entry("Myntra", "", ""),
            ],
            processes: vec![
                Process {
                    exe: "nox.exe".into(),
                    path: Some(r"C:\work\venv\Scripts\nox.exe".into()),
                },
                Process {
                    exe: "AnyDesk.exe".into(),
                    path: Some(r"C:\Windows\System32\AnyDesk.exe".into()),
                },
            ],
            ..Machine::default()
        };
        assert!(detect(&machine, |_| true).is_empty());
    }

    #[test]
    fn a_name_that_says_too_little_is_told_by_its_folder() {
        let path = r"C:\Program Files (x86)\Netease\UU\uu.exe";
        let machine = Machine {
            processes: vec![Process {
                exe: "uu.exe".into(),
                path: Some(path.into()),
            }],
            ..Machine::default()
        };
        let found = detect(&machine, |_| true);
        assert_eq!(found[0].id, "uubooster");
        assert_eq!(found[0].path.as_deref(), Some(path));
    }

    #[test]
    fn a_process_named_after_its_version_is_told_too() {
        let machine = Machine {
            processes: vec![Process {
                exe: "按键精灵2014.exe".into(),
                path: None,
            }],
            ..Machine::default()
        };
        assert_eq!(detect(&machine, |_| true)[0].id, "anjian");
    }

    #[test]
    fn a_store_app_and_linux_are_told_without_an_entry() {
        let machine = Machine {
            packages: vec![Package {
                name: package_name("XK72.Charles_5.2.4.1_x64__dtzq29nva69ra").into(),
                folder: r"C:\Program Files\WindowsApps\XK72.Charles".into(),
            }],
            has_linux: true,
            ..Machine::default()
        };
        let ids: Vec<String> = detect(&machine, |_| true)
            .into_iter()
            .map(|item| item.id)
            .collect();
        assert_eq!(ids, ["charles", LINUX_ON_WINDOWS]);
    }
}

const SMBIOS_VM_MARKERS: &[(&str, &str)] = &[
    ("vmware", "VMware"),
    ("virtualbox", "VirtualBox"),
    ("innotek", "VirtualBox"),
    ("qemu", "QEMU"),
    ("kvm", "KVM"),
    ("xen", "Xen"),
    ("parallels", "Parallels"),
    ("bochs", "Bochs"),
    ("virtual machine", "Virtual Machine"),
    ("amazon ec2", "Amazon EC2"),
    ("google compute engine", "Google Compute Engine"),
    ("openstack", "OpenStack"),
    ("kubevirt", "KubeVirt"),
    ("bhyve", "bhyve"),
];

const GPU_VM_VENDOR_IDS: &[(&str, &str)] = &[
    ("ven_15ad", "GPU: VEN_15AD (VMware)"),
    ("ven_80ee", "GPU: VEN_80EE (VirtualBox)"),
    ("ven_1af4", "GPU: VEN_1AF4 (VirtIO)"),
    ("ven_1ab8", "GPU: VEN_1AB8 (Parallels)"),
    ("ven_1414", "GPU: VEN_1414 (Hyper-V)"),
];

const GPU_VM_DRIVER_MARKERS: &[(&str, &str)] = &[
    ("vmware svga", "GPU: VMware SVGA"),
    ("virtualbox graphics", "GPU: VirtualBox"),
    ("virtio", "GPU: VirtIO"),
    ("red hat qxl", "GPU: QXL"),
    ("parallels display", "GPU: Parallels"),
    ("hyper-v video", "GPU: Hyper-V Video"),
];

const VIRTUAL_DISPLAY_MARKERS: &[&str] = &[
    "microsoft basic display",
    "rdpudd",
    "microsoft remote display",
    "citrix indirect display",
    "parsec virtual display",
    "iddsampledriver",
    "virtual display",
    "vmware svga",
    "virtualbox",
    "virtio",
    "qxl",
];

pub fn detect_vm_indicators(
    smbios_fields: &[(&str, &str)],
    gpu_entries: &[(&str, &str)],
) -> Vec<String> {
    let mut indicators = Vec::new();
    for (_field, raw_value) in smbios_fields {
        let lower = raw_value.trim().to_ascii_lowercase();
        if lower.is_empty() || lower == "microsoft hv" {
            continue;
        }
        for (marker, label) in SMBIOS_VM_MARKERS {
            if lower.contains(marker) {
                push_unique(&mut indicators, format!("SMBIOS: {label}"));
            }
        }
    }
    for (driver_desc, hardware_id) in gpu_entries {
        let id_lower = hardware_id.to_ascii_lowercase();
        for (vendor, label) in GPU_VM_VENDOR_IDS {
            if id_lower.contains(vendor) {
                push_unique(&mut indicators, (*label).to_string());
            }
        }
        let desc_lower = driver_desc.to_ascii_lowercase();
        for (marker, label) in GPU_VM_DRIVER_MARKERS {
            if desc_lower.contains(marker) {
                push_unique(&mut indicators, (*label).to_string());
            }
        }
    }
    indicators
}

pub fn classify_displays(active_adapters: &[String]) -> (u32, bool) {
    let count = u32::try_from(active_adapters.len()).unwrap_or(u32::MAX);
    if active_adapters.is_empty() {
        return (0, true);
    }
    let all_virtual = active_adapters.iter().all(|adapter| {
        let lower = adapter.trim().to_ascii_lowercase();
        lower.is_empty()
            || VIRTUAL_DISPLAY_MARKERS
                .iter()
                .any(|marker| lower.contains(marker))
    });
    (count, all_virtual)
}

fn push_unique(target: &mut Vec<String>, value: String) {
    if !target.iter().any(|existing| existing == &value) {
        target.push(value);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn distinguishes_bare_metal_vbs_surface_from_guest_vms() {
        let bare_metal_smbios = [
            ("SystemManufacturer", "Microsoft Corporation"),
            ("SystemProductName", "Surface Laptop 5"),
            ("BIOSVendor", "Microsoft Corporation"),
            ("Hypervisor", "Microsoft Hv"),
        ];
        let bare_metal_gpu = [(
            "Intel(R) Iris(R) Xe Graphics",
            r"PCI\VEN_8086&DEV_46A6&SUBSYS_00001414",
        )];
        assert!(detect_vm_indicators(&bare_metal_smbios, &bare_metal_gpu).is_empty());

        let desktop_smbios = [
            ("SystemManufacturer", "ASUS"),
            ("SystemProductName", "System Product Name"),
            ("BaseBoardManufacturer", "ASUSTeK COMPUTER INC."),
        ];
        let desktop_gpu = [(
            "NVIDIA GeForce RTX 4080",
            r"PCI\VEN_10DE&DEV_2704&SUBSYS_12341043",
        )];
        assert!(detect_vm_indicators(&desktop_smbios, &desktop_gpu).is_empty());
    }

    #[test]
    fn flags_vmware_virtualbox_qemu_and_hyperv_guest_indicators() {
        let vmware = detect_vm_indicators(
            &[
                ("SystemManufacturer", "VMware, Inc."),
                ("SystemProductName", "VMware20,1"),
            ],
            &[("VMware SVGA 3D", r"PCI\VEN_15AD&DEV_0405")],
        );
        assert!(vmware.iter().any(|entry| entry.contains("VMware")));
        assert!(vmware.iter().any(|entry| entry.contains("VEN_15AD")));

        let hyperv_guest = detect_vm_indicators(
            &[
                ("SystemManufacturer", "Microsoft Corporation"),
                ("SystemProductName", "Virtual Machine"),
            ],
            &[("Microsoft Hyper-V Video", r"PCI\VEN_1414&DEV_5353")],
        );
        assert!(hyperv_guest
            .iter()
            .any(|entry| entry.contains("Virtual Machine")));
        assert!(hyperv_guest.iter().any(|entry| entry.contains("VEN_1414")));

        let qemu = detect_vm_indicators(
            &[("BaseBoardManufacturer", "QEMU")],
            &[(
                "Red Hat VirtIO GPU DOD controller",
                r"PCI\VEN_1AF4&DEV_1050",
            )],
        );
        assert!(qemu.iter().any(|entry| entry.contains("QEMU")));
        assert!(qemu.iter().any(|entry| entry.contains("VEN_1AF4")));
    }

    #[test]
    fn classifies_headless_virtual_and_physical_displays() {
        assert_eq!(classify_displays(&[]), (0, true));
        assert_eq!(
            classify_displays(&["Microsoft Basic Display Adapter".into()]),
            (1, true)
        );
        assert_eq!(classify_displays(&["RDPUDD Chained DD".into()]), (1, true));
        assert_eq!(
            classify_displays(&["NVIDIA GeForce RTX 4070".into(), "RDPUDD Chained DD".into()]),
            (2, false)
        );
    }
}

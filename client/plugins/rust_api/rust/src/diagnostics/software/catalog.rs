use crate::api::diagnostics::SoftwareKind::{self, *};

/// How a program is told on each system. Names are lowercase; a bundle or a
/// process that ends in `*` stands for every one that starts that way.
#[allow(dead_code)] // Each system reads only its own names.
pub struct Product {
    pub id: &'static str,
    pub name: &'static str,
    pub chinese_name: Option<&'static str>,
    pub kind: SoftwareKind,
    pub bundles: &'static [&'static str],
    /// The iPhone edition, which a Mac runs too.
    pub phone_bundles: &'static [&'static str],
    /// Where it keeps itself on a Mac when it is no app.
    pub mac_paths: &'static [&'static str],
    /// How its entry among the installed Windows programs starts.
    pub entries: &'static [&'static str],
    /// Its Microsoft Store package.
    pub package: Option<&'static str>,
    /// Its Windows processes, without `.exe`, the one with its icon first; one
    /// whose name says too little carries its folder.
    pub processes: &'static [&'static str],
}

const fn product(id: &'static str, name: &'static str, kind: SoftwareKind) -> Product {
    Product {
        id,
        name,
        chinese_name: None,
        kind,
        bundles: &[],
        phone_bundles: &[],
        mac_paths: &[],
        entries: &[],
        package: None,
        processes: &[],
    }
}

pub const PRODUCTS: &[Product] = &[
    Product {
        chinese_name: Some("木木模拟器"),
        bundles: &["com.netease.mumu.nemux*"],
        entries: &["mumu", "网易mumu"],
        processes: &[
            "mumunxmain",
            "mumunxdevice",
            "mumuplayer",
            "mumumultiplayer",
            "mumuplayerservice",
            "mumuvmmheadless",
            "nemuplayer",
            "nemuheadless",
        ],
        ..product("mumu", "MuMu Player", Emulator)
    },
    Product {
        chinese_name: Some("雷电模拟器"),
        entries: &["雷电模拟器", "ldplayer", "leidian"],
        processes: &[
            "dnplayer",
            "dnmultiplayer",
            "ld9boxheadless",
            "ldvboxheadless",
        ],
        ..product("ldplayer", "LDPlayer", Emulator)
    },
    Product {
        chinese_name: Some("夜神模拟器"),
        bundles: &["com.nox.noxappplayer"],
        entries: &["夜神模拟器", "noxplayer", "nox app player"],
        processes: &["bin\\nox", "bin\\multiplayermanager", "noxvmhandle"],
        ..product("nox", "NoxPlayer", Emulator)
    },
    Product {
        chinese_name: Some("逍遥模拟器"),
        entries: &["逍遥模拟器", "逍遥安卓", "memu "],
        processes: &["memu", "memuconsole", "memuheadless"],
        ..product("memu", "MEmu", Emulator)
    },
    Product {
        chinese_name: Some("蓝叠模拟器"),
        bundles: &[
            "com.now.gg.bluestacks",
            "com.now.gg.bluestacks*",
            "com.bluestacks.bluestacks*",
        ],
        entries: &["bluestacks", "蓝叠"],
        processes: &["hd-player", "hd-multiinstancemanager"],
        ..product("bluestacks", "BlueStacks", Emulator)
    },
    Product {
        chinese_name: Some("比特浏览器"),
        bundles: &["com.bitnet.bitbrowser"],
        entries: &["bitbrowser", "比特浏览器", "比特指纹浏览器"],
        processes: &["比特浏览器", "bitbrowser global", "bitbrowser"],
        ..product("bitbrowser", "BitBrowser", MultiAccount)
    },
    Product {
        bundles: &["com.adspower.global"],
        entries: &["adspower"],
        processes: &["adspower global", "adspower"],
        ..product("adspower", "AdsPower", MultiAccount)
    },
    Product {
        chinese_name: Some("紫鸟浏览器"),
        entries: &["紫鸟", "ziniao"],
        processes: &["ziniao", "ziniaobrowser", "superbrowser"],
        ..product("ziniao", "Ziniao Browser", MultiAccount)
    },
    Product {
        chinese_name: Some("候鸟浏览器"),
        entries: &["候鸟", "mbbrowser"],
        processes: &["mbbrowser"],
        ..product("mbbrowser", "MBBrowser", MultiAccount)
    },
    Product {
        bundles: &["com.hubstudio.client"],
        entries: &["hubstudio"],
        processes: &["hubstudio"],
        ..product("hubstudio", "Hubstudio", MultiAccount)
    },
    Product {
        entries: &["multilogin"],
        processes: &["multilogin", "multilogin x\\agent"],
        ..product("multilogin", "Multilogin", MultiAccount)
    },
    Product {
        bundles: &["com.gologin.desktop", "com.gologin.orbita"],
        entries: &["gologin"],
        processes: &["gologin"],
        ..product("gologin", "GoLogin", MultiAccount)
    },
    Product {
        entries: &["dolphin anty", "dolphin{anty}"],
        processes: &["dolphin anty", "dolphin{anty}"],
        ..product("dolphinanty", "Dolphin Anty", MultiAccount)
    },
    Product {
        entries: &["sandboxie"],
        processes: &["sandman", "sbiectrl", "sbiesvc"],
        ..product("sandboxie", "Sandboxie", CloneTool)
    },
    Product {
        chinese_name: Some("微信多开"),
        entries: &["微信多开"],
        processes: &["微信多开", "微信多开助手"],
        ..product("wechatclone", "WeChat Cloner", CloneTool)
    },
    Product {
        chinese_name: Some("按键精灵"),
        entries: &["按键精灵"],
        processes: &["按键精灵*"],
        ..product("anjian", "Anjian", Macro)
    },
    Product {
        chinese_name: Some("连点器"),
        entries: &["连点器", "鼠标连点器", "op auto clicker"],
        processes: &["连点器", "鼠标连点器", "autoclicker"],
        ..product("clicker", "Auto Clicker", Macro)
    },
    Product {
        entries: &["cheat engine"],
        processes: &["cheat engine", "cheatengine-*"],
        ..product("cheatengine", "Cheat Engine", Cheat)
    },
    Product {
        entries: &["openspeedy"],
        processes: &["openspeedy"],
        ..product("openspeedy", "OpenSpeedy", Cheat)
    },
    Product {
        chinese_name: Some("变速齿轮"),
        entries: &["变速齿轮"],
        processes: &["变速齿轮"],
        ..product("speedgear", "Speed Gear", Cheat)
    },
    Product {
        chinese_name: Some("向日葵"),
        bundles: &["com.oray.awesun*", "com.oray.sunlogin*", "com.oray.remote"],
        entries: &["向日葵", "sunlogin", "awesun"],
        processes: &["awesun", "sunloginclient", "sunloginremote"],
        ..product("sunlogin", "AweSun", RemoteControl)
    },
    Product {
        bundles: &["com.youqu.todesk*"],
        phone_bundles: &["com.youqu.ios.todesk"],
        entries: &["todesk"],
        processes: &["todesk", "todesk_lite", "todesk_service", "todesk_session"],
        ..product("todesk", "ToDesk", RemoteControl)
    },
    Product {
        chinese_name: Some("UU 远程"),
        bundles: &["com.netease.uuremote"],
        entries: &["uu远程", "uu remote", "网易uu远程"],
        processes: &["gameviewer", "gameviewerserver", "gameviewerservice"],
        ..product("uuremote", "UU Remote", RemoteControl)
    },
    Product {
        bundles: &["de.raylink", "com.rayvision.raylink"],
        entries: &["raylink"],
        processes: &["raylink", "raylinkservice"],
        ..product("raylink", "RayLink", RemoteControl)
    },
    Product {
        bundles: &["com.teamviewer.teamviewer*"],
        entries: &["teamviewer"],
        processes: &["teamviewer", "teamviewer_service"],
        ..product("teamviewer", "TeamViewer", RemoteControl)
    },
    Product {
        bundles: &["com.philandro.anydesk"],
        entries: &["anydesk"],
        processes: &["anydesk"],
        ..product("anydesk", "AnyDesk", RemoteControl)
    },
    Product {
        bundles: &["com.carriez.rustdesk"],
        entries: &["rustdesk"],
        processes: &["rustdesk"],
        ..product("rustdesk", "RustDesk", RemoteControl)
    },
    Product {
        bundles: &["tv.parsec.www"],
        entries: &["parsec"],
        processes: &["parsecd", "pservice"],
        ..product("parsec", "Parsec", RemoteControl)
    },
    Product {
        bundles: &["com.splashtop.splashtop-streamer", "com.splashtop.st*"],
        entries: &["splashtop"],
        processes: &["srserver", "srmanager", "srservice"],
        ..product("splashtop", "Splashtop", RemoteControl)
    },
    Product {
        chinese_name: Some("Chrome 远程桌面"),
        mac_paths: &["/Library/PrivilegedHelperTools/ChromeRemoteDesktopHost.bundle"],
        entries: &["chrome remote desktop host"],
        processes: &["remoting_host", "remoting_desktop"],
        ..product(
            "chromeremotedesktop",
            "Chrome Remote Desktop",
            RemoteControl,
        )
    },
    Product {
        bundles: &["com.vmware.fusion"],
        entries: &["vmware workstation", "vmware player"],
        processes: &["vmware", "vmplayer", "vmware-vmx"],
        ..product("vmware", "VMware", VirtualMachine)
    },
    Product {
        bundles: &["org.virtualbox.app.virtualbox"],
        entries: &["oracle vm virtualbox", "oracle virtualbox"],
        processes: &["virtualbox", "virtualboxvm", "vboxheadless"],
        ..product("virtualbox", "VirtualBox", VirtualMachine)
    },
    Product {
        bundles: &["com.parallels.desktop.console"],
        ..product("parallels", "Parallels Desktop", VirtualMachine)
    },
    Product {
        bundles: &["com.utmapp.utm"],
        ..product("utm", "UTM", VirtualMachine)
    },
    Product {
        bundles: &["io.github.clash-verge-rev.clash-verge-rev"],
        entries: &["clash verge"],
        processes: &["clash-verge", "verge-mihomo", "clash-verge-service"],
        ..product("clashverge", "Clash Verge", Proxy)
    },
    Product {
        bundles: &["com.follow.clash", "com.follow.clashx"],
        entries: &["flclash"],
        processes: &["flclash", "flclashx", "flclashcore"],
        ..product("flclash", "FlClash", Proxy)
    },
    Product {
        bundles: &["party.mihomo.app"],
        entries: &["clash party", "mihomo party"],
        processes: &["clash party", "mihomo party"],
        ..product("clashparty", "Clash Party", Proxy)
    },
    Product {
        bundles: &["com.nebula.clashmi"],
        entries: &["clash mi"],
        processes: &["clashmi"],
        ..product("clashmi", "Clash Mi", Proxy)
    },
    Product {
        entries: &["clash for windows"],
        processes: &["clash for windows"],
        ..product("clashforwindows", "Clash for Windows", Proxy)
    },
    Product {
        entries: &["v2rayn"],
        processes: &["v2rayn"],
        ..product("v2rayn", "v2rayN", Proxy)
    },
    Product {
        bundles: &["net.yanue.v2rayu"],
        ..product("v2rayu", "V2rayU", Proxy)
    },
    Product {
        bundles: &["io.nekohasekai.sfa*"],
        entries: &["sing-box"],
        processes: &["sing-box"],
        ..product("singbox", "sing-box", Proxy)
    },
    Product {
        entries: &["hiddify"],
        processes: &["hiddify", "hiddifycli"],
        ..product("hiddify", "Hiddify", Proxy)
    },
    Product {
        bundles: &["com.nssurge.surge-mac"],
        ..product("surge", "Surge", Proxy)
    },
    Product {
        bundles: &["com.qiuyuzhou.shadowsocksx-ng*"],
        entries: &["shadowsocks"],
        processes: &["shadowsocks"],
        ..product("shadowsocks", "Shadowsocks", Proxy)
    },
    Product {
        phone_bundles: &["com.liguangming.shadowrocket"],
        ..product("shadowrocket", "Shadowrocket", Proxy)
    },
    Product {
        bundles: &["io.tailscale.ipn.macsys", "io.tailscale.ipn.macos"],
        entries: &["tailscale"],
        processes: &["tailscale-ipn", "tailscaled"],
        ..product("tailscale", "Tailscale", PrivateNetwork)
    },
    Product {
        bundles: &["com.zerotier.zerotier*"],
        mac_paths: &["/Library/Application Support/ZeroTier/One/zerotier-one"],
        entries: &["zerotier"],
        processes: &["zerotier_desktop_ui", "zerotier-one_x64"],
        ..product("zerotier", "ZeroTier", PrivateNetwork)
    },
    Product {
        bundles: &["com.wireguard.macos"],
        entries: &["wireguard"],
        processes: &["wireguard"],
        ..product("wireguard", "WireGuard", PrivateNetwork)
    },
    Product {
        bundles: &["org.openvpn.client.app", "net.tunnelblick.tunnelblick"],
        entries: &["openvpn"],
        processes: &["openvpnconnect", "openvpn-gui", "openvpn"],
        ..product("openvpn", "OpenVPN", PrivateNetwork)
    },
    Product {
        chinese_name: Some("UU 加速器"),
        bundles: &["com.netease.uumac"],
        entries: &["网易uu ", "网易uu加速器", "uu加速器", "uu booster"],
        processes: &["uu\\uu", "uu_ball"],
        ..product("uubooster", "UU Booster", GameBooster)
    },
    Product {
        chinese_name: Some("迅游加速器"),
        entries: &["迅游"],
        processes: &["xunyou"],
        ..product("xunyou", "Xunyou", GameBooster)
    },
    Product {
        chinese_name: Some("雷神加速器"),
        bundles: &["com.leigod.macacc"],
        entries: &["雷神加速器", "leigod"],
        processes: &["leigod", "leigod_launcher"],
        ..product("leigod", "LeiGod", GameBooster)
    },
    Product {
        chinese_name: Some("深信服"),
        bundles: &["com.sangfor.*"],
        entries: &["easyconnect", "atrust", "sangfor"],
        processes: &[
            "sangforcsclient",
            "easyconnect",
            "atrusttray",
            "atrustagent",
        ],
        ..product("sangfor", "Sangfor", WorkplaceAccess)
    },
    Product {
        chinese_name: Some("奇安信"),
        bundles: &["com.qianxin.*", "com.legendsec.*"],
        entries: &["奇安信", "qi-anxin", "qianxin"],
        ..product("qianxin", "QAX", WorkplaceAccess)
    },
    Product {
        bundles: &["com.xk72.charles"],
        entries: &["charles "],
        package: Some("xk72.charles"),
        processes: &["charles"],
        ..product("charles", "Charles", PacketCapture)
    },
    Product {
        bundles: &["com.telerik.fiddler*", "com.progress.fiddler*"],
        entries: &["progress telerik fiddler", "telerik fiddler", "fiddler"],
        processes: &["fiddler", "fiddler everywhere"],
        ..product("fiddler", "Fiddler", PacketCapture)
    },
    Product {
        bundles: &["org.wireshark.wireshark"],
        entries: &["wireshark"],
        processes: &["wireshark"],
        ..product("wireshark", "Wireshark", PacketCapture)
    },
    Product {
        bundles: &["com.proxyman.nsproxy"],
        entries: &["proxyman"],
        processes: &["proxyman"],
        ..product("proxyman", "Proxyman", PacketCapture)
    },
    Product {
        bundles: &["dev.kdrag0n.macvirt"],
        ..product("orbstack", "OrbStack", DevTool)
    },
    Product {
        bundles: &["com.docker.docker"],
        entries: &["docker desktop"],
        processes: &["docker desktop"],
        ..product("docker", "Docker", DevTool)
    },
    Product {
        chinese_name: Some("Linux 子系统"),
        ..product(super::LINUX_ON_WINDOWS, "Linux (WSL)", DevTool)
    },
    Product {
        bundles: &["com.google.android.studio*"],
        entries: &["android studio"],
        processes: &["studio64"],
        ..product("androidstudio", "Android Studio", DevTool)
    },
];

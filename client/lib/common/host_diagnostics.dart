import 'package:flutter/foundation.dart';

const maxAllowedClockSkew = Duration(seconds: 30);

enum ListeningPortCategory { proxyTunnel, debugAutomation, remoteAccess }

enum EnvScope { user, machine, process }

enum EnvFlagCategory { proxy, tlsOverride, aiRelay, nodeElectron }

enum DomainJoinStatus { workgroup, activeDirectory, entraId, hybrid, unknown }

@immutable
class HostOverride {
  const HostOverride({
    required this.domain,
    required this.ip,
    required this.line,
  });

  final String domain;
  final String ip;
  final int line;

  @override
  bool operator ==(Object other) =>
      other is HostOverride &&
      other.domain == domain &&
      other.ip == ip &&
      other.line == line;

  @override
  int get hashCode => Object.hash(domain, ip, line);
}

@immutable
class ListeningPort {
  const ListeningPort({
    required this.port,
    required this.address,
    required this.pid,
    this.processName,
    required this.category,
  });

  final int port;
  final String address;
  final int pid;
  final String? processName;
  final ListeningPortCategory category;

  @override
  bool operator ==(Object other) =>
      other is ListeningPort &&
      other.port == port &&
      other.address == address &&
      other.pid == pid &&
      other.processName == processName &&
      other.category == category;

  @override
  int get hashCode => Object.hash(port, address, pid, processName, category);
}

@immutable
class EnvFlag {
  const EnvFlag({
    required this.name,
    required this.scope,
    required this.category,
    required this.redactedPreview,
  });

  final String name;
  final EnvScope scope;
  final EnvFlagCategory category;
  final String redactedPreview;

  bool get isHighRisk =>
      category == EnvFlagCategory.aiRelay ||
      (name.toUpperCase() == 'NODE_TLS_REJECT_UNAUTHORIZED' &&
          redactedPreview.trim() == '0');

  @override
  bool operator ==(Object other) =>
      other is EnvFlag &&
      other.name == name &&
      other.scope == scope &&
      other.category == category &&
      other.redactedPreview == redactedPreview;

  @override
  int get hashCode => Object.hash(name, scope, category, redactedPreview);
}

@immutable
class AdapterDns {
  const AdapterDns({required this.adapter, required this.servers});

  final String adapter;
  final List<String> servers;

  @override
  bool operator ==(Object other) =>
      other is AdapterDns &&
      other.adapter == adapter &&
      listEquals(other.servers, servers);

  @override
  int get hashCode => Object.hash(adapter, Object.hashAll(servers));
}

@immutable
class NtpStatus {
  const NtpStatus({
    this.serviceRunning,
    this.syncType,
    this.server,
    this.isChineseNtp = false,
  });

  final bool? serviceRunning;
  final String? syncType;
  final String? server;
  final bool isChineseNtp;

  bool get isStoppedOrNoSync =>
      serviceRunning == false || syncType?.trim().toLowerCase() == 'nosync';

  String? get displayServer {
    final raw = server?.trim();
    if (raw == null || raw.isEmpty) return null;
    final primary = raw.split(RegExp(r'[\s,]+')).first.trim();
    return primary.isEmpty ? null : primary;
  }

  @override
  bool operator ==(Object other) =>
      other is NtpStatus &&
      other.serviceRunning == serviceRunning &&
      other.syncType == syncType &&
      other.server == server &&
      other.isChineseNtp == isChineseNtp;

  @override
  int get hashCode =>
      Object.hash(serviceRunning, syncType, server, isChineseNtp);
}

@immutable
class RemoteAccessStatus {
  const RemoteAccessStatus({
    this.isRemoteSession = false,
    this.wtsProtocol = 0,
    this.rdpEnabled,
    this.sshdRunning,
    this.screenSharing,
    this.domainJoin = DomainJoinStatus.workgroup,
  });

  final bool isRemoteSession;
  final int wtsProtocol;
  final bool? rdpEnabled;
  final bool? sshdRunning;
  final bool? screenSharing;
  final DomainJoinStatus domainJoin;

  bool get isDomainJoined => switch (domainJoin) {
    DomainJoinStatus.activeDirectory ||
    DomainJoinStatus.entraId ||
    DomainJoinStatus.hybrid => true,
    DomainJoinStatus.workgroup || DomainJoinStatus.unknown => false,
  };

  @override
  bool operator ==(Object other) =>
      other is RemoteAccessStatus &&
      other.isRemoteSession == isRemoteSession &&
      other.wtsProtocol == wtsProtocol &&
      other.rdpEnabled == rdpEnabled &&
      other.sshdRunning == sshdRunning &&
      other.screenSharing == screenSharing &&
      other.domainJoin == domainJoin;

  @override
  int get hashCode => Object.hash(
    isRemoteSession,
    wtsProtocol,
    rdpEnabled,
    sshdRunning,
    screenSharing,
    domainJoin,
  );
}

@immutable
class SecuritySuite {
  const SecuritySuite({required this.name, required this.isChinese});

  final String name;
  final bool isChinese;

  @override
  bool operator ==(Object other) =>
      other is SecuritySuite &&
      other.name == name &&
      other.isChinese == isChinese;

  @override
  int get hashCode => Object.hash(name, isChinese);
}

@immutable
class WindowsSecurityPosture {
  const WindowsSecurityPosture({
    this.secureBoot,
    this.defenderRunning,
    this.defenderRtpEnabled,
    this.defenderTamperEnabled,
    this.defenderSigAgeDays,
    this.codeIntegrityEnabled,
    this.testSigning = false,
    this.kernelDebug = false,
    this.hvciEnabled,
    this.kmsHost,
    this.isLocalKms = false,
    this.isGenuine,
    this.developerMode,
    this.insiderRing,
    this.bitlockerEnabled,
    this.thirdPartyAv = const [],
    this.injectedHooks = const [],
    this.username,
    this.isBuiltinAdmin = false,
    this.uacDisabled = false,
    this.hasCjkUsername = false,
  });

  static const maxDefenderSigAgeDays = 14;

  final bool? secureBoot;
  final bool? defenderRunning;
  final bool? defenderRtpEnabled;
  final bool? defenderTamperEnabled;
  final int? defenderSigAgeDays;
  final bool? codeIntegrityEnabled;
  final bool testSigning;
  final bool kernelDebug;
  final bool? hvciEnabled;
  final String? kmsHost;
  final bool isLocalKms;
  final bool? isGenuine;
  final bool? developerMode;
  final String? insiderRing;
  final bool? bitlockerEnabled;
  final List<SecuritySuite> thirdPartyAv;
  final List<String> injectedHooks;
  final String? username;
  final bool isBuiltinAdmin;
  final bool uacDisabled;
  final bool hasCjkUsername;

  bool get hasStaleDefenderSignatures =>
      defenderSigAgeDays != null && defenderSigAgeDays! > maxDefenderSigAgeDays;

  bool get hasCriticalIntegrityRisk =>
      testSigning || kernelDebug || codeIntegrityEnabled == false;

  bool get hasSecurityWarning =>
      secureBoot == false ||
      defenderRunning == false ||
      defenderRtpEnabled == false ||
      defenderTamperEnabled == false ||
      hasStaleDefenderSignatures;

  @override
  bool operator ==(Object other) =>
      other is WindowsSecurityPosture &&
      other.secureBoot == secureBoot &&
      other.defenderRunning == defenderRunning &&
      other.defenderRtpEnabled == defenderRtpEnabled &&
      other.defenderTamperEnabled == defenderTamperEnabled &&
      other.defenderSigAgeDays == defenderSigAgeDays &&
      other.codeIntegrityEnabled == codeIntegrityEnabled &&
      other.testSigning == testSigning &&
      other.kernelDebug == kernelDebug &&
      other.hvciEnabled == hvciEnabled &&
      other.kmsHost == kmsHost &&
      other.isLocalKms == isLocalKms &&
      other.isGenuine == isGenuine &&
      other.developerMode == developerMode &&
      other.insiderRing == insiderRing &&
      other.bitlockerEnabled == bitlockerEnabled &&
      listEquals(other.thirdPartyAv, thirdPartyAv) &&
      listEquals(other.injectedHooks, injectedHooks) &&
      other.username == username &&
      other.isBuiltinAdmin == isBuiltinAdmin &&
      other.uacDisabled == uacDisabled &&
      other.hasCjkUsername == hasCjkUsername;

  @override
  int get hashCode => Object.hashAll([
    secureBoot,
    defenderRunning,
    defenderRtpEnabled,
    defenderTamperEnabled,
    defenderSigAgeDays,
    codeIntegrityEnabled,
    testSigning,
    kernelDebug,
    hvciEnabled,
    kmsHost,
    isLocalKms,
    isGenuine,
    developerMode,
    insiderRing,
    bitlockerEnabled,
    Object.hashAll(thirdPartyAv),
    Object.hashAll(injectedHooks),
    username,
    isBuiltinAdmin,
    uacDisabled,
    hasCjkUsername,
  ]);
}

@immutable
class WindowsHardwarePosture {
  const WindowsHardwarePosture({
    this.vmIndicators = const [],
    this.tpmPresent,
    this.tpmVersion,
    this.activeDisplays = 1,
    this.hasVirtualDisplayOnly = false,
    this.uptimeHours = 0,
    this.hasBattery,
  });

  final List<String> vmIndicators;
  final bool? tpmPresent;
  final int? tpmVersion;
  final int activeDisplays;
  final bool hasVirtualDisplayOnly;
  final int uptimeHours;
  final bool? hasBattery;

  bool get isTpmMissingOrOld =>
      tpmPresent == false || (tpmVersion != null && tpmVersion! < 2);

  bool get hasVirtualOrNoDisplay =>
      hasVirtualDisplayOnly || activeDisplays <= 0;

  @override
  bool operator ==(Object other) =>
      other is WindowsHardwarePosture &&
      listEquals(other.vmIndicators, vmIndicators) &&
      other.tpmPresent == tpmPresent &&
      other.tpmVersion == tpmVersion &&
      other.activeDisplays == activeDisplays &&
      other.hasVirtualDisplayOnly == hasVirtualDisplayOnly &&
      other.uptimeHours == uptimeHours &&
      other.hasBattery == hasBattery;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(vmIndicators),
    tpmPresent,
    tpmVersion,
    activeDisplays,
    hasVirtualDisplayOnly,
    uptimeHours,
    hasBattery,
  );
}

enum SoftwareKind {
  emulator,
  multiAccount,
  cloneTool,
  macro,
  cheat,
  remoteControl,
  virtualMachine,
  proxy,
  privateNetwork,
  gameBooster,
  workplaceAccess,
  packetCapture,
  devTool,
}

@immutable
class HostSoftware {
  const HostSoftware({
    required this.id,
    required this.name,
    this.chineseName,
    required this.kind,
    this.path,
    this.isRunning = false,
    this.isPhoneEdition = false,
  });

  final String id;
  final String name;
  final String? chineseName;
  final SoftwareKind kind;

  /// Null when only its entry among the installed programs is known.
  final String? path;
  final bool isRunning;

  /// The iPhone edition, installed on a Mac.
  final bool isPhoneEdition;

  @override
  bool operator ==(Object other) =>
      other is HostSoftware &&
      other.id == id &&
      other.name == name &&
      other.chineseName == chineseName &&
      other.kind == kind &&
      other.path == path &&
      other.isRunning == isRunning &&
      other.isPhoneEdition == isPhoneEdition;

  @override
  int get hashCode =>
      Object.hash(id, name, chineseName, kind, path, isRunning, isPhoneEdition);
}

@immutable
class HostDiagnostics {
  const HostDiagnostics({
    this.hostsOverrides = const [],
    this.listeningPorts = const [],
    this.envFlags = const [],
    this.chineseDnsServers = const [],
    this.extraVirtualAdapters = const [],
    this.ntp,
    this.remoteAccess,
    this.security,
    this.hardware,
    this.software,
  });

  final List<HostOverride> hostsOverrides;
  final List<ListeningPort> listeningPorts;
  final List<EnvFlag> envFlags;
  final List<AdapterDns> chineseDnsServers;
  final List<String> extraVirtualAdapters;
  final NtpStatus? ntp;
  final RemoteAccessStatus? remoteAccess;
  final WindowsSecurityPosture? security;
  final WindowsHardwarePosture? hardware;

  /// Null where nothing looks for it.
  final List<HostSoftware>? software;

  bool get hasWindowsNetwork =>
      ntp != null || security != null || hardware != null;

  List<String> get removableUserProxyVars {
    final seen = <String>{};
    final result = <String>[];
    for (final flag in envFlags) {
      if (flag.scope != EnvScope.user ||
          flag.category != EnvFlagCategory.proxy) {
        continue;
      }
      final key = flag.name.toUpperCase();
      if (seen.add(key)) result.add(flag.name);
    }
    return result;
  }

  @override
  bool operator ==(Object other) =>
      other is HostDiagnostics &&
      listEquals(other.hostsOverrides, hostsOverrides) &&
      listEquals(other.listeningPorts, listeningPorts) &&
      listEquals(other.envFlags, envFlags) &&
      listEquals(other.chineseDnsServers, chineseDnsServers) &&
      listEquals(other.extraVirtualAdapters, extraVirtualAdapters) &&
      other.ntp == ntp &&
      other.remoteAccess == remoteAccess &&
      other.security == security &&
      other.hardware == hardware &&
      listEquals(other.software, software);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(hostsOverrides),
    Object.hashAll(listeningPorts),
    Object.hashAll(envFlags),
    Object.hashAll(chineseDnsServers),
    Object.hashAll(extraVirtualAdapters),
    ntp,
    remoteAccess,
    security,
    hardware,
    software == null ? null : Object.hashAll(software!),
  );
}

@immutable
class SessionActivity {
  const SessionActivity({
    this.idle,
    this.uptime,
    this.isScreenLocked = false,
    this.isRemoteSession = false,
    this.onBattery,
  });

  final Duration? idle;
  final Duration? uptime;
  final bool isScreenLocked;
  final bool isRemoteSession;
  final bool? onBattery;

  @override
  bool operator ==(Object other) =>
      other is SessionActivity &&
      other.idle == idle &&
      other.uptime == uptime &&
      other.isScreenLocked == isScreenLocked &&
      other.isRemoteSession == isRemoteSession &&
      other.onBattery == onBattery;

  @override
  int get hashCode =>
      Object.hash(idle, uptime, isScreenLocked, isRemoteSession, onBattery);
}

abstract interface class HostDiagnosticsReader {
  Future<HostDiagnostics> readDiagnostics();

  Future<SessionActivity> readSessionActivity();

  Future<List<String>> removeUserEnvVars(List<String> names);
}

Duration? clockSkewOf(DateTime? serverTime, DateTime now) => serverTime == null
    ? null
    : now.toUtc().difference(serverTime.toUtc()).abs();

bool isClockSkewed(Duration? skew) =>
    skew != null && skew > maxAllowedClockSkew;

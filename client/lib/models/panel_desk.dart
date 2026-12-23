import 'package:freezed_annotation/freezed_annotation.dart';

part 'generated/panel_desk.freezed.dart';
part 'generated/panel_desk.g.dart';

const panelDockerActions = ['start', 'stop', 'restart'];

@freezed
abstract class PanelDockerPort with _$PanelDockerPort {
  const factory PanelDockerPort({
    @Default('') String address,
    @Default(0) int host,
    @Default(0) int container,
    @Default('tcp') String proto,
  }) = _PanelDockerPort;

  factory PanelDockerPort.fromJson(Map<String, Object?> json) =>
      _$PanelDockerPortFromJson(json);
}

/// [state] is `created`, `running`, `paused`, `restarting`, `exited` or
/// `dead`; [health] is `healthy`, `unhealthy`, `starting` or "" unchecked.
@freezed
abstract class PanelDockerContainer with _$PanelDockerContainer {
  const factory PanelDockerContainer({
    required String id,
    @Default('') String name,
    @Default('') String image,
    @Default('') String state,
    @Default('') String status,
    @Default('') String health,
    @Default([]) List<PanelDockerPort> ports,
    @Default('') String project,
    DateTime? createdAt,
  }) = _PanelDockerContainer;

  factory PanelDockerContainer.fromJson(Map<String, Object?> json) =>
      _$PanelDockerContainerFromJson(json);
}

extension PanelDockerContainerExt on PanelDockerContainer {
  bool get isUp =>
      state == 'running' || state == 'paused' || state == 'restarting';
}

@freezed
abstract class PanelDockerImage with _$PanelDockerImage {
  const factory PanelDockerImage({
    required String id,
    @Default('') String name,
    @Default(0) int size,
    DateTime? createdAt,
    @Default(0) int containers,
  }) = _PanelDockerImage;

  factory PanelDockerImage.fromJson(Map<String, Object?> json) =>
      _$PanelDockerImageFromJson(json);
}

@freezed
abstract class PanelDockerUsage with _$PanelDockerUsage {
  const factory PanelDockerUsage({
    @Default('') String kind,
    @Default(0) int size,
    @Default(0) int reclaimable,
  }) = _PanelDockerUsage;

  factory PanelDockerUsage.fromJson(Map<String, Object?> json) =>
      _$PanelDockerUsageFromJson(json);
}

/// [reason], here and below, is why the panel cannot manage software on this
/// server: `os`, `root`, `systemd` or `apt`.
@freezed
abstract class PanelDocker with _$PanelDocker {
  const factory PanelDocker({
    @Default(false) bool supported,
    @Default('') String reason,
    @Default(false) bool installed,
    @Default(false) bool running,
    @Default('') String version,
    @Default([]) List<PanelDockerContainer> containers,
    @Default([]) List<PanelDockerImage> images,
    @Default([]) List<PanelDockerUsage> usage,
  }) = _PanelDocker;

  factory PanelDocker.fromJson(Map<String, Object?> json) =>
      _$PanelDockerFromJson(json);
}

/// The network counts are totals since the container started.
@freezed
abstract class PanelDockerStats with _$PanelDockerStats {
  const factory PanelDockerStats({
    required String id,
    @Default(0) double cpuPercent,
    @Default(0) int memUsed,
    @Default(0) int memLimit,
    @Default(0) int netRx,
    @Default(0) int netTx,
  }) = _PanelDockerStats;

  factory PanelDockerStats.fromJson(Map<String, Object?> json) =>
      _$PanelDockerStatsFromJson(json);
}

const panelSiteServers = ['nginx', 'caddy'];

/// [kind] is `proxy`, `static` or `other`; [target] is where a proxy forwards
/// to or the folder a static site serves. Only a [managed] site has an [id].
@freezed
abstract class PanelSite with _$PanelSite {
  const factory PanelSite({
    @Default('') String id,
    @Default([]) List<String> domains,
    @Default([]) List<int> ports,
    @Default(false) bool https,
    @Default('other') String kind,
    @Default('') String target,
    @Default(false) bool managed,
    @Default('') String file,
  }) = _PanelSite;

  factory PanelSite.fromJson(Map<String, Object?> json) =>
      _$PanelSiteFromJson(json);
}

@freezed
abstract class PanelSites with _$PanelSites {
  const factory PanelSites({
    @Default(false) bool supported,
    @Default('') String reason,
    @Default(false) bool installed,
    @Default(false) bool running,
    @Default(true) bool configOk,
    @Default('') String configError,
    @Default([]) List<PanelSite> sites,
  }) = _PanelSites;

  factory PanelSites.fromJson(Map<String, Object?> json) =>
      _$PanelSitesFromJson(json);
}

@freezed
abstract class PanelSiteInput with _$PanelSiteInput {
  const factory PanelSiteInput({
    @Default('') String domain,
    @Default(80) int port,
    @Default('proxy') String kind,
    @Default('') String target,
    @Default(false) bool https,
  }) = _PanelSiteInput;

  factory PanelSiteInput.fromJson(Map<String, Object?> json) =>
      _$PanelSiteInputFromJson(json);
}

/// [kind] is `dir`, `file`, `link` or `other`; [mode] is octal, as in `0644`,
/// [target] is where a link points and [targetKind] what is there, "" when
/// nothing is.
@freezed
abstract class PanelFileEntry with _$PanelFileEntry {
  const factory PanelFileEntry({
    @Default('') String name,
    @Default('file') String kind,
    @Default(0) int size,
    @Default('') String mode,
    @Default('') String owner,
    DateTime? modifiedAt,
    @Default('') String target,
    @Default('') String targetKind,
  }) = _PanelFileEntry;

  factory PanelFileEntry.fromJson(Map<String, Object?> json) =>
      _$PanelFileEntryFromJson(json);
}

extension PanelFileEntryExt on PanelFileEntry {
  bool get isFolder => kind == 'dir' || targetKind == 'dir';
}

@freezed
abstract class PanelFolder with _$PanelFolder {
  const factory PanelFolder({
    @Default('/') String path,
    @Default([]) List<PanelFileEntry> entries,
    @Default(false) bool truncated,

    /// Bytes its disk still takes; null when the server cannot tell.
    int? free,
  }) = _PanelFolder;

  factory PanelFolder.fromJson(Map<String, Object?> json) =>
      _$PanelFolderFromJson(json);
}

@freezed
abstract class PanelTextFile with _$PanelTextFile {
  const factory PanelTextFile({
    @Default('') String text,
    @Default('') String revision,
  }) = _PanelTextFile;

  factory PanelTextFile.fromJson(Map<String, Object?> json) =>
      _$PanelTextFileFromJson(json);
}

@freezed
abstract class PanelBannedAddress with _$PanelBannedAddress {
  const factory PanelBannedAddress({
    @Default('') String ip,
    DateTime? since,
    DateTime? until,
  }) = _PanelBannedAddress;

  factory PanelBannedAddress.fromJson(Map<String, Object?> json) =>
      _$PanelBannedAddressFromJson(json);
}

@freezed
abstract class PanelBanDay with _$PanelBanDay {
  const factory PanelBanDay({@Default('') String date, @Default(0) int bans}) =
      _PanelBanDay;

  factory PanelBanDay.fromJson(Map<String, Object?> json) =>
      _$PanelBanDayFromJson(json);
}

/// Not [editable] while someone else's settings are in the panel's file.
@freezed
abstract class PanelFail2banSettings with _$PanelFail2banSettings {
  const factory PanelFail2banSettings({
    @Default(5) int maxRetry,
    @Default(600) int findTimeSec,
    @Default(600) int banTimeSec,
    @Default([]) List<String> ignore,
    @Default('') String port,
    @JsonKey(includeToJson: false) @Default(true) bool editable,
  }) = _PanelFail2banSettings;

  factory PanelFail2banSettings.fromJson(Map<String, Object?> json) =>
      _$PanelFail2banSettingsFromJson(json);
}

@freezed
abstract class PanelFail2ban with _$PanelFail2ban {
  const factory PanelFail2ban({
    @Default(false) bool supported,
    @Default('') String reason,
    @Default(false) bool installed,
    @Default(false) bool running,
    @Default(0) int bannedNow,
    @Default(0) int bannedTotal,
    @Default(0) int failedNow,
    @Default(0) int failedTotal,
    @Default([]) List<PanelBannedAddress> addresses,
    @Default([]) List<PanelBanDay> days,
    @Default(PanelFail2banSettings()) PanelFail2banSettings settings,
  }) = _PanelFail2ban;

  factory PanelFail2ban.fromJson(Map<String, Object?> json) =>
      _$PanelFail2banFromJson(json);
}

/// Traffic of the hour, day or month starting [at]. [serverTime] is the same
/// moment on the server's own clock: read from another time zone, [at] can
/// fall in the day or month before.
@freezed
abstract class PanelTrafficSlot with _$PanelTrafficSlot {
  const factory PanelTrafficSlot({
    required DateTime at,
    @JsonKey(readValue: _readServerTime, includeToJson: false)
    required DateTime serverTime,
    @Default(0) int rx,
    @Default(0) int tx,
  }) = _PanelTrafficSlot;

  factory PanelTrafficSlot.fromJson(Map<String, Object?> json) =>
      _$PanelTrafficSlotFromJson(json);
}

final _utcOffset = RegExp(r'(Z|[+-]\d\d:\d\d)$');

Object? _readServerTime(Map<dynamic, dynamic> json, String _) =>
    (json['at'] as String?)?.replaceFirst(_utcOffset, 'Z');

@freezed
abstract class PanelTrafficInterface with _$PanelTrafficInterface {
  const factory PanelTrafficInterface({
    @Default('') String name,
    @Default(0) int rx,
    @Default(0) int tx,
    @Default([]) List<PanelTrafficSlot> hours,
    @Default([]) List<PanelTrafficSlot> days,
    @Default([]) List<PanelTrafficSlot> months,
  }) = _PanelTrafficInterface;

  factory PanelTrafficInterface.fromJson(Map<String, Object?> json) =>
      _$PanelTrafficInterfaceFromJson(json);
}

@freezed
abstract class PanelVnstat with _$PanelVnstat {
  const factory PanelVnstat({
    @Default(false) bool supported,
    @Default('') String reason,
    @Default(false) bool installed,
    @Default(false) bool running,
    @Default([]) List<PanelTrafficInterface> interfaces,
  }) = _PanelVnstat;

  factory PanelVnstat.fromJson(Map<String, Object?> json) =>
      _$PanelVnstatFromJson(json);
}

@freezed
abstract class PanelIperf3Listener with _$PanelIperf3Listener {
  const factory PanelIperf3Listener({
    @Default('') String host,
    @Default(0) int port,
    DateTime? until,
  }) = _PanelIperf3Listener;

  factory PanelIperf3Listener.fromJson(Map<String, Object?> json) =>
      _$PanelIperf3ListenerFromJson(json);
}

@freezed
abstract class PanelIperf3 with _$PanelIperf3 {
  const factory PanelIperf3({
    @Default(false) bool supported,
    @Default('') String reason,
    @Default(false) bool installed,
    PanelIperf3Listener? listening,
  }) = _PanelIperf3;

  factory PanelIperf3.fromJson(Map<String, Object?> json) =>
      _$PanelIperf3FromJson(json);
}

@freezed
abstract class PanelIperf3Sample with _$PanelIperf3Sample {
  const factory PanelIperf3Sample({
    @Default(0) int second,
    @Default(0) double bitsPerSecond,
  }) = _PanelIperf3Sample;

  factory PanelIperf3Sample.fromJson(Map<String, Object?> json) =>
      _$PanelIperf3SampleFromJson(json);
}

@freezed
abstract class PanelIperf3Result with _$PanelIperf3Result {
  const factory PanelIperf3Result({
    @Default(0) double bitsPerSecond,
    @Default(0) int retransmits,
    @Default([]) List<PanelIperf3Sample> samples,
  }) = _PanelIperf3Result;

  factory PanelIperf3Result.fromJson(Map<String, Object?> json) =>
      _$PanelIperf3ResultFromJson(json);
}

/// [started] tells this process from a later one with the same [pid]. Only one
/// whose [role] is "" can be ended; the others are `system`, `panel`, `xray`,
/// `caddy` and `ssh`. [cpuPercent] is 100 for one core kept busy.
@freezed
abstract class PanelHostProcess with _$PanelHostProcess {
  const factory PanelHostProcess({
    required int pid,
    @Default(0) int started,
    @Default('') String name,
    @Default('') String command,
    @Default('') String user,
    @Default(0) double cpuPercent,
    @Default(0) int memory,
    @Default('') String role,
  }) = _PanelHostProcess;

  factory PanelHostProcess.fromJson(Map<String, Object?> json) =>
      _$PanelHostProcessFromJson(json);
}

/// [proto] "" is both TCP and UDP. [lockedBy] is `ssh`, `panel`, `line`,
/// `certificate`, or `rule` for a firewall rule that says more than a port.
@freezed
abstract class PanelFirewallPort with _$PanelFirewallPort {
  const factory PanelFirewallPort({
    @Default(0) int from,
    @Default(0) int to,
    @Default('') String proto,
    @Default('') String line,
    @Default(false) bool locked,
    @Default('') String lockedBy,
  }) = _PanelFirewallPort;

  factory PanelFirewallPort.fromJson(Map<String, Object?> json) =>
      _$PanelFirewallPortFromJson(json);
}

/// [backend] is `ufw`, `firewalld`, or "" when neither runs on the server.
@freezed
abstract class PanelFirewall with _$PanelFirewall {
  const factory PanelFirewall({
    @Default('') String backend,
    @Default([]) List<PanelFirewallPort> ports,
  }) = _PanelFirewall;

  factory PanelFirewall.fromJson(Map<String, Object?> json) =>
      _$PanelFirewallFromJson(json);
}

@freezed
abstract class PanelNetworkBoost with _$PanelNetworkBoost {
  const factory PanelNetworkBoost({
    @Default(false) bool supported,
    @Default(false) bool on,
    @Default('') String congestion,
    @Default('') String qdisc,
  }) = _PanelNetworkBoost;

  factory PanelNetworkBoost.fromJson(Map<String, Object?> json) =>
      _$PanelNetworkBoostFromJson(json);
}

@freezed
abstract class PanelHostNetwork with _$PanelHostNetwork {
  const factory PanelHostNetwork({
    @Default(PanelFirewall()) PanelFirewall firewall,
    @Default(PanelNetworkBoost()) PanelNetworkBoost boost,
  }) = _PanelHostNetwork;

  factory PanelHostNetwork.fromJson(Map<String, Object?> json) =>
      _$PanelHostNetworkFromJson(json);
}

/// What to run in a terminal for each step; the panel never runs them.
@freezed
abstract class PanelCodingAgentCommands with _$PanelCodingAgentCommands {
  const factory PanelCodingAgentCommands({
    @Default('') String open,
    @Default('') String signIn,
    @Default('') String signOut,
    @Default('') String update,
  }) = _PanelCodingAgentCommands;

  factory PanelCodingAgentCommands.fromJson(Map<String, Object?> json) =>
      _$PanelCodingAgentCommandsFromJson(json);
}

/// [id] is `claude-code` or `codex`. [signedIn] is null when it would not say,
/// and [model] "" leaves the choice to the agent.
@freezed
abstract class PanelCodingAgent with _$PanelCodingAgent {
  const factory PanelCodingAgent({
    required String id,
    @Default(false) bool installed,
    @Default('') String version,
    bool? signedIn,
    @Default('') String account,
    @Default('') String plan,
    @Default('') String model,
    @Default([]) List<String> models,
    @Default(PanelCodingAgentCommands()) PanelCodingAgentCommands commands,
  }) = _PanelCodingAgent;

  factory PanelCodingAgent.fromJson(Map<String, Object?> json) =>
      _$PanelCodingAgentFromJson(json);
}

@freezed
abstract class PanelCodingAgents with _$PanelCodingAgents {
  const factory PanelCodingAgents({
    @Default(false) bool supported,
    @Default('') String reason,
    @Default([]) List<PanelCodingAgent> agents,
  }) = _PanelCodingAgents;

  factory PanelCodingAgents.fromJson(Map<String, Object?> json) =>
      _$PanelCodingAgentsFromJson(json);
}

@freezed
abstract class PanelGraphPoint with _$PanelGraphPoint {
  const factory PanelGraphPoint({@Default(0) double x, @Default(0) double y}) =
      _PanelGraphPoint;

  factory PanelGraphPoint.fromJson(Map<String, Object?> json) =>
      _$PanelGraphPointFromJson(json);
}

/// Shared with the web panel; ids are such as `line-3`, `exit-7`, `internet`.
@freezed
abstract class PanelGraphLayout with _$PanelGraphLayout {
  const factory PanelGraphLayout({
    @Default({}) Map<String, PanelGraphPoint> positions,
  }) = _PanelGraphLayout;

  factory PanelGraphLayout.fromJson(Map<String, Object?> json) =>
      _$PanelGraphLayoutFromJson(json);
}

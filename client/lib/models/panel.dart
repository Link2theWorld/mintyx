import 'package:freezed_annotation/freezed_annotation.dart';

part 'generated/panel.freezed.dart';
part 'generated/panel.g.dart';

enum PanelTransport { direct, ssh }

/// A Mintyx panel; its API token and SSH key live only in the system secret store.
@freezed
abstract class PanelServer with _$PanelServer {
  const factory PanelServer({
    required String id,
    required String name,
    @Default(PanelTransport.direct) PanelTransport transport,
    @Default('') String url,
    @Default('') String fingerprint,
    @Default('') String sshHost,
    @Default(22) int sshPort,
    @Default('') String sshUser,
    @Default('') String sshHostKey,
    @Default('') String panelAddress,
    @Default({}) Map<int, int> visitorProfiles,
    @Default('') String group,
  }) = _PanelServer;

  factory PanelServer.fromJson(Map<String, Object?> json) =>
      _$PanelServerFromJson(json);
}

extension PanelServerExt on PanelServer {
  bool get isSsh => transport == PanelTransport.ssh;

  bool get isPlainHttp =>
      !isSsh && (Uri.tryParse(url)?.isScheme('http') ?? false);

  bool get isPinned => isSsh ? sshHostKey.isNotEmpty : fingerprint.isNotEmpty;

  String get host => isSsh ? sshHost : (Uri.tryParse(url)?.host ?? url);
}

const panelRegions = ['jp', 'kr', 'hk', 'tw', 'sg', 'us', 'eu', 'other'];

@freezed
abstract class PanelSettings with _$PanelSettings {
  const factory PanelSettings({
    @Default('') String publicHost,
    @Default('') String subscriptionBaseUrl,
    @Default('') String timeZone,
    @Default('') String serverRegion,
  }) = _PanelSettings;

  factory PanelSettings.fromJson(Map<String, Object?> json) =>
      _$PanelSettingsFromJson(json);
}

/// The required fields are the ones every Mintyx panel sends; pairing takes
/// them as the sign that one answered.
@freezed
abstract class PanelStatus with _$PanelStatus {
  const factory PanelStatus({
    required int lineCount,
    required int clientCount,
    required int activeClientCount,
    required int totalUp,
    required int totalDown,
    DateTime? panelStartedAt,
  }) = _PanelStatus;

  factory PanelStatus.fromJson(Map<String, Object?> json) =>
      _$PanelStatusFromJson(json);
}

extension PanelStatusExt on PanelStatus {
  int get total => totalUp + totalDown;
}

@freezed
abstract class PanelProcess with _$PanelProcess {
  const factory PanelProcess({
    @Default(false) bool running,
    @Default(0) int pid,
    DateTime? startedAt,
    @Default('') String lastExit,
    @Default(0) int restarts,
    @Default('') String version,
    @Default(false) bool binaryFound,
  }) = _PanelProcess;

  factory PanelProcess.fromJson(Map<String, Object?> json) =>
      _$PanelProcessFromJson(json);
}

@freezed
abstract class PanelRtt with _$PanelRtt {
  const factory PanelRtt({
    @Default(false) bool xray,
    @Default(false) bool caddy,
    @Default(false) bool wanted,
    @Default([]) List<String> interfaces,
    @Default('') String problem,
    @Default('') String detail,
    @Default(0) int connections,
  }) = _PanelRtt;

  factory PanelRtt.fromJson(Map<String, Object?> json) =>
      _$PanelRttFromJson(json);
}

@freezed
abstract class PanelEngine with _$PanelEngine {
  const factory PanelEngine({
    @Default(false) bool running,
    @Default(false) bool binaryFound,
    @Default('') String version,
    @Default(0) int restarts,
    @Default(0) int recentRestarts,
    DateTime? startedAt,
    @Default(0) int pid,
    @Default('') String lastExit,
    PanelProcess? naive,
    PanelRtt? rtt,
  }) = _PanelEngine;

  factory PanelEngine.fromJson(Map<String, Object?> json) =>
      _$PanelEngineFromJson(json);
}

extension PanelEngineExt on PanelEngine {
  bool get canServeNaive => naive?.binaryFound ?? false;
}

abstract final class PanelProtocols {
  static const reality = 'vless-reality';
  static const xhttp = 'vless-xhttp';
  static const hysteria2 = 'hysteria2';
  static const naive = 'naive';
  static const forward = 'forward';
  static const shadowsocks = 'shadowsocks';

  static const all = [reality, xhttp, hysteria2, naive, forward];
}

/// [shortIds] and [serverNames] are every value clients may use; [shortId]
/// and [serverName] repeat the first of each. [privateKey] is write-only, and
/// [targetLineId] hands what REALITY does not recognise to a Naive line.
@freezed
abstract class PanelReality with _$PanelReality {
  const factory PanelReality({
    @Default('') String publicKey,
    @Default('') String shortId,
    @Default('') String serverName,
    @Default([]) List<String> shortIds,
    @Default([]) List<String> serverNames,
    @Default('') String target,
    @JsonKey(includeIfNull: false) int? targetLineId,
    @JsonKey(includeIfNull: false) String? privateKey,
  }) = _PanelReality;

  factory PanelReality.fromJson(Map<String, Object?> json) =>
      _$PanelRealityFromJson(json);
}

@freezed
abstract class PanelXhttp with _$PanelXhttp {
  const factory PanelXhttp({
    @Default('') String path,
    @Default('') String domain,
    @Default('tls') String security,
    @Default('') String certFile,
    @Default('') String keyFile,
  }) = _PanelXhttp;

  factory PanelXhttp.fromJson(Map<String, Object?> json) =>
      _$PanelXhttpFromJson(json);
}

/// [autoCert] has the panel get and renew the certificate for [domain]; null
/// from a panel that cannot, and then left out of a save.
@freezed
abstract class PanelHysteria2 with _$PanelHysteria2 {
  const factory PanelHysteria2({
    @Default('') String domain,
    @Default('') String certFile,
    @Default('') String keyFile,
    @Default('') String obfsPassword,
    @JsonKey(includeIfNull: false) bool? autoCert,
  }) = _PanelHysteria2;

  factory PanelHysteria2.fromJson(Map<String, Object?> json) =>
      _$PanelHysteria2FromJson(json);
}

/// [frontLineId] is the REALITY line that hands this one its connections;
/// [autoCert] is as for [PanelHysteria2].
@freezed
abstract class PanelNaive with _$PanelNaive {
  const factory PanelNaive({
    @Default('') String domain,
    @Default('') String certFile,
    @Default('') String keyFile,
    @Default('') String cover,
    @JsonKey(includeIfNull: false) bool? autoCert,
    @JsonKey(includeIfNull: false) int? frontLineId,
  }) = _PanelNaive;

  factory PanelNaive.fromJson(Map<String, Object?> json) =>
      _$PanelNaiveFromJson(json);
}

@freezed
abstract class PanelForward with _$PanelForward {
  const factory PanelForward({
    @Default('') String host,
    @Default(0) int port,
    @Default('tcp') String network,
    @Default([]) List<String> sources,
  }) = _PanelForward;

  factory PanelForward.fromJson(Map<String, Object?> json) =>
      _$PanelForwardFromJson(json);
}

/// [matchRtt] is null from a panel that cannot, and then left out of a save.
@freezed
abstract class PanelShadowsocks with _$PanelShadowsocks {
  const factory PanelShadowsocks({
    @Default('') String method,
    @JsonKey(includeIfNull: false) bool? matchRtt,
  }) = _PanelShadowsocks;

  factory PanelShadowsocks.fromJson(Map<String, Object?> json) =>
      _$PanelShadowsocksFromJson(json);
}

/// [exitId] is read-only, null for straight out. [firewall] is `open`,
/// `closed`, `unknown` or "" when the panel left it out.
@freezed
abstract class PanelLine with _$PanelLine {
  const factory PanelLine({
    required int id,
    @Default('') String name,
    @Default('') String protocol,
    @Default(0) int port,
    @Default(true) bool enabled,
    @Default('') String host,
    @Default('') String listen,
    DateTime? createdAt,
    int? exitId,
    @Default('') String firewall,
    PanelReality? reality,
    PanelXhttp? xhttp,
    PanelHysteria2? hysteria2,
    PanelNaive? naive,
    PanelForward? forward,
    PanelShadowsocks? shadowsocks,
  }) = _PanelLine;

  factory PanelLine.fromJson(Map<String, Object?> json) =>
      _$PanelLineFromJson(json);
}

@freezed
abstract class PanelLineInput with _$PanelLineInput {
  @JsonSerializable(explicitToJson: true)
  const factory PanelLineInput({
    @Default('') String name,
    required String protocol,
    @Default(0) int port,
    @Default(true) bool enabled,
    @Default('') String host,
    @Default('') String listen,
    @JsonKey(includeIfNull: false) PanelReality? reality,
    @JsonKey(includeIfNull: false) PanelXhttp? xhttp,
    @JsonKey(includeIfNull: false) PanelHysteria2? hysteria2,
    @JsonKey(includeIfNull: false) PanelNaive? naive,
    @JsonKey(includeIfNull: false) PanelForward? forward,
    @JsonKey(includeIfNull: false) PanelShadowsocks? shadowsocks,
  }) = _PanelLineInput;

  factory PanelLineInput.fromJson(Map<String, Object?> json) =>
      _$PanelLineInputFromJson(json);
}

extension PanelLineInputExt on PanelLineInput {
  PanelLineInput get onlyOwnBlock => PanelLineInput(
    name: name,
    protocol: protocol,
    port: port,
    enabled: enabled,
    host: host,
    listen: listen,
    reality: protocol == PanelProtocols.reality ? reality : null,
    xhttp: protocol == PanelProtocols.xhttp ? xhttp : null,
    hysteria2: protocol == PanelProtocols.hysteria2 ? hysteria2 : null,
    naive: protocol == PanelProtocols.naive
        ? naive?.copyWith(frontLineId: null)
        : null,
    forward: protocol == PanelProtocols.forward ? forward : null,
    shadowsocks: protocol == PanelProtocols.shadowsocks ? shadowsocks : null,
  );
}

extension PanelLineExt on PanelLine {
  bool get isForward => protocol == PanelProtocols.forward;

  String get network => switch (protocol) {
    PanelProtocols.hysteria2 => 'udp',
    PanelProtocols.forward => forward?.network ?? 'tcp',
    _ => 'tcp',
  };

  PanelLineInput toInput() => PanelLineInput(
    name: name,
    protocol: protocol,
    port: port,
    enabled: enabled,
    host: host,
    listen: listen,
    reality: reality,
    xhttp: xhttp,
    hysteria2: hysteria2,
    naive: naive,
    forward: forward,
    shadowsocks: shadowsocks,
  ).onlyOwnBlock;
}

/// What a line save answers besides the line: the CDN a new Naive cover site
/// sits behind, "" for one not named, null when it is not behind one.
@freezed
abstract class PanelLineSaved with _$PanelLineSaved {
  const factory PanelLineSaved({required PanelLine line, String? coverCdn}) =
      _PanelLineSaved;
}

Object? _readReportsLastActive(Map<dynamic, dynamic> json, String key) =>
    json.containsKey('lastActiveAt');

/// A panel `client`; [disabled] is empty, `manual`, `quota` or `expired`.
/// A null [lastActiveAt] means never seen only with [reportsLastActive].
@freezed
abstract class PanelVisitor with _$PanelVisitor {
  const factory PanelVisitor({
    required int id,
    @Default('') String name,
    @Default('') String disabled,
    @Default(0) int quotaBytes,
    DateTime? expiresAt,
    @Default(0) int usedUp,
    @Default(0) int usedDown,
    DateTime? createdAt,
    @Default(0) int quotaResetDay,
    DateTime? nextResetAt,
    int? exitId,
    @Default(false) bool hasHy2Secret,
    List<int>? lineIds,
    DateTime? lastActiveAt,
    @Default(false)
    @JsonKey(readValue: _readReportsLastActive, includeToJson: false)
    bool reportsLastActive,
  }) = _PanelVisitor;

  factory PanelVisitor.fromJson(Map<String, Object?> json) =>
      _$PanelVisitorFromJson(json);
}

extension PanelVisitorExt on PanelVisitor {
  bool get isEnabled => disabled.isEmpty;

  bool get canToggle => disabled.isEmpty || disabled == 'manual';

  int get used => usedUp + usedDown;

  PanelVisitorInput toInput() => PanelVisitorInput(
    name: name,
    quotaBytes: quotaBytes,
    expiresAt: expiresAt,
    quotaResetDay: quotaResetDay,
    exitId: exitId,
    lineIds: lineIds,
  );
}

/// PUT replaces the visitor: [exitId] null hands its traffic back to each
/// line's exit and [lineIds] null puts it on every line. [secret] left null
/// keeps the visitor's UUID; [hy2Secret] null keeps it and "" drops it.
@freezed
abstract class PanelVisitorInput with _$PanelVisitorInput {
  const factory PanelVisitorInput({
    @Default('') String name,
    @Default(0) int quotaBytes,
    @JsonKey(toJson: panelTimeToJson) DateTime? expiresAt,
    @Default(0) int quotaResetDay,
    int? exitId,
    List<int>? lineIds,
    @JsonKey(includeIfNull: false) String? secret,
    @JsonKey(includeIfNull: false) String? hy2Secret,
  }) = _PanelVisitorInput;

  factory PanelVisitorInput.fromJson(Map<String, Object?> json) =>
      _$PanelVisitorInputFromJson(json);
}

String? panelTimeToJson(DateTime? time) => time?.toUtc().toIso8601String();

@freezed
abstract class PanelOmittedLine with _$PanelOmittedLine {
  const factory PanelOmittedLine({
    @Default(0) int lineId,
    @Default('') String lineName,
    @Default('') String reason,
  }) = _PanelOmittedLine;

  factory PanelOmittedLine.fromJson(Map<String, Object?> json) =>
      _$PanelOmittedLineFromJson(json);
}

@freezed
abstract class PanelShareSubscription with _$PanelShareSubscription {
  const factory PanelShareSubscription({
    @Default('') String format,
    @Default('') String url,
    @Default([]) List<PanelOmittedLine> omitted,
  }) = _PanelShareSubscription;

  factory PanelShareSubscription.fromJson(Map<String, Object?> json) =>
      _$PanelShareSubscriptionFromJson(json);
}

@freezed
abstract class PanelShareLink with _$PanelShareLink {
  const factory PanelShareLink({
    @Default(0) int lineId,
    @Default('') String lineName,
    @Default('') String uri,
  }) = _PanelShareLink;

  factory PanelShareLink.fromJson(Map<String, Object?> json) =>
      _$PanelShareLinkFromJson(json);
}

@freezed
abstract class PanelShare with _$PanelShare {
  const factory PanelShare({
    @Default([]) List<PanelShareSubscription> subscriptions,
    @Default([]) List<PanelShareLink> links,
  }) = _PanelShare;

  factory PanelShare.fromJson(Map<String, Object?> json) =>
      _$PanelShareFromJson(json);
}

@freezed
abstract class PanelHostDisk with _$PanelHostDisk {
  const factory PanelHostDisk({
    @Default('') String mount,
    @Default(0) int total,
    @Default(0) int free,
  }) = _PanelHostDisk;

  factory PanelHostDisk.fromJson(Map<String, Object?> json) =>
      _$PanelHostDiskFromJson(json);
}

@freezed
abstract class PanelHostIssue with _$PanelHostIssue {
  const factory PanelHostIssue({
    @Default('') String kind,
    @Default('ok') String level,
    @Default('') String target,
  }) = _PanelHostIssue;

  factory PanelHostIssue.fromJson(Map<String, Object?> json) =>
      _$PanelHostIssueFromJson(json);
}

/// GET /api/host/health; a reading the panel could not take is null.
@freezed
abstract class PanelHostHealth with _$PanelHostHealth {
  const factory PanelHostHealth({
    int? uptimeSec,
    List<double>? load,
    int? cpus,
    int? memTotal,
    int? memAvailable,
    int? swapTotal,
    int? swapFree,
    @Default([]) List<PanelHostDisk> disks,
    @Default('ok') String level,
    @Default([]) List<PanelHostIssue> issues,
  }) = _PanelHostHealth;

  factory PanelHostHealth.fromJson(Map<String, Object?> json) =>
      _$PanelHostHealthFromJson(json);
}

/// A panel's status and engine, with when it gave them.
typedef PanelOverview = ({
  PanelStatus status,
  PanelEngine engine,
  DateTime answeredAt,
});

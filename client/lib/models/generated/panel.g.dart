// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../panel.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PanelServer _$PanelServerFromJson(Map<String, dynamic> json) => _PanelServer(
  id: json['id'] as String,
  name: json['name'] as String,
  transport:
      $enumDecodeNullable(_$PanelTransportEnumMap, json['transport']) ??
      PanelTransport.direct,
  url: json['url'] as String? ?? '',
  fingerprint: json['fingerprint'] as String? ?? '',
  sshHost: json['sshHost'] as String? ?? '',
  sshPort: (json['sshPort'] as num?)?.toInt() ?? 22,
  sshUser: json['sshUser'] as String? ?? '',
  sshHostKey: json['sshHostKey'] as String? ?? '',
  panelAddress: json['panelAddress'] as String? ?? '',
  visitorProfiles:
      (json['visitorProfiles'] as Map<String, dynamic>?)?.map(
        (k, e) => MapEntry(int.parse(k), (e as num).toInt()),
      ) ??
      const {},
  group: json['group'] as String? ?? '',
);

Map<String, dynamic> _$PanelServerToJson(_PanelServer instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'transport': _$PanelTransportEnumMap[instance.transport]!,
      'url': instance.url,
      'fingerprint': instance.fingerprint,
      'sshHost': instance.sshHost,
      'sshPort': instance.sshPort,
      'sshUser': instance.sshUser,
      'sshHostKey': instance.sshHostKey,
      'panelAddress': instance.panelAddress,
      'visitorProfiles': instance.visitorProfiles.map(
        (k, e) => MapEntry(k.toString(), e),
      ),
      'group': instance.group,
    };

const _$PanelTransportEnumMap = {
  PanelTransport.direct: 'direct',
  PanelTransport.ssh: 'ssh',
};

_PanelSettings _$PanelSettingsFromJson(Map<String, dynamic> json) =>
    _PanelSettings(
      publicHost: json['publicHost'] as String? ?? '',
      subscriptionBaseUrl: json['subscriptionBaseUrl'] as String? ?? '',
      timeZone: json['timeZone'] as String? ?? '',
      serverRegion: json['serverRegion'] as String? ?? '',
    );

Map<String, dynamic> _$PanelSettingsToJson(_PanelSettings instance) =>
    <String, dynamic>{
      'publicHost': instance.publicHost,
      'subscriptionBaseUrl': instance.subscriptionBaseUrl,
      'timeZone': instance.timeZone,
      'serverRegion': instance.serverRegion,
    };

_PanelStatus _$PanelStatusFromJson(Map<String, dynamic> json) => _PanelStatus(
  lineCount: (json['lineCount'] as num).toInt(),
  clientCount: (json['clientCount'] as num).toInt(),
  activeClientCount: (json['activeClientCount'] as num).toInt(),
  totalUp: (json['totalUp'] as num).toInt(),
  totalDown: (json['totalDown'] as num).toInt(),
  panelStartedAt: json['panelStartedAt'] == null
      ? null
      : DateTime.parse(json['panelStartedAt'] as String),
);

Map<String, dynamic> _$PanelStatusToJson(_PanelStatus instance) =>
    <String, dynamic>{
      'lineCount': instance.lineCount,
      'clientCount': instance.clientCount,
      'activeClientCount': instance.activeClientCount,
      'totalUp': instance.totalUp,
      'totalDown': instance.totalDown,
      'panelStartedAt': instance.panelStartedAt?.toIso8601String(),
    };

_PanelProcess _$PanelProcessFromJson(Map<String, dynamic> json) =>
    _PanelProcess(
      running: json['running'] as bool? ?? false,
      pid: (json['pid'] as num?)?.toInt() ?? 0,
      startedAt: json['startedAt'] == null
          ? null
          : DateTime.parse(json['startedAt'] as String),
      lastExit: json['lastExit'] as String? ?? '',
      restarts: (json['restarts'] as num?)?.toInt() ?? 0,
      version: json['version'] as String? ?? '',
      binaryFound: json['binaryFound'] as bool? ?? false,
    );

Map<String, dynamic> _$PanelProcessToJson(_PanelProcess instance) =>
    <String, dynamic>{
      'running': instance.running,
      'pid': instance.pid,
      'startedAt': instance.startedAt?.toIso8601String(),
      'lastExit': instance.lastExit,
      'restarts': instance.restarts,
      'version': instance.version,
      'binaryFound': instance.binaryFound,
    };

_PanelRtt _$PanelRttFromJson(Map<String, dynamic> json) => _PanelRtt(
  xray: json['xray'] as bool? ?? false,
  caddy: json['caddy'] as bool? ?? false,
  wanted: json['wanted'] as bool? ?? false,
  interfaces:
      (json['interfaces'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  problem: json['problem'] as String? ?? '',
  detail: json['detail'] as String? ?? '',
  connections: (json['connections'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$PanelRttToJson(_PanelRtt instance) => <String, dynamic>{
  'xray': instance.xray,
  'caddy': instance.caddy,
  'wanted': instance.wanted,
  'interfaces': instance.interfaces,
  'problem': instance.problem,
  'detail': instance.detail,
  'connections': instance.connections,
};

_PanelEngine _$PanelEngineFromJson(Map<String, dynamic> json) => _PanelEngine(
  running: json['running'] as bool? ?? false,
  binaryFound: json['binaryFound'] as bool? ?? false,
  version: json['version'] as String? ?? '',
  restarts: (json['restarts'] as num?)?.toInt() ?? 0,
  recentRestarts: (json['recentRestarts'] as num?)?.toInt() ?? 0,
  startedAt: json['startedAt'] == null
      ? null
      : DateTime.parse(json['startedAt'] as String),
  pid: (json['pid'] as num?)?.toInt() ?? 0,
  lastExit: json['lastExit'] as String? ?? '',
  naive: json['naive'] == null
      ? null
      : PanelProcess.fromJson(json['naive'] as Map<String, dynamic>),
  rtt: json['rtt'] == null
      ? null
      : PanelRtt.fromJson(json['rtt'] as Map<String, dynamic>),
);

Map<String, dynamic> _$PanelEngineToJson(_PanelEngine instance) =>
    <String, dynamic>{
      'running': instance.running,
      'binaryFound': instance.binaryFound,
      'version': instance.version,
      'restarts': instance.restarts,
      'recentRestarts': instance.recentRestarts,
      'startedAt': instance.startedAt?.toIso8601String(),
      'pid': instance.pid,
      'lastExit': instance.lastExit,
      'naive': instance.naive,
      'rtt': instance.rtt,
    };

_PanelReality _$PanelRealityFromJson(Map<String, dynamic> json) =>
    _PanelReality(
      publicKey: json['publicKey'] as String? ?? '',
      shortId: json['shortId'] as String? ?? '',
      serverName: json['serverName'] as String? ?? '',
      shortIds:
          (json['shortIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      serverNames:
          (json['serverNames'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      target: json['target'] as String? ?? '',
      targetLineId: (json['targetLineId'] as num?)?.toInt(),
      privateKey: json['privateKey'] as String?,
    );

Map<String, dynamic> _$PanelRealityToJson(_PanelReality instance) =>
    <String, dynamic>{
      'publicKey': instance.publicKey,
      'shortId': instance.shortId,
      'serverName': instance.serverName,
      'shortIds': instance.shortIds,
      'serverNames': instance.serverNames,
      'target': instance.target,
      'targetLineId': ?instance.targetLineId,
      'privateKey': ?instance.privateKey,
    };

_PanelXhttp _$PanelXhttpFromJson(Map<String, dynamic> json) => _PanelXhttp(
  path: json['path'] as String? ?? '',
  domain: json['domain'] as String? ?? '',
  security: json['security'] as String? ?? 'tls',
  certFile: json['certFile'] as String? ?? '',
  keyFile: json['keyFile'] as String? ?? '',
);

Map<String, dynamic> _$PanelXhttpToJson(_PanelXhttp instance) =>
    <String, dynamic>{
      'path': instance.path,
      'domain': instance.domain,
      'security': instance.security,
      'certFile': instance.certFile,
      'keyFile': instance.keyFile,
    };

_PanelHysteria2 _$PanelHysteria2FromJson(Map<String, dynamic> json) =>
    _PanelHysteria2(
      domain: json['domain'] as String? ?? '',
      certFile: json['certFile'] as String? ?? '',
      keyFile: json['keyFile'] as String? ?? '',
      obfsPassword: json['obfsPassword'] as String? ?? '',
      autoCert: json['autoCert'] as bool?,
    );

Map<String, dynamic> _$PanelHysteria2ToJson(_PanelHysteria2 instance) =>
    <String, dynamic>{
      'domain': instance.domain,
      'certFile': instance.certFile,
      'keyFile': instance.keyFile,
      'obfsPassword': instance.obfsPassword,
      'autoCert': ?instance.autoCert,
    };

_PanelNaive _$PanelNaiveFromJson(Map<String, dynamic> json) => _PanelNaive(
  domain: json['domain'] as String? ?? '',
  certFile: json['certFile'] as String? ?? '',
  keyFile: json['keyFile'] as String? ?? '',
  cover: json['cover'] as String? ?? '',
  autoCert: json['autoCert'] as bool?,
  frontLineId: (json['frontLineId'] as num?)?.toInt(),
);

Map<String, dynamic> _$PanelNaiveToJson(_PanelNaive instance) =>
    <String, dynamic>{
      'domain': instance.domain,
      'certFile': instance.certFile,
      'keyFile': instance.keyFile,
      'cover': instance.cover,
      'autoCert': ?instance.autoCert,
      'frontLineId': ?instance.frontLineId,
    };

_PanelForward _$PanelForwardFromJson(Map<String, dynamic> json) =>
    _PanelForward(
      host: json['host'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 0,
      network: json['network'] as String? ?? 'tcp',
      sources:
          (json['sources'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );

Map<String, dynamic> _$PanelForwardToJson(_PanelForward instance) =>
    <String, dynamic>{
      'host': instance.host,
      'port': instance.port,
      'network': instance.network,
      'sources': instance.sources,
    };

_PanelShadowsocks _$PanelShadowsocksFromJson(Map<String, dynamic> json) =>
    _PanelShadowsocks(
      method: json['method'] as String? ?? '',
      matchRtt: json['matchRtt'] as bool?,
    );

Map<String, dynamic> _$PanelShadowsocksToJson(_PanelShadowsocks instance) =>
    <String, dynamic>{
      'method': instance.method,
      'matchRtt': ?instance.matchRtt,
    };

_PanelLine _$PanelLineFromJson(Map<String, dynamic> json) => _PanelLine(
  id: (json['id'] as num).toInt(),
  name: json['name'] as String? ?? '',
  protocol: json['protocol'] as String? ?? '',
  port: (json['port'] as num?)?.toInt() ?? 0,
  enabled: json['enabled'] as bool? ?? true,
  host: json['host'] as String? ?? '',
  listen: json['listen'] as String? ?? '',
  createdAt: json['createdAt'] == null
      ? null
      : DateTime.parse(json['createdAt'] as String),
  exitId: (json['exitId'] as num?)?.toInt(),
  firewall: json['firewall'] as String? ?? '',
  reality: json['reality'] == null
      ? null
      : PanelReality.fromJson(json['reality'] as Map<String, dynamic>),
  xhttp: json['xhttp'] == null
      ? null
      : PanelXhttp.fromJson(json['xhttp'] as Map<String, dynamic>),
  hysteria2: json['hysteria2'] == null
      ? null
      : PanelHysteria2.fromJson(json['hysteria2'] as Map<String, dynamic>),
  naive: json['naive'] == null
      ? null
      : PanelNaive.fromJson(json['naive'] as Map<String, dynamic>),
  forward: json['forward'] == null
      ? null
      : PanelForward.fromJson(json['forward'] as Map<String, dynamic>),
  shadowsocks: json['shadowsocks'] == null
      ? null
      : PanelShadowsocks.fromJson(json['shadowsocks'] as Map<String, dynamic>),
);

Map<String, dynamic> _$PanelLineToJson(_PanelLine instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'protocol': instance.protocol,
      'port': instance.port,
      'enabled': instance.enabled,
      'host': instance.host,
      'listen': instance.listen,
      'createdAt': instance.createdAt?.toIso8601String(),
      'exitId': instance.exitId,
      'firewall': instance.firewall,
      'reality': instance.reality,
      'xhttp': instance.xhttp,
      'hysteria2': instance.hysteria2,
      'naive': instance.naive,
      'forward': instance.forward,
      'shadowsocks': instance.shadowsocks,
    };

_PanelLineInput _$PanelLineInputFromJson(Map<String, dynamic> json) =>
    _PanelLineInput(
      name: json['name'] as String? ?? '',
      protocol: json['protocol'] as String,
      port: (json['port'] as num?)?.toInt() ?? 0,
      enabled: json['enabled'] as bool? ?? true,
      host: json['host'] as String? ?? '',
      listen: json['listen'] as String? ?? '',
      reality: json['reality'] == null
          ? null
          : PanelReality.fromJson(json['reality'] as Map<String, dynamic>),
      xhttp: json['xhttp'] == null
          ? null
          : PanelXhttp.fromJson(json['xhttp'] as Map<String, dynamic>),
      hysteria2: json['hysteria2'] == null
          ? null
          : PanelHysteria2.fromJson(json['hysteria2'] as Map<String, dynamic>),
      naive: json['naive'] == null
          ? null
          : PanelNaive.fromJson(json['naive'] as Map<String, dynamic>),
      forward: json['forward'] == null
          ? null
          : PanelForward.fromJson(json['forward'] as Map<String, dynamic>),
      shadowsocks: json['shadowsocks'] == null
          ? null
          : PanelShadowsocks.fromJson(
              json['shadowsocks'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$PanelLineInputToJson(_PanelLineInput instance) =>
    <String, dynamic>{
      'name': instance.name,
      'protocol': instance.protocol,
      'port': instance.port,
      'enabled': instance.enabled,
      'host': instance.host,
      'listen': instance.listen,
      'reality': ?instance.reality?.toJson(),
      'xhttp': ?instance.xhttp?.toJson(),
      'hysteria2': ?instance.hysteria2?.toJson(),
      'naive': ?instance.naive?.toJson(),
      'forward': ?instance.forward?.toJson(),
      'shadowsocks': ?instance.shadowsocks?.toJson(),
    };

_PanelVisitor _$PanelVisitorFromJson(Map<String, dynamic> json) =>
    _PanelVisitor(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String? ?? '',
      disabled: json['disabled'] as String? ?? '',
      quotaBytes: (json['quotaBytes'] as num?)?.toInt() ?? 0,
      expiresAt: json['expiresAt'] == null
          ? null
          : DateTime.parse(json['expiresAt'] as String),
      usedUp: (json['usedUp'] as num?)?.toInt() ?? 0,
      usedDown: (json['usedDown'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.parse(json['createdAt'] as String),
      quotaResetDay: (json['quotaResetDay'] as num?)?.toInt() ?? 0,
      nextResetAt: json['nextResetAt'] == null
          ? null
          : DateTime.parse(json['nextResetAt'] as String),
      exitId: (json['exitId'] as num?)?.toInt(),
      hasHy2Secret: json['hasHy2Secret'] as bool? ?? false,
      lineIds: (json['lineIds'] as List<dynamic>?)
          ?.map((e) => (e as num).toInt())
          .toList(),
      lastActiveAt: json['lastActiveAt'] == null
          ? null
          : DateTime.parse(json['lastActiveAt'] as String),
      reportsLastActive:
          _readReportsLastActive(json, 'reportsLastActive') as bool? ?? false,
    );

Map<String, dynamic> _$PanelVisitorToJson(_PanelVisitor instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'disabled': instance.disabled,
      'quotaBytes': instance.quotaBytes,
      'expiresAt': instance.expiresAt?.toIso8601String(),
      'usedUp': instance.usedUp,
      'usedDown': instance.usedDown,
      'createdAt': instance.createdAt?.toIso8601String(),
      'quotaResetDay': instance.quotaResetDay,
      'nextResetAt': instance.nextResetAt?.toIso8601String(),
      'exitId': instance.exitId,
      'hasHy2Secret': instance.hasHy2Secret,
      'lineIds': instance.lineIds,
      'lastActiveAt': instance.lastActiveAt?.toIso8601String(),
    };

_PanelVisitorInput _$PanelVisitorInputFromJson(Map<String, dynamic> json) =>
    _PanelVisitorInput(
      name: json['name'] as String? ?? '',
      quotaBytes: (json['quotaBytes'] as num?)?.toInt() ?? 0,
      expiresAt: json['expiresAt'] == null
          ? null
          : DateTime.parse(json['expiresAt'] as String),
      quotaResetDay: (json['quotaResetDay'] as num?)?.toInt() ?? 0,
      exitId: (json['exitId'] as num?)?.toInt(),
      lineIds: (json['lineIds'] as List<dynamic>?)
          ?.map((e) => (e as num).toInt())
          .toList(),
      secret: json['secret'] as String?,
      hy2Secret: json['hy2Secret'] as String?,
    );

Map<String, dynamic> _$PanelVisitorInputToJson(_PanelVisitorInput instance) =>
    <String, dynamic>{
      'name': instance.name,
      'quotaBytes': instance.quotaBytes,
      'expiresAt': panelTimeToJson(instance.expiresAt),
      'quotaResetDay': instance.quotaResetDay,
      'exitId': instance.exitId,
      'lineIds': instance.lineIds,
      'secret': ?instance.secret,
      'hy2Secret': ?instance.hy2Secret,
    };

_PanelOmittedLine _$PanelOmittedLineFromJson(Map<String, dynamic> json) =>
    _PanelOmittedLine(
      lineId: (json['lineId'] as num?)?.toInt() ?? 0,
      lineName: json['lineName'] as String? ?? '',
      reason: json['reason'] as String? ?? '',
    );

Map<String, dynamic> _$PanelOmittedLineToJson(_PanelOmittedLine instance) =>
    <String, dynamic>{
      'lineId': instance.lineId,
      'lineName': instance.lineName,
      'reason': instance.reason,
    };

_PanelShareSubscription _$PanelShareSubscriptionFromJson(
  Map<String, dynamic> json,
) => _PanelShareSubscription(
  format: json['format'] as String? ?? '',
  url: json['url'] as String? ?? '',
  omitted:
      (json['omitted'] as List<dynamic>?)
          ?.map((e) => PanelOmittedLine.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$PanelShareSubscriptionToJson(
  _PanelShareSubscription instance,
) => <String, dynamic>{
  'format': instance.format,
  'url': instance.url,
  'omitted': instance.omitted,
};

_PanelShareLink _$PanelShareLinkFromJson(Map<String, dynamic> json) =>
    _PanelShareLink(
      lineId: (json['lineId'] as num?)?.toInt() ?? 0,
      lineName: json['lineName'] as String? ?? '',
      uri: json['uri'] as String? ?? '',
    );

Map<String, dynamic> _$PanelShareLinkToJson(_PanelShareLink instance) =>
    <String, dynamic>{
      'lineId': instance.lineId,
      'lineName': instance.lineName,
      'uri': instance.uri,
    };

_PanelShare _$PanelShareFromJson(Map<String, dynamic> json) => _PanelShare(
  subscriptions:
      (json['subscriptions'] as List<dynamic>?)
          ?.map(
            (e) => PanelShareSubscription.fromJson(e as Map<String, dynamic>),
          )
          .toList() ??
      const [],
  links:
      (json['links'] as List<dynamic>?)
          ?.map((e) => PanelShareLink.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$PanelShareToJson(_PanelShare instance) =>
    <String, dynamic>{
      'subscriptions': instance.subscriptions,
      'links': instance.links,
    };

_PanelHostDisk _$PanelHostDiskFromJson(Map<String, dynamic> json) =>
    _PanelHostDisk(
      mount: json['mount'] as String? ?? '',
      total: (json['total'] as num?)?.toInt() ?? 0,
      free: (json['free'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$PanelHostDiskToJson(_PanelHostDisk instance) =>
    <String, dynamic>{
      'mount': instance.mount,
      'total': instance.total,
      'free': instance.free,
    };

_PanelHostIssue _$PanelHostIssueFromJson(Map<String, dynamic> json) =>
    _PanelHostIssue(
      kind: json['kind'] as String? ?? '',
      level: json['level'] as String? ?? 'ok',
      target: json['target'] as String? ?? '',
    );

Map<String, dynamic> _$PanelHostIssueToJson(_PanelHostIssue instance) =>
    <String, dynamic>{
      'kind': instance.kind,
      'level': instance.level,
      'target': instance.target,
    };

_PanelHostHealth _$PanelHostHealthFromJson(Map<String, dynamic> json) =>
    _PanelHostHealth(
      uptimeSec: (json['uptimeSec'] as num?)?.toInt(),
      load: (json['load'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList(),
      cpus: (json['cpus'] as num?)?.toInt(),
      memTotal: (json['memTotal'] as num?)?.toInt(),
      memAvailable: (json['memAvailable'] as num?)?.toInt(),
      swapTotal: (json['swapTotal'] as num?)?.toInt(),
      swapFree: (json['swapFree'] as num?)?.toInt(),
      disks:
          (json['disks'] as List<dynamic>?)
              ?.map((e) => PanelHostDisk.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      level: json['level'] as String? ?? 'ok',
      issues:
          (json['issues'] as List<dynamic>?)
              ?.map((e) => PanelHostIssue.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

Map<String, dynamic> _$PanelHostHealthToJson(_PanelHostHealth instance) =>
    <String, dynamic>{
      'uptimeSec': instance.uptimeSec,
      'load': instance.load,
      'cpus': instance.cpus,
      'memTotal': instance.memTotal,
      'memAvailable': instance.memAvailable,
      'swapTotal': instance.swapTotal,
      'swapFree': instance.swapFree,
      'disks': instance.disks,
      'level': instance.level,
      'issues': instance.issues,
    };

// GENERATED CODE - DO NOT MODIFY BY HAND

part of '../panel_desk.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PanelDockerPort _$PanelDockerPortFromJson(Map<String, dynamic> json) =>
    _PanelDockerPort(
      address: json['address'] as String? ?? '',
      host: (json['host'] as num?)?.toInt() ?? 0,
      container: (json['container'] as num?)?.toInt() ?? 0,
      proto: json['proto'] as String? ?? 'tcp',
    );

Map<String, dynamic> _$PanelDockerPortToJson(_PanelDockerPort instance) =>
    <String, dynamic>{
      'address': instance.address,
      'host': instance.host,
      'container': instance.container,
      'proto': instance.proto,
    };

_PanelDockerContainer _$PanelDockerContainerFromJson(
  Map<String, dynamic> json,
) => _PanelDockerContainer(
  id: json['id'] as String,
  name: json['name'] as String? ?? '',
  image: json['image'] as String? ?? '',
  state: json['state'] as String? ?? '',
  status: json['status'] as String? ?? '',
  health: json['health'] as String? ?? '',
  ports:
      (json['ports'] as List<dynamic>?)
          ?.map((e) => PanelDockerPort.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  project: json['project'] as String? ?? '',
  createdAt: json['createdAt'] == null
      ? null
      : DateTime.parse(json['createdAt'] as String),
);

Map<String, dynamic> _$PanelDockerContainerToJson(
  _PanelDockerContainer instance,
) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'image': instance.image,
  'state': instance.state,
  'status': instance.status,
  'health': instance.health,
  'ports': instance.ports,
  'project': instance.project,
  'createdAt': instance.createdAt?.toIso8601String(),
};

_PanelDockerImage _$PanelDockerImageFromJson(Map<String, dynamic> json) =>
    _PanelDockerImage(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.parse(json['createdAt'] as String),
      containers: (json['containers'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$PanelDockerImageToJson(_PanelDockerImage instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'size': instance.size,
      'createdAt': instance.createdAt?.toIso8601String(),
      'containers': instance.containers,
    };

_PanelDockerUsage _$PanelDockerUsageFromJson(Map<String, dynamic> json) =>
    _PanelDockerUsage(
      kind: json['kind'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
      reclaimable: (json['reclaimable'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$PanelDockerUsageToJson(_PanelDockerUsage instance) =>
    <String, dynamic>{
      'kind': instance.kind,
      'size': instance.size,
      'reclaimable': instance.reclaimable,
    };

_PanelDocker _$PanelDockerFromJson(Map<String, dynamic> json) => _PanelDocker(
  supported: json['supported'] as bool? ?? false,
  reason: json['reason'] as String? ?? '',
  installed: json['installed'] as bool? ?? false,
  running: json['running'] as bool? ?? false,
  version: json['version'] as String? ?? '',
  containers:
      (json['containers'] as List<dynamic>?)
          ?.map((e) => PanelDockerContainer.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  images:
      (json['images'] as List<dynamic>?)
          ?.map((e) => PanelDockerImage.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  usage:
      (json['usage'] as List<dynamic>?)
          ?.map((e) => PanelDockerUsage.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$PanelDockerToJson(_PanelDocker instance) =>
    <String, dynamic>{
      'supported': instance.supported,
      'reason': instance.reason,
      'installed': instance.installed,
      'running': instance.running,
      'version': instance.version,
      'containers': instance.containers,
      'images': instance.images,
      'usage': instance.usage,
    };

_PanelDockerStats _$PanelDockerStatsFromJson(Map<String, dynamic> json) =>
    _PanelDockerStats(
      id: json['id'] as String,
      cpuPercent: (json['cpuPercent'] as num?)?.toDouble() ?? 0,
      memUsed: (json['memUsed'] as num?)?.toInt() ?? 0,
      memLimit: (json['memLimit'] as num?)?.toInt() ?? 0,
      netRx: (json['netRx'] as num?)?.toInt() ?? 0,
      netTx: (json['netTx'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$PanelDockerStatsToJson(_PanelDockerStats instance) =>
    <String, dynamic>{
      'id': instance.id,
      'cpuPercent': instance.cpuPercent,
      'memUsed': instance.memUsed,
      'memLimit': instance.memLimit,
      'netRx': instance.netRx,
      'netTx': instance.netTx,
    };

_PanelSite _$PanelSiteFromJson(Map<String, dynamic> json) => _PanelSite(
  id: json['id'] as String? ?? '',
  domains:
      (json['domains'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  ports:
      (json['ports'] as List<dynamic>?)
          ?.map((e) => (e as num).toInt())
          .toList() ??
      const [],
  https: json['https'] as bool? ?? false,
  kind: json['kind'] as String? ?? 'other',
  target: json['target'] as String? ?? '',
  managed: json['managed'] as bool? ?? false,
  file: json['file'] as String? ?? '',
);

Map<String, dynamic> _$PanelSiteToJson(_PanelSite instance) =>
    <String, dynamic>{
      'id': instance.id,
      'domains': instance.domains,
      'ports': instance.ports,
      'https': instance.https,
      'kind': instance.kind,
      'target': instance.target,
      'managed': instance.managed,
      'file': instance.file,
    };

_PanelSites _$PanelSitesFromJson(Map<String, dynamic> json) => _PanelSites(
  supported: json['supported'] as bool? ?? false,
  reason: json['reason'] as String? ?? '',
  installed: json['installed'] as bool? ?? false,
  running: json['running'] as bool? ?? false,
  configOk: json['configOk'] as bool? ?? true,
  configError: json['configError'] as String? ?? '',
  sites:
      (json['sites'] as List<dynamic>?)
          ?.map((e) => PanelSite.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$PanelSitesToJson(_PanelSites instance) =>
    <String, dynamic>{
      'supported': instance.supported,
      'reason': instance.reason,
      'installed': instance.installed,
      'running': instance.running,
      'configOk': instance.configOk,
      'configError': instance.configError,
      'sites': instance.sites,
    };

_PanelSiteInput _$PanelSiteInputFromJson(Map<String, dynamic> json) =>
    _PanelSiteInput(
      domain: json['domain'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 80,
      kind: json['kind'] as String? ?? 'proxy',
      target: json['target'] as String? ?? '',
      https: json['https'] as bool? ?? false,
    );

Map<String, dynamic> _$PanelSiteInputToJson(_PanelSiteInput instance) =>
    <String, dynamic>{
      'domain': instance.domain,
      'port': instance.port,
      'kind': instance.kind,
      'target': instance.target,
      'https': instance.https,
    };

_PanelFileEntry _$PanelFileEntryFromJson(Map<String, dynamic> json) =>
    _PanelFileEntry(
      name: json['name'] as String? ?? '',
      kind: json['kind'] as String? ?? 'file',
      size: (json['size'] as num?)?.toInt() ?? 0,
      mode: json['mode'] as String? ?? '',
      owner: json['owner'] as String? ?? '',
      modifiedAt: json['modifiedAt'] == null
          ? null
          : DateTime.parse(json['modifiedAt'] as String),
      target: json['target'] as String? ?? '',
      targetKind: json['targetKind'] as String? ?? '',
    );

Map<String, dynamic> _$PanelFileEntryToJson(_PanelFileEntry instance) =>
    <String, dynamic>{
      'name': instance.name,
      'kind': instance.kind,
      'size': instance.size,
      'mode': instance.mode,
      'owner': instance.owner,
      'modifiedAt': instance.modifiedAt?.toIso8601String(),
      'target': instance.target,
      'targetKind': instance.targetKind,
    };

_PanelFolder _$PanelFolderFromJson(Map<String, dynamic> json) => _PanelFolder(
  path: json['path'] as String? ?? '/',
  entries:
      (json['entries'] as List<dynamic>?)
          ?.map((e) => PanelFileEntry.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  truncated: json['truncated'] as bool? ?? false,
  free: (json['free'] as num?)?.toInt(),
);

Map<String, dynamic> _$PanelFolderToJson(_PanelFolder instance) =>
    <String, dynamic>{
      'path': instance.path,
      'entries': instance.entries,
      'truncated': instance.truncated,
      'free': instance.free,
    };

_PanelTextFile _$PanelTextFileFromJson(Map<String, dynamic> json) =>
    _PanelTextFile(
      text: json['text'] as String? ?? '',
      revision: json['revision'] as String? ?? '',
    );

Map<String, dynamic> _$PanelTextFileToJson(_PanelTextFile instance) =>
    <String, dynamic>{'text': instance.text, 'revision': instance.revision};

_PanelBannedAddress _$PanelBannedAddressFromJson(
  Map<String, dynamic> json,
) => _PanelBannedAddress(
  ip: json['ip'] as String? ?? '',
  since: json['since'] == null ? null : DateTime.parse(json['since'] as String),
  until: json['until'] == null ? null : DateTime.parse(json['until'] as String),
);

Map<String, dynamic> _$PanelBannedAddressToJson(_PanelBannedAddress instance) =>
    <String, dynamic>{
      'ip': instance.ip,
      'since': instance.since?.toIso8601String(),
      'until': instance.until?.toIso8601String(),
    };

_PanelBanDay _$PanelBanDayFromJson(Map<String, dynamic> json) => _PanelBanDay(
  date: json['date'] as String? ?? '',
  bans: (json['bans'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$PanelBanDayToJson(_PanelBanDay instance) =>
    <String, dynamic>{'date': instance.date, 'bans': instance.bans};

_PanelFail2banSettings _$PanelFail2banSettingsFromJson(
  Map<String, dynamic> json,
) => _PanelFail2banSettings(
  maxRetry: (json['maxRetry'] as num?)?.toInt() ?? 5,
  findTimeSec: (json['findTimeSec'] as num?)?.toInt() ?? 600,
  banTimeSec: (json['banTimeSec'] as num?)?.toInt() ?? 600,
  ignore:
      (json['ignore'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const [],
  port: json['port'] as String? ?? '',
  editable: json['editable'] as bool? ?? true,
);

Map<String, dynamic> _$PanelFail2banSettingsToJson(
  _PanelFail2banSettings instance,
) => <String, dynamic>{
  'maxRetry': instance.maxRetry,
  'findTimeSec': instance.findTimeSec,
  'banTimeSec': instance.banTimeSec,
  'ignore': instance.ignore,
  'port': instance.port,
};

_PanelFail2ban _$PanelFail2banFromJson(Map<String, dynamic> json) =>
    _PanelFail2ban(
      supported: json['supported'] as bool? ?? false,
      reason: json['reason'] as String? ?? '',
      installed: json['installed'] as bool? ?? false,
      running: json['running'] as bool? ?? false,
      bannedNow: (json['bannedNow'] as num?)?.toInt() ?? 0,
      bannedTotal: (json['bannedTotal'] as num?)?.toInt() ?? 0,
      failedNow: (json['failedNow'] as num?)?.toInt() ?? 0,
      failedTotal: (json['failedTotal'] as num?)?.toInt() ?? 0,
      addresses:
          (json['addresses'] as List<dynamic>?)
              ?.map(
                (e) => PanelBannedAddress.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      days:
          (json['days'] as List<dynamic>?)
              ?.map((e) => PanelBanDay.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      settings: json['settings'] == null
          ? const PanelFail2banSettings()
          : PanelFail2banSettings.fromJson(
              json['settings'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$PanelFail2banToJson(_PanelFail2ban instance) =>
    <String, dynamic>{
      'supported': instance.supported,
      'reason': instance.reason,
      'installed': instance.installed,
      'running': instance.running,
      'bannedNow': instance.bannedNow,
      'bannedTotal': instance.bannedTotal,
      'failedNow': instance.failedNow,
      'failedTotal': instance.failedTotal,
      'addresses': instance.addresses,
      'days': instance.days,
      'settings': instance.settings,
    };

_PanelTrafficSlot _$PanelTrafficSlotFromJson(Map<String, dynamic> json) =>
    _PanelTrafficSlot(
      at: DateTime.parse(json['at'] as String),
      serverTime: DateTime.parse(_readServerTime(json, 'serverTime') as String),
      rx: (json['rx'] as num?)?.toInt() ?? 0,
      tx: (json['tx'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$PanelTrafficSlotToJson(_PanelTrafficSlot instance) =>
    <String, dynamic>{
      'at': instance.at.toIso8601String(),
      'rx': instance.rx,
      'tx': instance.tx,
    };

_PanelTrafficInterface _$PanelTrafficInterfaceFromJson(
  Map<String, dynamic> json,
) => _PanelTrafficInterface(
  name: json['name'] as String? ?? '',
  rx: (json['rx'] as num?)?.toInt() ?? 0,
  tx: (json['tx'] as num?)?.toInt() ?? 0,
  hours:
      (json['hours'] as List<dynamic>?)
          ?.map((e) => PanelTrafficSlot.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  days:
      (json['days'] as List<dynamic>?)
          ?.map((e) => PanelTrafficSlot.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
  months:
      (json['months'] as List<dynamic>?)
          ?.map((e) => PanelTrafficSlot.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const [],
);

Map<String, dynamic> _$PanelTrafficInterfaceToJson(
  _PanelTrafficInterface instance,
) => <String, dynamic>{
  'name': instance.name,
  'rx': instance.rx,
  'tx': instance.tx,
  'hours': instance.hours,
  'days': instance.days,
  'months': instance.months,
};

_PanelVnstat _$PanelVnstatFromJson(Map<String, dynamic> json) => _PanelVnstat(
  supported: json['supported'] as bool? ?? false,
  reason: json['reason'] as String? ?? '',
  installed: json['installed'] as bool? ?? false,
  running: json['running'] as bool? ?? false,
  interfaces:
      (json['interfaces'] as List<dynamic>?)
          ?.map(
            (e) => PanelTrafficInterface.fromJson(e as Map<String, dynamic>),
          )
          .toList() ??
      const [],
);

Map<String, dynamic> _$PanelVnstatToJson(_PanelVnstat instance) =>
    <String, dynamic>{
      'supported': instance.supported,
      'reason': instance.reason,
      'installed': instance.installed,
      'running': instance.running,
      'interfaces': instance.interfaces,
    };

_PanelIperf3Listener _$PanelIperf3ListenerFromJson(Map<String, dynamic> json) =>
    _PanelIperf3Listener(
      host: json['host'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 0,
      until: json['until'] == null
          ? null
          : DateTime.parse(json['until'] as String),
    );

Map<String, dynamic> _$PanelIperf3ListenerToJson(
  _PanelIperf3Listener instance,
) => <String, dynamic>{
  'host': instance.host,
  'port': instance.port,
  'until': instance.until?.toIso8601String(),
};

_PanelIperf3 _$PanelIperf3FromJson(Map<String, dynamic> json) => _PanelIperf3(
  supported: json['supported'] as bool? ?? false,
  reason: json['reason'] as String? ?? '',
  installed: json['installed'] as bool? ?? false,
  listening: json['listening'] == null
      ? null
      : PanelIperf3Listener.fromJson(json['listening'] as Map<String, dynamic>),
);

Map<String, dynamic> _$PanelIperf3ToJson(_PanelIperf3 instance) =>
    <String, dynamic>{
      'supported': instance.supported,
      'reason': instance.reason,
      'installed': instance.installed,
      'listening': instance.listening,
    };

_PanelIperf3Sample _$PanelIperf3SampleFromJson(Map<String, dynamic> json) =>
    _PanelIperf3Sample(
      second: (json['second'] as num?)?.toInt() ?? 0,
      bitsPerSecond: (json['bitsPerSecond'] as num?)?.toDouble() ?? 0,
    );

Map<String, dynamic> _$PanelIperf3SampleToJson(_PanelIperf3Sample instance) =>
    <String, dynamic>{
      'second': instance.second,
      'bitsPerSecond': instance.bitsPerSecond,
    };

_PanelIperf3Result _$PanelIperf3ResultFromJson(Map<String, dynamic> json) =>
    _PanelIperf3Result(
      bitsPerSecond: (json['bitsPerSecond'] as num?)?.toDouble() ?? 0,
      retransmits: (json['retransmits'] as num?)?.toInt() ?? 0,
      samples:
          (json['samples'] as List<dynamic>?)
              ?.map(
                (e) => PanelIperf3Sample.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
    );

Map<String, dynamic> _$PanelIperf3ResultToJson(_PanelIperf3Result instance) =>
    <String, dynamic>{
      'bitsPerSecond': instance.bitsPerSecond,
      'retransmits': instance.retransmits,
      'samples': instance.samples,
    };

_PanelHostProcess _$PanelHostProcessFromJson(Map<String, dynamic> json) =>
    _PanelHostProcess(
      pid: (json['pid'] as num).toInt(),
      started: (json['started'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      command: json['command'] as String? ?? '',
      user: json['user'] as String? ?? '',
      cpuPercent: (json['cpuPercent'] as num?)?.toDouble() ?? 0,
      memory: (json['memory'] as num?)?.toInt() ?? 0,
      role: json['role'] as String? ?? '',
    );

Map<String, dynamic> _$PanelHostProcessToJson(_PanelHostProcess instance) =>
    <String, dynamic>{
      'pid': instance.pid,
      'started': instance.started,
      'name': instance.name,
      'command': instance.command,
      'user': instance.user,
      'cpuPercent': instance.cpuPercent,
      'memory': instance.memory,
      'role': instance.role,
    };

_PanelFirewallPort _$PanelFirewallPortFromJson(Map<String, dynamic> json) =>
    _PanelFirewallPort(
      from: (json['from'] as num?)?.toInt() ?? 0,
      to: (json['to'] as num?)?.toInt() ?? 0,
      proto: json['proto'] as String? ?? '',
      line: json['line'] as String? ?? '',
      locked: json['locked'] as bool? ?? false,
      lockedBy: json['lockedBy'] as String? ?? '',
    );

Map<String, dynamic> _$PanelFirewallPortToJson(_PanelFirewallPort instance) =>
    <String, dynamic>{
      'from': instance.from,
      'to': instance.to,
      'proto': instance.proto,
      'line': instance.line,
      'locked': instance.locked,
      'lockedBy': instance.lockedBy,
    };

_PanelFirewall _$PanelFirewallFromJson(Map<String, dynamic> json) =>
    _PanelFirewall(
      backend: json['backend'] as String? ?? '',
      ports:
          (json['ports'] as List<dynamic>?)
              ?.map(
                (e) => PanelFirewallPort.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
    );

Map<String, dynamic> _$PanelFirewallToJson(_PanelFirewall instance) =>
    <String, dynamic>{'backend': instance.backend, 'ports': instance.ports};

_PanelNetworkBoost _$PanelNetworkBoostFromJson(Map<String, dynamic> json) =>
    _PanelNetworkBoost(
      supported: json['supported'] as bool? ?? false,
      on: json['on'] as bool? ?? false,
      congestion: json['congestion'] as String? ?? '',
      qdisc: json['qdisc'] as String? ?? '',
    );

Map<String, dynamic> _$PanelNetworkBoostToJson(_PanelNetworkBoost instance) =>
    <String, dynamic>{
      'supported': instance.supported,
      'on': instance.on,
      'congestion': instance.congestion,
      'qdisc': instance.qdisc,
    };

_PanelHostNetwork _$PanelHostNetworkFromJson(Map<String, dynamic> json) =>
    _PanelHostNetwork(
      firewall: json['firewall'] == null
          ? const PanelFirewall()
          : PanelFirewall.fromJson(json['firewall'] as Map<String, dynamic>),
      boost: json['boost'] == null
          ? const PanelNetworkBoost()
          : PanelNetworkBoost.fromJson(json['boost'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$PanelHostNetworkToJson(_PanelHostNetwork instance) =>
    <String, dynamic>{'firewall': instance.firewall, 'boost': instance.boost};

_PanelCodingAgentCommands _$PanelCodingAgentCommandsFromJson(
  Map<String, dynamic> json,
) => _PanelCodingAgentCommands(
  open: json['open'] as String? ?? '',
  signIn: json['signIn'] as String? ?? '',
  signOut: json['signOut'] as String? ?? '',
  update: json['update'] as String? ?? '',
);

Map<String, dynamic> _$PanelCodingAgentCommandsToJson(
  _PanelCodingAgentCommands instance,
) => <String, dynamic>{
  'open': instance.open,
  'signIn': instance.signIn,
  'signOut': instance.signOut,
  'update': instance.update,
};

_PanelCodingAgent _$PanelCodingAgentFromJson(Map<String, dynamic> json) =>
    _PanelCodingAgent(
      id: json['id'] as String,
      installed: json['installed'] as bool? ?? false,
      version: json['version'] as String? ?? '',
      signedIn: json['signedIn'] as bool?,
      account: json['account'] as String? ?? '',
      plan: json['plan'] as String? ?? '',
      model: json['model'] as String? ?? '',
      models:
          (json['models'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
      commands: json['commands'] == null
          ? const PanelCodingAgentCommands()
          : PanelCodingAgentCommands.fromJson(
              json['commands'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$PanelCodingAgentToJson(_PanelCodingAgent instance) =>
    <String, dynamic>{
      'id': instance.id,
      'installed': instance.installed,
      'version': instance.version,
      'signedIn': instance.signedIn,
      'account': instance.account,
      'plan': instance.plan,
      'model': instance.model,
      'models': instance.models,
      'commands': instance.commands,
    };

_PanelCodingAgents _$PanelCodingAgentsFromJson(Map<String, dynamic> json) =>
    _PanelCodingAgents(
      supported: json['supported'] as bool? ?? false,
      reason: json['reason'] as String? ?? '',
      agents:
          (json['agents'] as List<dynamic>?)
              ?.map((e) => PanelCodingAgent.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );

Map<String, dynamic> _$PanelCodingAgentsToJson(_PanelCodingAgents instance) =>
    <String, dynamic>{
      'supported': instance.supported,
      'reason': instance.reason,
      'agents': instance.agents,
    };

_PanelGraphPoint _$PanelGraphPointFromJson(Map<String, dynamic> json) =>
    _PanelGraphPoint(
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
    );

Map<String, dynamic> _$PanelGraphPointToJson(_PanelGraphPoint instance) =>
    <String, dynamic>{'x': instance.x, 'y': instance.y};

_PanelGraphLayout _$PanelGraphLayoutFromJson(Map<String, dynamic> json) =>
    _PanelGraphLayout(
      positions:
          (json['positions'] as Map<String, dynamic>?)?.map(
            (k, e) => MapEntry(
              k,
              PanelGraphPoint.fromJson(e as Map<String, dynamic>),
            ),
          ) ??
          const {},
    );

Map<String, dynamic> _$PanelGraphLayoutToJson(_PanelGraphLayout instance) =>
    <String, dynamic>{'positions': instance.positions};

import 'package:collection/collection.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/models/models.dart';

/// Restarts in an hour from which Xray counts as restarting often.
const panelRestartsOften = 3;

const _hostKinds = {'disk', 'memory', 'load'};

const _shownReasons = 2;

enum PanelServerIssueKind {
  unreachable,
  needsPairing,
  xrayMissing,
  xrayStopped,
  xrayRestarting,
  ipBlocked,
  portBlocked,
  linesDown,
  hostDanger,
}

class PanelServerIssue {
  const PanelServerIssue(
    this.kind, {
    this.lines = const [],
    this.host = const [],
    this.error,
  });

  final PanelServerIssueKind kind;
  final List<String> lines;
  final List<PanelHostIssue> host;
  final Object? error;
}

typedef PanelServerFindings = ({
  List<PanelServerIssue> issues,
  List<PanelHostIssue> warnings,
});

const _verdicts = [
  (PanelServerIssueKind.ipBlocked, 'ip_blocked'),
  (PanelServerIssueKind.portBlocked, 'port_blocked'),
  (PanelServerIssueKind.linesDown, 'down'),
];

List<PanelHostIssue> _hostIssues(PanelHostHealth? host, String level) => [
  for (final issue in host?.issues ?? const <PanelHostIssue>[])
    if (issue.level == level && _hostKinds.contains(issue.kind)) issue,
];

PanelServerFindings panelServerFindings({
  Object? error,
  PanelEngine? engine,
  PanelReachStatus? reach,
  PanelHostHealth? host,
}) {
  if (error != null) {
    return (
      issues: [
        PanelServerIssue(
          panelPairingIssueOf(error) == null
              ? PanelServerIssueKind.unreachable
              : PanelServerIssueKind.needsPairing,
          error: error,
        ),
      ],
      warnings: const [],
    );
  }
  // A check turned off keeps its last verdicts.
  final targets = reach != null && reach.enabled && reach.configured
      ? reach.targets
      : const <PanelReachTarget>[];
  List<String> linesWith(String verdict) => [
    for (final target in targets)
      if (target.verdict == verdict)
        target.lineName.isEmpty ? '#${target.lineId}' : target.lineName,
  ];
  final danger = _hostIssues(host, 'danger');
  final issues = [
    if (engine != null && !engine.running)
      PanelServerIssue(
        engine.binaryFound
            ? PanelServerIssueKind.xrayStopped
            : PanelServerIssueKind.xrayMissing,
      ),
    if (engine != null && engine.recentRestarts >= panelRestartsOften)
      const PanelServerIssue(PanelServerIssueKind.xrayRestarting),
    for (final (kind, verdict) in _verdicts)
      if (linesWith(verdict) case final lines when lines.isNotEmpty)
        PanelServerIssue(kind, lines: lines),
    if (danger.isNotEmpty)
      PanelServerIssue(PanelServerIssueKind.hostDanger, host: danger),
  ];
  return (
    issues: issues.take(_shownReasons).toList(),
    warnings: issues.length > _shownReasons
        ? const []
        : _hostIssues(host, 'warn'),
  );
}

typedef PanelServerGroup = ({String name, List<PanelServer> servers});

List<PanelServerGroup> groupPanelServers(List<PanelServer> servers) {
  final byGroup = <String, List<PanelServer>>{};
  for (final server in servers) {
    (byGroup[server.group] ??= []).add(server);
  }
  return [
    for (final name in panelServerGroupNames(servers))
      (name: name, servers: byGroup[name]!),
    if (byGroup[''] case final ungrouped?) (name: '', servers: ungrouped),
  ];
}

List<String> panelServerGroupNames(List<PanelServer> servers) => {
  for (final server in servers)
    if (server.group.isNotEmpty) server.group,
}.sorted(compareAsciiLowerCaseNatural);

typedef PanelServerVisitor = ({PanelServer server, PanelVisitor visitor});

enum PanelVisitorSort { lastActive, usage }

int _activityRank(PanelVisitor visitor) => switch (visitor) {
  PanelVisitor(reportsLastActive: false) => 2,
  PanelVisitor(lastActiveAt: null) => 1,
  _ => 0,
};

int _byUsage(PanelServerVisitor a, PanelServerVisitor b) =>
    b.visitor.used.compareTo(a.visitor.used);

int _byActivity(PanelServerVisitor a, PanelServerVisitor b) {
  final rank = _activityRank(a.visitor) - _activityRank(b.visitor);
  if (rank != 0) {
    return rank;
  }
  final (aAt, bAt) = (a.visitor.lastActiveAt, b.visitor.lastActiveAt);
  return aAt == null || bAt == null ? 0 : bAt.compareTo(aAt);
}

List<PanelServerVisitor> sortPanelVisitors(
  Iterable<PanelServerVisitor> visitors,
  PanelVisitorSort sort,
) {
  final sorted = visitors.toList();
  mergeSort(
    sorted,
    compare: switch (sort) {
      PanelVisitorSort.lastActive => _byActivity,
      PanelVisitorSort.usage => _byUsage,
    },
  );
  return sorted;
}

import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/mintyx.dart';
import 'package:fl_clash/common/panel_overview.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_overview.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/lines.dart';
import 'package:fl_clash/views/profiles/panel/visitors.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

const _sshKeyGuideUrl = 'https://fand.dev/go/mintyx-ssh-key';

const _maxWidth = 960.0;

/// Content narrower than this is a phone's: two tiles a row, fixes under
/// what they fix.
const _narrowWidth = 520.0;
const _wideWidth = 760.0;
const _sectionGap = 16.0;
const _tileGap = 12.0;

enum _Level {
  warn,
  danger;

  Glyph get glyph => switch (this) {
    warn => AppGlyphs.warning,
    danger => AppGlyphs.error,
  };

  Color colorOf(ColorScheme colorScheme) => switch (this) {
    warn => colorScheme.warning,
    danger => colorScheme.error,
  };
}

typedef _Fix = ({String label, Glyph? glyph, VoidCallback onPressed});

typedef _Issue = ({_Level level, String title, String? detail, _Fix? fix});

typedef _Fact = ({String label, String value, Color? color});

_Level? _levelOf(String level) => switch (level) {
  'danger' => _Level.danger,
  'warn' => _Level.warn,
  _ => null,
};

_Level? _hostLevel(PanelHostHealth health, String kind, [String? target]) {
  _Level? worst;
  for (final issue in health.issues) {
    if (issue.kind != kind || (target != null && issue.target != target)) {
      continue;
    }
    final level = _levelOf(issue.level);
    if (level != null && (worst == null || level.index > worst.index)) {
      worst = level;
    }
  }
  return worst;
}

/// Caddy only matters once a Naive line is on.
_Level _caddyLevel(List<PanelLine>? lines) =>
    (lines ?? const <PanelLine>[]).any(
      (line) => line.enabled && line.protocol == PanelProtocols.naive,
    )
    ? _Level.danger
    : _Level.warn;

String _uptime(AppLocalizations appLocalizations, int seconds) {
  final minutes = seconds ~/ 60;
  final hours = minutes ~/ 60;
  final days = hours ~/ 24;
  if (days > 0) {
    return appLocalizations.panelHostUptimeDays(days, hours % 24);
  }
  if (hours > 0) {
    return appLocalizations.panelHostUptimeHours(hours, minutes % 60);
  }
  return appLocalizations.panelHostUptimeMinutes(minutes);
}

String? _loadReading(
  AppLocalizations appLocalizations,
  PanelHostHealth health,
) {
  final load = health.load;
  if (load == null || load.isEmpty) {
    return null;
  }
  return [
    load.map((value) => value.toStringAsFixed(2)).join(' / '),
    if (health.cpus case final cpus?) appLocalizations.panelHostCpus(cpus),
  ].join(' · ');
}

String? _memoryReading(
  AppLocalizations appLocalizations,
  PanelHostHealth health,
) {
  final (available, total) = (health.memAvailable, health.memTotal);
  if (available == null || total == null) {
    return null;
  }
  return appLocalizations.panelHostMemoryValue(
    available.traffic.show,
    total.traffic.show,
  );
}

/// The panel's own reason, unless it only says the pairing is gone, which
/// "needs pairing again" already does.
String? _pairingCause(AppLocalizations appLocalizations, Object error) =>
    panelPairingIssueOf(error) == PanelPairingIssue.missing
    ? null
    : userFacingErrorMessage(error, appLocalizations);

/// The overview section of a server's panel desktop: whether the server is
/// OK, what to fix, its readings and its everyday actions. It asks again for
/// the overview and host as it comes into view and every 30 seconds while in
/// view and still; a failed answer keeps the last on show.
class PanelOverviewBoard extends ConsumerStatefulWidget {
  const PanelOverviewBoard({
    super.key,
    required this.serverId,
    this.fresh = false,
    required this.onOpenTab,
    required this.onOpenPage,
  });

  final String serverId;

  /// Whether it first shows an answer just given, which asking at once would
  /// only repeat.
  final bool fresh;
  final ValueChanged<PanelDesktopTab> onOpenTab;
  final ValueChanged<PanelManagePage> onOpenPage;

  @override
  ConsumerState<PanelOverviewBoard> createState() => _PanelOverviewBoardState();
}

class _PanelOverviewBoardState extends ConsumerState<PanelOverviewBoard>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<PanelOverviewBoard>,
        RouteMotionHoldMixin<PanelOverviewBoard> {
  late var _askOnShow = !widget.fresh;

  String get serverId => widget.serverId;

  @override
  Duration get pollInterval => const Duration(seconds: 30);

  @override
  void didUpdateWidget(PanelOverviewBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serverId != serverId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          restartPolling();
        }
      });
    }
  }

  @override
  Future<void> poll(PollGuard isCurrent) async {
    if (!_askOnShow) {
      _askOnShow = true;
      return;
    }
    await whenNothingAnimates();
    if (!isCurrent()) {
      return;
    }
    updateWhenRouteSettled(
      () => panelAskAgain(ref, serverId, [
        panelOverviewProvider(serverId),
        panelHostHealthProvider(serverId),
      ]),
    );
  }

  void _askAgain() => panelAskAgain(ref, serverId, [
    panelOverviewProvider(serverId),
    panelHostHealthProvider(serverId),
    panelLineListProvider(serverId),
    panelSshPasswordLoginProvider(serverId),
  ], byUser: true);

  Future<void> _restartXray() async {
    final appLocalizations = currentAppLocalizations;
    final actions = ref.read(panelActionsProvider.notifier);
    final id = serverId;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.restartXray,
      message: TextSpan(text: appLocalizations.restartXrayTip),
      confirmText: appLocalizations.restart,
    );
    if (confirmed != true) {
      return;
    }
    await globalState.safeRun(() => actions.restartEngine(id));
  }

  _Fix _open(String label, PanelManagePage page) =>
      (label: label, glyph: null, onPressed: () => widget.onOpenPage(page));

  _Fix _openTab(AppLocalizations appLocalizations, PanelDesktopTab tab) => (
    label: tab.label(appLocalizations),
    glyph: null,
    onPressed: () => widget.onOpenTab(tab),
  );

  /// How to pair again; the hero already says why.
  Iterable<_Issue> _repair(
    AppLocalizations appLocalizations,
    PanelServer server,
    Object? error,
  ) sync* {
    if (error == null || panelPairingIssueOf(error) == null) {
      return;
    }
    final (:text, :command) = panelRepairHint(appLocalizations, server);
    yield (
      level: _Level.danger,
      title: text,
      detail: null,
      fix: command == null
          ? null
          : (
              label: appLocalizations.mintyxGetDeployer,
              glyph: AppGlyphs.openExternal,
              onPressed: () =>
                  openMintyxQuickStart(appLocalizations.localeName),
            ),
    );
    if (command != null) {
      yield (
        level: _Level.danger,
        title: appLocalizations.panelRepairTerminal,
        detail: command,
        fix: (
          label: appLocalizations.copy,
          glyph: AppGlyphs.copy,
          onPressed: () => dialogs.copy(command),
        ),
      );
    }
  }

  Iterable<_Issue> _reachIssues(
    AppLocalizations appLocalizations,
    PanelReachStatus? reach,
  ) sync* {
    // A check turned off keeps its last verdicts.
    if (reach == null || !reach.enabled || !reach.configured) {
      return;
    }
    for (final (verdict, label) in [
      ('ip_blocked', appLocalizations.panelReachVerdictIpBlocked),
      ('port_blocked', appLocalizations.panelReachVerdictPortBlocked),
      ('down', appLocalizations.panelReachVerdictDown),
    ]) {
      final lines = [
        for (final target in reach.targets)
          if (target.verdict == verdict)
            target.lineName.isEmpty ? '#${target.lineId}' : target.lineName,
      ];
      if (lines.isNotEmpty) {
        yield (
          level: _Level.danger,
          title: appLocalizations.panelServerLinesIssue(
            label,
            lines.join(appLocalizations.panelRuleListSeparator),
          ),
          detail: appLocalizations.panelReach,
          fix: _open(appLocalizations.view, PanelManagePage.reach),
        );
      }
    }
  }

  Iterable<_Issue> _hostIssues(
    AppLocalizations appLocalizations,
    PanelHostHealth health,
  ) sync* {
    for (final issue in health.issues) {
      final level = _levelOf(issue.level);
      if (level == null) {
        continue;
      }
      final danger = level == _Level.danger;
      switch (issue.kind) {
        case 'disk':
          final disk = health.disks
              .where((disk) => disk.mount == issue.target)
              .firstOrNull;
          yield (
            level: level,
            title: danger
                ? appLocalizations.panelHostDiskFull(issue.target)
                : appLocalizations.panelHostDiskLow(issue.target),
            detail: danger
                ? appLocalizations.panelHostDiskFullHint
                : disk == null
                ? null
                : appLocalizations.panelHostDiskValue(
                    disk.free.traffic.show,
                    disk.total.traffic.show,
                  ),
            fix: null,
          );
        case 'memory':
          yield (
            level: level,
            title: danger
                ? appLocalizations.panelHostMemoryOut
                : appLocalizations.panelHostMemoryLow,
            detail: danger
                ? appLocalizations.panelHostMemoryOutHint
                : _memoryReading(appLocalizations, health),
            fix: danger
                ? _open(appLocalizations.panelApps, PanelManagePage.apps)
                : null,
          );
        case 'load':
          yield (
            level: level,
            title: appLocalizations.panelHostLoadHigh,
            detail: _loadReading(appLocalizations, health),
            fix: null,
          );
      }
    }
  }

  Iterable<_Issue> _firewallIssues(
    AppLocalizations appLocalizations,
    List<PanelLine>? lines,
  ) sync* {
    for (final (firewall, level) in const [
      ('closed', _Level.danger),
      ('unknown', _Level.warn),
    ]) {
      final affected = [
        for (final line in lines ?? const <PanelLine>[])
          if (line.enabled && line.firewall == firewall) line,
      ];
      if (affected.isEmpty) {
        continue;
      }
      yield (
        level: level,
        title: level == _Level.danger
            ? appLocalizations.panelOverviewFirewallClosed(affected.length)
            : appLocalizations.panelOverviewFirewallUnknown(affected.length),
        detail: affected
            .map((line) => '${line.port}/${line.network}')
            .join(appLocalizations.panelRuleListSeparator),
        fix: _openTab(appLocalizations, PanelDesktopTab.lines),
      );
    }
  }

  /// The worst first, each level in the order a fix is best tried.
  List<_Issue> _issues(
    AppLocalizations appLocalizations, {
    required PanelServer server,
    required PanelEngine engine,
    required Object? error,
    required PanelHostHealth? health,
    required List<PanelLine>? lines,
    required bool sshPasswordLogin,
    required PanelReachStatus? reach,
  }) {
    final caddy = engine.naive;
    final issues = <_Issue>[
      ..._repair(appLocalizations, server, error),
      if (!engine.running)
        engine.binaryFound
            ? (
                level: _Level.danger,
                title: appLocalizations.xrayStopped,
                detail: appLocalizations.panelOverviewXrayStoppedDetail,
                fix: (
                  label: appLocalizations.restart,
                  glyph: AppGlyphs.reset,
                  onPressed: _restartXray,
                ),
              )
            : (
                level: _Level.danger,
                title: appLocalizations.xrayNotFound,
                detail: appLocalizations.panelOverviewXrayMissingDetail,
                fix: null,
              ),
      if (engine.recentRestarts >= panelRestartsOften)
        (
          level: _Level.danger,
          title: appLocalizations.panelXrayRestartingOften,
          detail: appLocalizations.panelOverviewXrayRestarts(
            engine.recentRestarts,
          ),
          fix: _open(appLocalizations.panelEngineLogs, PanelManagePage.logs),
        ),
      ..._reachIssues(appLocalizations, reach),
      if (health != null) ..._hostIssues(appLocalizations, health),
      ..._firewallIssues(appLocalizations, lines),
      if (caddy != null && !caddy.binaryFound)
        (
          level: _caddyLevel(lines),
          title: appLocalizations.panelOverviewCaddyMissing,
          detail: appLocalizations.panelNoCaddy,
          fix: null,
        ),
      if (sshPasswordLogin)
        (
          level: _Level.warn,
          title: appLocalizations.panelOverviewSshPassword,
          detail: appLocalizations.panelOverviewSshPasswordDetail,
          fix: (
            label: appLocalizations.panelSshKeyGuide,
            glyph: AppGlyphs.openExternal,
            onPressed: () => unawaited(launchUrl(Uri.parse(_sshKeyGuideUrl))),
          ),
        ),
      if (server.isPlainHttp)
        (
          level: _Level.warn,
          title: appLocalizations.panelPlainHttpWarning,
          detail: null,
          fix: null,
        ),
    ];
    return [
      for (final level in _Level.values.reversed)
        ...issues.where((issue) => issue.level == level),
    ];
  }

  List<_Fact> _facts(
    AppLocalizations appLocalizations,
    ColorScheme colorScheme, {
    required PanelEngine engine,
    required AsyncValue<PanelHostHealth?> host,
    required List<PanelLine>? lines,
  }) {
    final caddy = engine.naive;
    final health = host.value;
    return [
      (
        label: 'Xray',
        value: !engine.binaryFound && !engine.running
            ? appLocalizations.panelOverviewNotFound
            : [
                engine.running
                    ? appLocalizations.running
                    : appLocalizations.panelOverviewStopped,
                if (engine.version.isNotEmpty) engine.version,
              ].join(' · '),
        color: engine.running ? null : colorScheme.error,
      ),
      if (caddy != null)
        (
          label: 'Caddy',
          value: !caddy.binaryFound
              ? appLocalizations.panelCaddyMissing
              : [
                  caddy.running
                      ? appLocalizations.running
                      : appLocalizations.panelCaddyIdle,
                  if (caddy.version.isNotEmpty) caddy.version,
                ].join(' · '),
          color: caddy.binaryFound
              ? null
              : _caddyLevel(lines).colorOf(colorScheme),
        ),
      // A panel too old to report on its host leaves the uptime out.
      if (health != null || !host.hasValue)
        (
          label: appLocalizations.panelHostUptime,
          value: switch (health?.uptimeSec) {
            final seconds? => _uptime(appLocalizations, seconds),
            null => appLocalizations.panelHostUnavailable,
          },
          color: null,
        ),
    ];
  }

  List<Widget> _tiles(
    AppLocalizations appLocalizations,
    ColorScheme colorScheme, {
    required PanelStatus status,
    required AsyncValue<PanelHostHealth?> host,
    required List<PanelLine>? lines,
  }) {
    final total = status.total.traffic;
    final health = host.value;
    _Tile unavailable(Glyph glyph, String title) => _Tile(
      glyph: glyph,
      title: title,
      value: null,
      caption: appLocalizations.panelHostUnavailable,
    );
    return [
      _Tile(
        glyph: PanelDesktopTab.visitors.glyph,
        title: appLocalizations.panelVisitors,
        value: '${status.activeClientCount}',
        unit: ' / ${status.clientCount}',
        caption: appLocalizations.panelVisitorActive,
        onPressed: () => widget.onOpenTab(PanelDesktopTab.visitors),
      ),
      _Tile(
        glyph: AppGlyphs.dataUsage,
        title: appLocalizations.totalTraffic,
        value: total.value,
        unit: ' ${total.unit}',
        caption:
            '↑ ${status.totalUp.traffic.show} · '
            '↓ ${status.totalDown.traffic.show}',
      ),
      _Tile(
        glyph: PanelDesktopTab.lines.glyph,
        title: appLocalizations.panelLines,
        value: switch (lines) {
          final lines? => '${lines.where((line) => line.enabled).length}',
          null => '${status.lineCount}',
        },
        unit: lines == null ? '' : ' / ${lines.length}',
        caption: switch (lines) {
          final lines? => appLocalizations.panelOverviewLinesOn(
            lines.where((line) => line.exitId != null).length,
          ),
          null => '',
        },
        onPressed: () => widget.onOpenTab(PanelDesktopTab.lines),
      ),
      if (health != null)
        ..._hostTiles(appLocalizations, colorScheme, health)
      else if (!host.hasValue) ...[
        unavailable(AppGlyphs.cpu, appLocalizations.panelHostLoad),
        unavailable(AppGlyphs.memory, appLocalizations.panelHostMemory),
        unavailable(AppGlyphs.resources, appLocalizations.panelHostDisks),
      ],
    ];
  }

  Iterable<_Tile> _hostTiles(
    AppLocalizations appLocalizations,
    ColorScheme colorScheme,
    PanelHostHealth health,
  ) sync* {
    final load = health.load;
    yield _Tile(
      glyph: AppGlyphs.cpu,
      title: appLocalizations.panelHostLoad,
      value: load == null || load.isEmpty
          ? null
          : load.first.toStringAsFixed(2),
      caption:
          _loadReading(appLocalizations, health) ??
          appLocalizations.panelHostUnavailable,
      color: _hostLevel(health, 'load')?.colorOf(colorScheme),
    );
    final (available, total) = (health.memAvailable, health.memTotal);
    yield _Tile(
      glyph: AppGlyphs.memory,
      title: appLocalizations.panelHostMemory,
      value: available?.traffic.value,
      unit: available == null ? '' : ' ${available.traffic.unit}',
      caption:
          _memoryReading(appLocalizations, health) ??
          appLocalizations.panelHostUnavailable,
      color: _hostLevel(health, 'memory')?.colorOf(colorScheme),
      share: available == null || total == null
          ? null
          : (used: total - available, total: total),
    );
    if (health.disks.isEmpty) {
      yield _Tile(
        glyph: AppGlyphs.resources,
        title: appLocalizations.panelHostDisks,
        value: null,
        caption: appLocalizations.panelHostUnavailable,
      );
    }
    for (final disk in health.disks) {
      final free = disk.free.traffic;
      yield _Tile(
        glyph: AppGlyphs.resources,
        title: appLocalizations.panelHostDisk(disk.mount),
        value: free.value,
        unit: ' ${free.unit}',
        caption: appLocalizations.panelHostDiskValue(
          free.show,
          disk.total.traffic.show,
        ),
        color: _hostLevel(health, 'disk', disk.mount)?.colorOf(colorScheme),
        share: (used: disk.total - disk.free, total: disk.total),
      );
    }
  }

  Widget _quickActions(AppLocalizations appLocalizations, PanelServer server) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        TonalButton(
          glyph: AppGlyphs.add,
          label: appLocalizations.panelAddLine,
          onPressed: () => openPanelLineEditor(context, server),
        ),
        TonalButton(
          glyph: AppGlyphs.add,
          label: appLocalizations.panelAddVisitor,
          onPressed: () => openPanelVisitorEditor(context, server),
        ),
        TonalButton(
          glyph: AppGlyphs.openExternal,
          label: appLocalizations.openInBrowser,
          onPressed: () => openPanelInBrowser(ref, server),
        ),
        TonalButton(
          glyph: AppGlyphs.reset,
          label: appLocalizations.restartXray,
          onPressed: _restartXray,
        ),
      ],
    );
  }

  NullStatus _neverAnswered(
    AppLocalizations appLocalizations,
    PanelServer server,
    Object? error,
  ) {
    final needsPairing = error != null && panelPairingIssueOf(error) != null;
    final (:text, :command) = panelRepairHint(appLocalizations, server);
    final retry = TonalButton(
      size: TonalButtonSize.bar,
      glyph: AppGlyphs.refresh,
      label: appLocalizations.retry,
      onPressed: _askAgain,
    );
    return NullStatus(
      illustration: NullStatusIllustration.error,
      label: needsPairing
          ? appLocalizations.panelNeedsPairing
          : appLocalizations.panelUnreachable,
      description: switch (error) {
        null => null,
        final error when needsPairing => [
          ?_pairingCause(appLocalizations, error),
          text,
        ].join('\n'),
        final error => userFacingErrorMessage(error, appLocalizations),
      },
      action: needsPairing
          ? PanelRepairActions(command: command, retry: retry)
          : retry,
    );
  }

  @override
  Widget build(BuildContext context) {
    final server = ref.watch(panelServerProvider(serverId));
    if (server == null) {
      return const SizedBox.shrink();
    }
    final appLocalizations = context.appLocalizations;
    final overview = ref.watch(panelOverviewProvider(serverId));
    final host = ref.watch(panelHostHealthProvider(serverId));
    final lines = ref.watch(panelLinesProvider(serverId));
    final sshPasswordLogin = ref.watch(panelSshPasswordLoginProvider(serverId));
    // Verdicts the server list already read; the board asks for none.
    final reach = panelReachStatusProvider(serverId);
    final reachStatus = ref.exists(reach) ? ref.watch(reach).value : null;
    final waiting = [
      overview,
      host,
      lines,
      sshPasswordLogin,
    ].any((answer) => !answer.hasValue && !answer.hasError);
    final value = overview.value;
    return NullStatusSwitcher(
      isLoading: waiting,
      isEmpty: value == null,
      nullStatus: value == null
          ? _neverAnswered(appLocalizations, server, overview.error)
          : null,
      child: value == null
          ? const SizedBox.shrink()
          : _board(
              context,
              server: server,
              overview: value,
              error: overview.error,
              host: host,
              lines: lines.value,
              issues: _issues(
                appLocalizations,
                server: server,
                engine: value.engine,
                error: overview.error,
                health: host.value,
                lines: lines.value,
                sshPasswordLogin: sshPasswordLogin.value == 'on',
                reach: reachStatus,
              ),
            ),
    );
  }

  Widget _board(
    BuildContext context, {
    required PanelServer server,
    required PanelOverview overview,
    required Object? error,
    required AsyncValue<PanelHostHealth?> host,
    required List<PanelLine>? lines,
    required List<_Issue> issues,
  }) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final engine = overview.engine;
    final worst = issues.firstOrNull?.level;
    final needsPairing = error != null && panelPairingIssueOf(error) != null;
    final (title, glyph, color) = switch (error) {
      _? => (
        needsPairing
            ? appLocalizations.panelNeedsPairing
            : appLocalizations.panelUnreachable,
        AppGlyphs.error,
        colorScheme.error,
      ),
      null when !engine.running => (
        appLocalizations.panelOverviewXrayDown,
        AppGlyphs.error,
        colorScheme.error,
      ),
      null when worst != null => (
        appLocalizations.panelOverviewNeedsAttention(issues.length),
        worst.glyph,
        worst.colorOf(colorScheme),
      ),
      null => (
        appLocalizations.panelOverviewAllGood,
        AppGlyphs.checkCircle,
        null,
      ),
    };
    final tiles = _tiles(
      appLocalizations,
      colorScheme,
      status: overview.status,
      host: host,
      lines: lines,
    );
    return WidthBuilder(
      builder: (context, width) {
        final side = math.max(
          context.listInsets.margin,
          (width - _maxWidth) / 2,
        );
        final content = width - side * 2;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                context.contentTopPadding,
                side,
                24 + context.bottomInset,
              ),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RepaintBoundary(
                      child: _Hero(
                        title: title,
                        detail: switch (error) {
                          null => null,
                          final error when needsPairing => _pairingCause(
                            appLocalizations,
                            error,
                          ),
                          final error => userFacingErrorMessage(
                            error,
                            appLocalizations,
                          ),
                        },
                        glyph: glyph,
                        color: color,
                        facts: _facts(
                          appLocalizations,
                          colorScheme,
                          engine: engine,
                          host: host,
                          lines: lines,
                        ),
                        answeredAt: overview.answeredAt,
                      ),
                    ),
                    if (issues.isNotEmpty) ...[
                      const SizedBox(height: _sectionGap),
                      generateGroup([
                        for (final issue in issues)
                          _IssueRow(
                            issue: issue,
                            stacked: content < _narrowWidth,
                          ),
                      ]),
                    ],
                    const SizedBox(height: _sectionGap),
                    _TileRows(
                      columns: _columnsFor(content, tiles.length),
                      tiles: tiles,
                    ),
                    ListHeader(
                      title: appLocalizations.quickActions,
                      padding: listHeaderPaddingOf(
                        context,
                      ).copyWith(left: 0, right: 0),
                    ),
                    _quickActions(appLocalizations, server),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.title,
    required this.detail,
    required this.glyph,
    required this.color,
    required this.facts,
    required this.answeredAt,
  });

  final String title;

  /// Why the panel did not answer, under [title].
  final String? detail;
  final Glyph glyph;

  /// Null while nothing is wrong.
  final Color? color;
  final List<_Fact> facts;
  final DateTime? answeredAt;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final nameStyle = AppTextStyle.footnote
        .of(context)
        .copyWith(color: colorScheme.onSurfaceVariant);
    final readingStyle = AppTextStyle.subheadline
        .of(context, emphasized: true)
        .toTabular
        .copyWith(color: colorScheme.onSurface);
    Widget fact(String name, Widget reading) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(name, style: nameStyle),
        reading,
      ],
    );
    return Card(
      inert: true,
      radius: AppCorner.xl,
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 10,
            children: [
              GlyphIcon(glyph, size: 28, color: color ?? colorScheme.primary),
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyle.title1
                      .of(context, emphasized: true)
                      .copyWith(color: color ?? colorScheme.onSurface),
                ),
              ),
            ],
          ),
          if (detail case final detail?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                detail,
                style: AppTextStyle.subheadline
                    .of(context)
                    .copyWith(color: colorScheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 28,
            runSpacing: 12,
            children: [
              for (final (:label, :value, :color) in facts)
                fact(
                  label,
                  Text(value, style: readingStyle.copyWith(color: color)),
                ),
              fact(
                context.appLocalizations.lastUpdated,
                LastUpdateTimeText(
                  lastUpdateDate: answeredAt,
                  style: readingStyle,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IssueRow extends StatelessWidget {
  const _IssueRow({required this.issue, required this.stacked});

  final _Issue issue;

  /// Puts the fix under the detail, where beside it would squeeze the text.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final (:level, :title, :detail, :fix) = issue;
    final button = fix == null
        ? null
        : TonalButton(
            size: TonalButtonSize.compact,
            glyph: fix.glyph,
            label: fix.label,
            onPressed: fix.onPressed,
          );
    final below = stacked ? button : null;
    final detailText = detail == null ? null : Text(detail);
    return DecorationListItem(
      alignment: ListRowAlignment.top,
      leading: GlyphIcon(
        level.glyph,
        color: level.colorOf(context.colorScheme),
      ),
      title: Text(title),
      subtitle: below == null
          ? detailText
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [?detailText, below],
            ),
      trailing: stacked ? null : button,
    );
  }
}

/// Two on a phone; wider, three or four, whichever fills the last row more.
int _columnsFor(double width, int count) {
  if (width < _narrowWidth) {
    return 2;
  }
  if (width < _wideWidth) {
    return 3;
  }
  int empty(int columns) => (columns - count % columns) % columns;
  return empty(3) < empty(4) ? 3 : 4;
}

/// Rows of tiles as tall as the tallest in them.
class _TileRows extends StatelessWidget {
  const _TileRows({required this.columns, required this.tiles});

  final int columns;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _tileGap,
      children: [
        for (var start = 0; start < tiles.length; start += columns)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _tileGap,
              children: [
                for (var index = start; index < start + columns; index++)
                  Expanded(
                    child: index < tiles.length
                        ? RepaintBoundary(child: tiles[index])
                        : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.glyph,
    required this.title,
    required this.value,
    this.unit = '',
    required this.caption,
    this.color,
    this.share,
    this.onPressed,
  });

  final Glyph glyph;
  final String title;

  /// Null for a reading the host could not take.
  final String? value;
  final String unit;
  final String caption;

  /// The level color of a reading past its line.
  final Color? color;
  final ({int used, int total})? share;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final share = this.share;
    return Card(
      inert: onPressed == null,
      onPressed: onPressed,
      radius: AppCorner.lg,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            spacing: 6,
            children: [
              GlyphIcon(glyph, size: 16, color: muted),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DashboardText.cardTitle(context),
                ),
              ),
              if (onPressed != null)
                GlyphIcon(AppGlyphs.chevronForward, size: 14, color: muted),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: value ?? '—',
                  style: DashboardText.figure(
                    context,
                    AppTextStyle.title1,
                    color: value == null ? muted : color,
                  ),
                ),
                TextSpan(
                  text: unit,
                  style: DashboardText.unit(context, AppTextStyle.footnote),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Spacer(),
          if (share != null) ...[
            const SizedBox(height: 10),
            ProportionBar(
              segments: [
                (value: share.used, color: color ?? colorScheme.primary),
                (
                  value: share.total - share.used,
                  color: SurfaceLevel.inset.colorOf(colorScheme),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Text(
            caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: DashboardText.label(context),
          ),
        ],
      ),
    );
  }
}

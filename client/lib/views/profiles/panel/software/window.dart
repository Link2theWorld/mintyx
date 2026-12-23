import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/deploy_panel_server.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/app_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/terminal.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

const _tabGap = 16.0;

/// Where the software comes from its maker instead of the system's packages.
const _makerCategory = 'ai';

typedef PanelSoftwareTab = ({String label, WidgetBuilder builder});

/// Runs [command] in the server's terminal, or opens a plain shell for "": in
/// a window of the desktop through [onOpenTerminal], else as a page of its own.
void openPanelTerminal(
  BuildContext context, {
  required String serverId,
  required String title,
  String command = '',
  ValueChanged<String>? onOpenTerminal,
}) {
  if (onOpenTerminal != null) {
    onOpenTerminal(command);
    return;
  }
  unawaited(
    BaseNavigator.push(
      context,
      PanelBackdrop(
        child: Scaffold(
          title: title,
          body: PanelTerminalView(serverId: serverId, command: command),
        ),
      ),
    ),
  );
}

/// The frame every software window shares: what the software is, how it is
/// doing, and the buttons that install, start, stop and remove it, over the
/// [tabs] that are its own. They build only while it is installed and, where
/// [needsRunning], up; until then the window offers to get it there.
class PanelSoftwareWindow extends ConsumerStatefulWidget {
  const PanelSoftwareWindow({
    super.key,
    required this.serverId,
    required this.appId,
    this.onOpenTerminal,
    this.terminalCommand,
    this.tabs = const [],
    this.needsRunning = true,
    this.needsInstalled = true,
    this.servesCopies = false,
    this.foreign = false,
    this.onRefresh,
    this.menuItems = const [],
  });

  final String serverId;
  final String appId;
  final ValueChanged<String>? onOpenTerminal;

  /// What "open in terminal" runs; the panel's own choice if null.
  final String? terminalCommand;

  /// One needs no label: the bar that switches them shows from two on.
  final List<PanelSoftwareTab> tabs;
  final bool needsRunning;

  /// Off for [tabs] that show what the panel itself reads, which works with
  /// or without the software.
  final bool needsInstalled;

  /// Whether the [tabs] cover the copies other accounts keep, so that one of
  /// those is enough to show them.
  final bool servesCopies;

  /// Whether the software came from elsewhere than the panel, such as its
  /// maker's own packages: the [tabs] show, but the panel can neither install,
  /// start, stop nor remove it.
  final bool foreign;

  /// Reloads what the [tabs] show, along with the software's own state.
  final VoidCallback? onRefresh;

  /// Over the version and the removal in the "more" menu.
  final List<PopupMenuItem> menuItems;

  @override
  ConsumerState<PanelSoftwareWindow> createState() =>
      _PanelSoftwareWindowState();
}

class _PanelSoftwareWindowState extends ConsumerState<PanelSoftwareWindow>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<PanelSoftwareWindow>,
        PanelAppActions<PanelSoftwareWindow> {
  var _tab = 0;
  final _visited = {0};
  DateTime? _dismissedJob;

  /// Whether [PanelSoftwareWindow.foreign] still speaks of the copy the panel
  /// just removed.
  var _foreignIsStale = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      panelAppsProvider(serverId).select(
        (value) => switch (value.value?.apps
            .where((app) => app.id == widget.appId)
            .firstOrNull) {
          final app? => (installed: app.installed, status: app.status),
          null => null,
        },
      ),
      (before, after) {
        if (before == null) {
          return;
        }
        _foreignIsStale = before.installed && !(after?.installed ?? false);
        ref.read(panelDeskProvider.notifier).appChanged(serverId, widget.appId);
      },
    );
  }

  @override
  void didUpdateWidget(PanelSoftwareWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.foreign) {
      _foreignIsStale = false;
    }
  }

  @override
  String get serverId => widget.serverId;

  @override
  bool announces(PanelAppJob job) =>
      job.app == widget.appId && job.target.isEmpty;

  void _refresh() {
    refreshApps();
    widget.onRefresh?.call();
  }

  void _openTerminal(PanelApp app) {
    openPanelTerminal(
      context,
      serverId: serverId,
      title: panelAppName(app.id),
      command: widget.terminalCommand ?? panelAppTerminalCommand(app),
      onOpenTerminal: widget.onOpenTerminal,
    );
  }

  Future<void> _openWeb(PanelApp app) => panelRun(() async {
    final api = await ref.read(panelApiProvider(serverId).future);
    await launchUrl(await api.openApp(app.id));
  });

  PanelAppJob? _ownJob(PanelApps apps) => switch (apps.job) {
    final job? when job.app == widget.appId && job.target.isEmpty => job,
    _ => null,
  };

  bool _isForeign(PanelApp app) =>
      widget.foreign && !app.installed && !_foreignIsStale;

  bool _isPresent(PanelApp app) =>
      _isForeign(app) ||
      app.installed ||
      (widget.servesCopies && app.others.isNotEmpty);

  /// Kept up while the software restarts, so its page does not blink away.
  bool _showsTabs(PanelApps apps, PanelApp app) {
    if (_isForeign(app)) {
      return true;
    }
    if (widget.needsInstalled && (!apps.supported || !_isPresent(app))) {
      return false;
    }
    final job = _ownJob(apps);
    if (job != null && job.isRunning) {
      if (job.action == 'install' || job.action == 'remove') {
        return false;
      }
      if (job.action == 'restart') {
        return true;
      }
    }
    return !widget.needsRunning || !app.service || app.status == 'running';
  }

  Widget _failure(PanelAppJob job) {
    final l = context.appLocalizations;
    return PanelNotice(
      tone: PanelTone.bad,
      title: panelAppFailedText(l, job),
      message: job.error.isEmpty ? null : job.error,
      action: job.log.isEmpty ? null : _CommandOutput(log: job.log),
      onDismiss: () => setState(() => _dismissedJob = job.startedAt),
    );
  }

  Widget? _failureOf(PanelApps apps) {
    final job = _ownJob(apps);
    if (job == null ||
        job.state != 'failed' ||
        job.startedAt == _dismissedJob) {
      return null;
    }
    return _failure(job);
  }

  Widget _icon(double size) => PanelAppIcon(
    art: panelSoftwareArt(widget.appId),
    monogram: panelAppName(widget.appId),
    size: size,
  );

  Widget _landing(PanelApps apps, PanelApp app) {
    final l = context.appLocalizations;
    final fromMaker = app.category == _makerCategory;
    return PanelSoftwarePage(
      children: [
        if (!apps.supported)
          PanelNotice(
            title: l.panelAppUnsupported,
            message: panelAppUnsupportedReason(l, apps.reason),
          )
        else
          ?_failureOf(apps),
        PanelEmptyState(
          picture: _icon(96),
          title: panelAppLabel(l, app.id),
          message: panelAppDescription(l, app.id),
          action: Column(
            spacing: 14,
            children: [
              FilledButton.icon(
                onPressed: appsLocked(apps)
                    ? null
                    : () => unawaited(runAppAction(app, 'install')),
                icon: sendingApp == app.id
                    ? const ActivityIndicator(size: 18)
                    : const GlyphIcon(AppGlyphs.cloudDownload, fill: 1),
                label: Text(l.panelAppInstall),
              ),
              for (final note in [
                if (_otherJobRuns(apps)) l.panelAppJobBusy,
                if (app.ports.isNotEmpty)
                  l.panelAppUsesPorts(app.ports.join(', ')),
                if (!fromMaker && apps.supported) l.panelAppSource,
              ])
                Text(
                  note,
                  textAlign: TextAlign.center,
                  style: DashboardText.label(context),
                ),
            ],
          ),
        ),
        if (app.others.isNotEmpty) PanelAppCopies(app: app),
      ],
    );
  }

  bool _otherJobRuns(PanelApps apps) =>
      (apps.job?.isRunning ?? false) && _ownJob(apps) == null;

  Widget _notRunning(PanelApps apps, PanelApp app) {
    final l = context.appLocalizations;
    final job = _ownJob(apps);
    final starting = sendingApp == app.id || (job != null && job.isRunning);
    return PanelSoftwarePage(
      children: [
        ?_failureOf(apps),
        PanelEmptyState(
          glyph: AppGlyphs.power,
          title: l.panelAppNotRunning(panelAppName(app.id)),
          message: l.panelAppNotRunningTip,
          action: FilledButton.icon(
            onPressed: appsLocked(apps)
                ? null
                : () => unawaited(runAppAction(app, 'start')),
            icon: starting
                ? const ActivityIndicator(size: 18)
                : const GlyphIcon(AppGlyphs.play, fill: 1),
            label: Text(l.panelAppStart),
          ),
        ),
      ],
    );
  }

  List<PopupMenuItem> _menuItems(PanelApps apps, PanelApp app) {
    final l = context.appLocalizations;
    final action = app.installed ? 'remove' : 'install';
    return [
      ...widget.menuItems,
      PopupMenuItem(
        glyph: AppGlyphs.terminal,
        label: l.panelOpenInTerminal,
        onPressed: () => _openTerminal(app),
      ),
      if (app.version.isNotEmpty)
        PopupMenuItem(label: l.panelAppVersion, detail: app.version),
      if (!_isForeign(app))
        PopupMenuItem(
          label: panelAppActionLabel(l, action),
          glyph: panelAppActionGlyph(action),
          danger: app.installed,
          section: const PopupMenuSection(),
          onPressed: appsLocked(apps)
              ? null
              : () => unawaited(runAppAction(app, action)),
        ),
    ];
  }

  Widget _tabs(PanelApp app) {
    final tabs = widget.tabs;
    if (tabs.isEmpty) {
      return _About(app: app);
    }
    final index = _tab.clamp(0, tabs.length - 1);
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final (position, tab) in tabs.indexed)
          if (position == index || _visited.contains(position))
            PanelTabSlot(
              key: ValueKey(position),
              active: position == index,
              pageActive: PageActivityScope.isActiveOf(context),
              child: Builder(builder: tab.builder),
            ),
      ],
    );
  }

  Widget _tabBar(double margin) {
    final compact = ViewScope.isMobileOf(context);
    final control = SegmentedControl<int>(
      size: TonalButtonSize.section,
      stretches: compact && widget.tabs.length < 5,
      segments: [
        for (final (index, tab) in widget.tabs.indexed) (index, tab.label),
      ],
      value: _tab.clamp(0, widget.tabs.length - 1),
      onChanged: (index) => setState(() {
        _tab = index;
        _visited.add(index);
      }),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: compact && widget.tabs.length < 5
          ? Padding(
              padding: EdgeInsets.symmetric(horizontal: margin),
              child: control,
            )
          : Align(
              alignment: AlignmentDirectional.centerStart,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: margin),
                child: control,
              ),
            ),
    );
  }

  Widget _body(PanelApps apps, PanelApp app) {
    final job = _ownJob(apps);
    final showsTabs = _showsTabs(apps, app);
    final installs = job != null && job.isRunning && job.action == 'install';
    final removes = job != null && job.isRunning && job.action == 'remove';
    final failure = showsTabs ? _failureOf(apps) : null;
    return Padding(
      padding: EdgeInsets.only(top: context.contentTopPadding),
      child: MediaQuery.removePadding(
        context: context,
        removeTop: true,
        child: FloatingBarScope(
          inset: 0,
          child: TopInsetScope(
            inset: _tabGap,
            child: WidthBuilder(
              builder: (context, width) {
                final margin = math.max(
                  context.listInsets.margin,
                  (width - panelContentWidth) / 2,
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_isPresent(app) && !installs)
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: margin),
                        child: _Heading(
                          icon: _icon(48),
                          app: _isForeign(app)
                              ? app.copyWith(installed: true, service: false)
                              : app,
                          job: job,
                          sending: sendingApp == app.id,
                          locked: appsLocked(apps),
                          controls: showsTabs && app.installed && app.service,
                          onAction: (action) =>
                              unawaited(runAppAction(app, action)),
                        ),
                      ),
                    if (failure != null)
                      Padding(
                        padding: EdgeInsets.fromLTRB(margin, 12, margin, 0),
                        child: failure,
                      ),
                    if (showsTabs && widget.tabs.length > 1) _tabBar(margin),
                    Expanded(
                      child: installs || removes
                          ? _JobProgress(
                              picture: _icon(80),
                              job: job,
                              fromMaker: app.category == _makerCategory,
                            )
                          : showsTabs
                          ? _tabs(app)
                          : app.installed && apps.supported
                          ? _notRunning(apps, app)
                          : _landing(apps, app),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final value = ref.watch(panelAppsProvider(serverId));
    final apps = value.value;
    final app = apps?.apps.where((app) => app.id == widget.appId).firstOrNull;
    final open = app?.open;
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: panelAppName(widget.appId),
        iconActions: [
          if (app != null && app.onServer && open?.kind == 'web')
            IconButtonData(
              glyph: AppGlyphs.openExternal,
              tooltip: l.panelAppOpen,
              onPressed: app.status == 'running'
                  ? () => unawaited(_openWeb(app))
                  : null,
            ),
          IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: l.refresh,
            onPressed: _refresh,
          ),
        ],
        menuItems: app == null || !(_isPresent(app) || app.onServer)
            ? const []
            : _menuItems(apps!, app),
        body: PanelSoftwareContent(
          serverId: serverId,
          value: value,
          onRetry: _refresh,
          builder: (apps) => app == null
              ? PanelEmptyState(
                  picture: _icon(80),
                  title: panelAppLabel(l, widget.appId),
                  message: l.panelFeatureOutdated,
                )
              : _body(apps, app),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({
    required this.icon,
    required this.app,
    required this.job,
    required this.sending,
    required this.locked,
    required this.controls,
    required this.onAction,
  });

  final Widget icon;
  final PanelApp app;
  final PanelAppJob? job;
  final bool sending;
  final bool locked;

  /// Whether to offer the buttons; a stopped service has its own below.
  final bool controls;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final job = this.job;
    final busy = job != null && job.isRunning;
    final description = panelAppDescription(l, app.id);
    final actions = [
      if (controls)
        for (final action
            in app.status == 'running'
                ? const ['restart', 'stop']
                : const ['start'])
          TonalButton(
            glyph: panelAppActionGlyph(action),
            label: panelAppActionLabel(l, action),
            onPressed: locked ? null : () => onAction(action),
          ),
    ];
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Row(
          spacing: 10,
          children: [
            Flexible(
              child: Semantics(
                header: true,
                child: Text(
                  panelAppPurpose(l, app.id) ?? panelAppName(app.id),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.title3.of(context, emphasized: true),
                ),
              ),
            ),
            if (busy || sending || app.service || !app.installed)
              PanelStatusPill(
                status: busy
                    ? (
                        text: panelAppBusyText(l, job.action),
                        tone: PanelTone.neutral,
                      )
                    : panelAppStatus(l, app),
                busy: busy || sending,
              ),
          ],
        ),
        if (description != null)
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
      ],
    );
    return WidthBuilder(
      builder: (_, width) {
        final narrow = width < panelNarrowWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Row(
              spacing: 14,
              children: [
                icon,
                Expanded(child: text),
                if (!narrow) ...actions,
              ],
            ),
            if (narrow && actions.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        );
      },
    );
  }
}

/// The commands a job ran, behind a button: they matter only once it failed.
class _CommandOutput extends StatefulWidget {
  const _CommandOutput({required this.log});

  final List<String> log;

  @override
  State<_CommandOutput> createState() => _CommandOutputState();
}

class _CommandOutputState extends State<_CommandOutput> {
  late final ScrollController _scroll;
  var _open = false;

  @override
  void initState() {
    super.initState();
    _scroll = sheetScrollController(
      context,
      initialScrollOffset: double.maxFinite,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final log = widget.log.join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TonalButton(
              size: TonalButtonSize.compact,
              glyph: _open ? AppGlyphs.chevronUp : AppGlyphs.chevronDown,
              label: l.panelAppLog,
              onPressed: () => setState(() => _open = !_open),
            ),
            if (_open)
              TonalButton(
                size: TonalButtonSize.compact,
                glyph: AppGlyphs.copy,
                label: l.copy,
                onPressed: () => dialogs.copy(log),
              ),
          ],
        ),
        if (_open)
          Card(
            inert: true,
            radius: AppCorner.md,
            padding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: double.infinity,
                  child: SelectionArea(
                    child: Text(
                      log,
                      style: AppTextStyle.footnote.of(context).toJetBrainsMono,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// An install as its three steps, or a removal as one, while the server works.
class _JobProgress extends StatelessWidget {
  const _JobProgress({
    required this.picture,
    required this.job,
    required this.fromMaker,
  });

  static final _packages = RegExp(r'^\$ apt-get .*\binstall\b');
  static final _maker = RegExp(r'^\$ (bash|npm) ');
  static final _groundwork = RegExp(r'^\$ (dpkg|write) ');

  final Widget picture;
  final PanelAppJob job;
  final bool fromMaker;

  /// A command is logged once it ends. The log keeps its last lines only, so
  /// one without any command in it was cut by a long output.
  int get _stage {
    final commands = [
      for (final line in job.log)
        if (line.startsWith(r'$ ')) line,
    ];
    if (commands.isEmpty) {
      return job.log.isEmpty ? 0 : (fromMaker ? 1 : 2);
    }
    if (commands.any((fromMaker ? _maker : _packages).hasMatch)) {
      return 2;
    }
    return commands.every(_groundwork.hasMatch) ? 0 : 1;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final stage = _stage;
    return PanelSoftwarePage(
      children: [
        PanelEmptyState(
          picture: picture,
          title: panelAppBusyText(l, job.action),
          message: job.action == 'install' ? l.panelInstallBackground : null,
          action: Column(
            spacing: 20,
            children: [
              const SizedBox(width: 280, child: LinearProgressIndicator()),
              if (job.action == 'install')
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, label) in [
                      l.panelInstallPrepare,
                      l.panelInstallFetch,
                      l.panelInstallFinish,
                    ].indexed)
                      Expanded(
                        child: _Stage(
                          label: label,
                          done: index < stage,
                          current: index == stage,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (job.log.isNotEmpty) Center(child: _CommandOutput(log: job.log)),
      ],
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({
    required this.label,
    required this.done,
    required this.current,
  });

  final String label;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Column(
      spacing: 6,
      children: [
        SizedBox.square(
          dimension: 22,
          child: Center(
            child: done
                ? GlyphIcon(
                    AppGlyphs.checkCircle,
                    size: 20,
                    color: colorScheme.success,
                  )
                : current
                ? const ActivityIndicator(size: 18)
                : SizedBox.square(
                    dimension: 8,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: colorScheme.outlineVariant,
                        shape: AppShape.circle,
                      ),
                    ),
                  ),
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          style: DashboardText.label(
            context,
            color: current ? colorScheme.onSurface : null,
          ),
        ),
      ],
    );
  }
}

/// The window of software this version of the app has no page for.
class _About extends StatelessWidget {
  const _About({required this.app});

  final PanelApp app;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return PanelSoftwarePage(
      children: [
        generateGroup([
          if (app.version.isNotEmpty)
            DecorationListItem(
              title: Text(l.panelAppVersion),
              trailing: Text(app.version),
            ),
          if (app.ports.isNotEmpty)
            DecorationListItem(
              title: Text(l.ports),
              trailing: Text(app.ports.join(', ')),
            ),
        ]),
        if (app.others.isNotEmpty) PanelAppCopies(app: app),
      ],
    );
  }
}

/// The copies other accounts keep in their own home folders.
class PanelAppCopies extends StatelessWidget {
  const PanelAppCopies({super.key, required this.app});

  final PanelApp app;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return generateSection(
      title: l.panelAppOthers,
      atTop: true,
      items: [
        for (final copy in app.others)
          DecorationListItem(
            title: Text(copy.account),
            trailing: copy.version.isEmpty ? null : Text(copy.version),
          ),
      ],
      footer: l.panelAppOthersTip,
      last: true,
    );
  }
}

/// What a tab shows of [value]: its content, a spinner, why it did not come,
/// or how to update a Mintyx older than the endpoint.
class PanelSoftwareContent<T> extends ConsumerWidget {
  const PanelSoftwareContent({
    super.key,
    required this.serverId,
    required this.value,
    required this.onRetry,
    required this.builder,
  });

  final String serverId;
  final AsyncValue<T> value;
  final VoidCallback onRetry;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = value.hasValue ? null : value.error;
    if (error is PanelException && error.isOutdated) {
      return PanelOutdated(serverId: serverId, onRetry: onRetry);
    }
    return PanelAsyncBody(value: value, onRetry: onRetry, builder: builder);
  }
}

class PanelOutdated extends ConsumerWidget {
  const PanelOutdated({
    super.key,
    required this.serverId,
    required this.onRetry,
  });

  final String serverId;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final server = ref.watch(panelServerProvider(serverId));
    final canUpgrade =
        server != null &&
        ref.watch(secretStoreProvider) != null &&
        canRepairPanelServerOverSsh(server);
    return SingleChildScrollView(
      padding: EdgeInsets.only(
        top: context.contentTopPadding,
        bottom: context.bottomInset,
      ),
      child: PanelEmptyState(
        glyph: AppGlyphs.cloudSync,
        title: l.panelNeedsUpdate,
        message: l.panelFeatureOutdated,
        action: canUpgrade
            ? FilledButton.icon(
                onPressed: () async {
                  await showUpgradePanelServerSheet(context, server);
                  if (context.mounted) {
                    onRetry();
                  }
                },
                icon: const GlyphIcon(AppGlyphs.cloudSync, fill: 1),
                label: Text(l.mintyxUpgradeTitle),
              )
            : TonalButton(
                size: TonalButtonSize.bar,
                glyph: AppGlyphs.refresh,
                label: l.retry,
                onPressed: onRetry,
              ),
      ),
    );
  }
}

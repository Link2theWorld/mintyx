import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/desktop.dart';
import 'package:fl_clash/views/profiles/panel/desktop_tabs.dart';
import 'package:fl_clash/views/profiles/panel/exits.dart';
import 'package:fl_clash/views/profiles/panel/exits_form.dart';
import 'package:fl_clash/views/profiles/panel/exits_routing.dart';
import 'package:fl_clash/views/profiles/panel/lines.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/bars.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/board.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/canvas.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/model.dart';
import 'package:fl_clash/views/profiles/panel/route_graph/nodes.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;

typedef _GraphData = ({
  PanelServer server,
  List<PanelLine> lines,
  List<PanelExit> exits,
  PanelRouting routing,
  PanelGraphLayout layout,

  /// Null until the panel listed them.
  int? visitors,

  /// The exits the server cannot reach.
  Set<int> failed,
  bool measuring,
});

/// Which way every line's traffic goes, as a graph to rewire: visitors, the
/// lines they come in by, the exits the traffic leaves through, the internet.
class PanelRouteGraphView extends ConsumerStatefulWidget {
  const PanelRouteGraphView({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PanelRouteGraphView> createState() =>
      _PanelRouteGraphViewState();
}

class _PanelRouteGraphViewState extends ConsumerState<PanelRouteGraphView>
    with WidgetsBindingObserver, ActivePollingMixin<PanelRouteGraphView> {
  static const _measuringPoll = Duration(milliseconds: 1500);
  static const _idlePoll = Duration(seconds: 15);
  static const _wideFrom = 560.0;

  /// Lower, the graph spread out would be too small to read.
  static const _tallFrom = 420.0;

  /// Narrower, what floats over the graph takes its whole width.
  static const _roomyFrom = 860.0;

  final _plane = RouteBoard();
  final _columns = RouteBoard();
  var _edits = const RouteEdits();
  final _history = <RouteEdits>[];
  bool _applying = false;
  bool _measuring = false;

  /// The arrangement made here, until the panel is read again.
  PanelGraphLayout? _arranged;
  bool _saving = false;
  bool _saveFailed = false;

  String get _serverId => widget.serverId;

  @override
  Duration get pollInterval =>
      ref.read(panelExitLatenciesProvider(_serverId)).value?.refreshing == true
      ? _measuringPoll
      : _idlePoll;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) async {
    final answers = <ProviderBase<AsyncValue<Object?>>>[
      panelExitsProvider(_serverId),
      panelRoutingProvider(_serverId),
      panelLineListProvider(_serverId),
      panelGraphLayoutProvider(_serverId),
    ];
    panelAskAgain(ref, _serverId, [
      for (final answer in answers)
        if (ref.read(answer).hasError) answer,
    ]);
    ref.invalidate(panelExitLatenciesProvider(_serverId));
    await ref.read(panelExitLatenciesProvider(_serverId).future);
  }

  @override
  void dispose() {
    _plane.dispose();
    _columns.dispose();
    super.dispose();
  }

  void _refresh() {
    if (!_saving) {
      setState(() {
        _arranged = null;
      });
    }
    panelAskAgain(ref, _serverId, [
      panelExitsProvider(_serverId),
      panelRoutingProvider(_serverId),
      panelLineListProvider(_serverId),
      panelVisitorsProvider(_serverId),
      panelExitLatenciesProvider(_serverId),
      panelGraphLayoutProvider(_serverId),
    ], byUser: true);
  }

  Future<void> _measure() async {
    if (_measuring) {
      return;
    }
    setState(() {
      _measuring = true;
    });
    await measurePanelExits(ref, _serverId);
    if (mounted) {
      setState(() {
        _measuring = false;
      });
    }
  }

  void _edit(RouteEdits edits) {
    setState(() {
      _history.add(_edits);
      _edits = edits;
      _plane.pick(null);
      _columns.pick(null);
    });
  }

  void _connect(_GraphData data, RouteNode from, RouteNode to) {
    final draft = _edits.over(data.routing);
    final problem = routeProblem(draft, from, to.exitId);
    if (problem != null) {
      final l = context.appLocalizations;
      final names = {
        for (final exit in data.exits) exit.id: routeExitName(exit),
      };
      dialogs.showBanner(
        problem.loop
            ? l.panelExitRoutingLoop(
                problem.ids.map((id) => names[id] ?? '#$id').join(' → '),
              )
            : l.panelExitRoutingTooLong(panelMaxExitHops),
        level: BannerLevel.warning,
      );
      return;
    }
    final now = from.kind == RouteNodeKind.line
        ? draft.lineExit[from.id]
        : draft.exitNext[from.id];
    if (now == to.exitId) {
      setState(() {
        _columns.pick(null);
      });
      return;
    }
    _edit(_edits.connect(draft, from, to.exitId));
  }

  void _cut(_GraphData data, RouteNode from) =>
      _edit(_edits.connect(_edits.over(data.routing), from, null));

  void _undo(PanelRouting routing) {
    setState(() {
      final back = _history.isEmpty
          ? const RouteEdits()
          : _history.removeLast();
      _edits = back.settle(back.over(routing));
    });
  }

  void _discard() {
    setState(() {
      _edits = const RouteEdits();
      _history.clear();
    });
  }

  /// True once the panel took the changes, also when Xray did not.
  Future<bool> _apply(PanelRouting routing) async {
    if (_applying) {
      return false;
    }
    final l = context.appLocalizations;
    final admin = ref.read(panelAdminProvider.notifier);
    final draft = _edits.over(routing);
    final sent = _edits.settle(draft);
    setState(() {
      _applying = true;
    });
    var applied = false;
    final saved = await panelRun(() async {
      await admin.updateRouting(_serverId, draft.changes);
      applied = true;
    });
    if (applied) {
      dialogs.showBanner(l.panelExitRoutingApplied, level: BannerLevel.success);
    }
    if (!mounted) {
      return saved;
    }
    // The changes stay drawn until the panel's own wiring shows them, or the
    // wires would jump back for as long as it takes to read.
    final read =
        saved &&
        await ref
            .read(panelRoutingProvider(_serverId).future)
            .then((_) => true, onError: (Object _) => false);
    if (mounted) {
      setState(() {
        _applying = false;
        if (saved) {
          if (read) {
            _edits = _edits.acknowledge(sent);
          }
          _history.clear();
        }
      });
    }
    return saved;
  }

  /// True once the page may close: the edits went out or were dropped.
  Future<bool> _leave(PanelRouting routing, int pending) async {
    if (_applying) {
      return false;
    }
    final l = context.appLocalizations;
    final apply = await dialogs.showMessage(
      title: l.panelExitRoutingPending,
      message: TextSpan(text: l.panelExitRoutingLeaveTip),
      confirmText: l.panelExitRoutingApply(pending),
      cancelText: l.panelExitRoutingDiscard,
    );
    if (apply == null || !mounted) {
      return false;
    }
    if (apply) {
      return _apply(routing);
    }
    _discard();
    return true;
  }

  void _arrange(PanelGraphLayout layout) {
    setState(() {
      _arranged = layout;
    });
    unawaited(_saveArranged());
  }

  /// Sends one arrangement at a time and the newest last, also after the page
  /// closed. Where the panel refuses, it stands for as long as the page does.
  Future<void> _saveArranged() async {
    if (_saving) {
      return;
    }
    _saving = true;
    final desk = ref.read(panelDeskProvider.notifier);
    final serverId = _serverId;
    try {
      for (PanelGraphLayout? sent; _arranged != null && _arranged != sent;) {
        sent = _arranged;
        await desk.saveGraphLayout(serverId, sent!);
      }
      _saveFailed = false;
    } catch (error) {
      if (!_saveFailed) {
        _saveFailed = true;
        dialogs.showBanner(panelErrorMessage(error), level: BannerLevel.error);
      }
    } finally {
      _saving = false;
    }
  }

  void _openLines(PanelServer server) {
    final l = context.appLocalizations;
    unawaited(
      BaseNavigator.push<void>(
        context,
        PanelBackdrop(
          child: Builder(
            builder: (context) => PanelSectionPage(
              title: l.panelLines,
              iconActions: [panelAddLineAction(context, server)],
              child: PanelLinesTab(server: server, titled: false),
            ),
          ),
        ),
      ),
    );
  }

  void _openVisitors(PanelServer server) {
    final l = context.appLocalizations;
    unawaited(
      BaseNavigator.push<void>(
        context,
        PanelBackdrop(
          child: Builder(
            builder: (context) => PanelSectionPage(
              title: l.panelVisitors,
              iconActions: [panelAddVisitorAction(context, server)],
              child: PanelVisitorsTab(server: server, titled: false),
            ),
          ),
        ),
      ),
    );
  }

  void _addLine(PanelServer server) =>
      unawaited(openPanelLineEditor(context, server));

  void _addExit() => unawaited(openPanelExitEditor(context, _serverId));

  /// In columns a tap on what can take the picked node's traffic sends it
  /// there; everywhere else it picks or opens what was tapped.
  void _tap(
    _GraphData data,
    PanelRoutingDraft draft,
    RouteNode node, {
    required bool wide,
  }) {
    final board = wide ? _plane : _columns;
    final picked = board.picked;
    if (!wide && picked != null && node != picked && node.receives) {
      _connect(data, picked, node);
      return;
    }
    if (node.isGhost) {
      node.kind == RouteNodeKind.line ? _addLine(data.server) : _addExit();
      return;
    }
    if (node == visitorsNode) {
      _openVisitors(data.server);
      return;
    }
    final next = node == picked || (!wide && !node.sends) ? null : node;
    setState(() {
      board.pick(
        next,
        blocked: wide || next == null
            ? const {}
            : _blockedFrom(data, draft, next),
      );
    });
  }

  AsyncValue<_GraphData> _data() {
    final server = ref.watch(panelServerProvider(_serverId));
    final exits = ref.watch(panelExitsProvider(_serverId));
    final routing = ref.watch(panelRoutingProvider(_serverId));
    final lines = ref.watch(panelLinesProvider(_serverId));
    final layout = ref.watch(panelGraphLayoutProvider(_serverId));
    final visitors = ref.watch(
      panelVisitorsProvider(
        _serverId,
      ).select((visitors) => visitors.value?.length),
    );
    final latencies = ref.watch(panelExitLatenciesProvider(_serverId)).value;
    // An arrangement that could not be read would be lost to the next move.
    final unarranged = switch (layout.error) {
      final PanelException error => error.isOutdated,
      _ => false,
    };
    if (server != null &&
        exits.hasValue &&
        routing.hasValue &&
        lines.hasValue &&
        (layout.hasValue || unarranged)) {
      return AsyncData((
        server: server,
        lines: [
          for (final line in lines.requireValue)
            if (!line.isForward) line,
        ],
        exits: exits.requireValue,
        routing: routing.requireValue,
        layout: _arranged ?? layout.value ?? const PanelGraphLayout(),
        visitors: visitors,
        failed: {
          for (final latency in latencies?.exits ?? const <PanelExitLatency>[])
            if (latency.error.isNotEmpty) latency.id,
        },
        measuring: _measuring || latencies?.refreshing == true,
      ));
    }
    for (final value in [exits, routing, lines, layout]) {
      if (value.hasError && !value.hasValue && !value.isLoading) {
        return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
      }
    }
    return const AsyncLoading();
  }

  Map<RouteNode, Widget> _tilesOf(
    _GraphData data,
    PanelRoutingDraft draft, {
    required bool wide,
  }) {
    final l = context.appLocalizations;
    VoidCallback taps(RouteNode node) =>
        () => _tap(data, draft, node, wide: wide);
    return {
      if (wide) serverNode: RouteServerHeader(name: data.server.name),
      visitorsNode: RouteNodeTile.visitors(
        context,
        count: data.visitors,
        compact: !wide,
        onPressed: taps(visitorsNode),
      ),
      if (data.lines.isEmpty)
        lineNode(routeGhostId): RouteGhostTile(
          label: l.panelAddLine,
          level: SurfaceLevel.block,
          onPressed: taps(lineNode(routeGhostId)),
        ),
      for (final line in data.lines)
        lineNode(line.id): RouteNodeTile.line(
          context,
          line,
          pending: draft.lineChanges.containsKey(line.id),
          compact: !wide,
          onPressed: taps(lineNode(line.id)),
        ),
      if (data.exits.isEmpty)
        exitNode(routeGhostId): RouteGhostTile(
          label: l.panelExitAdd,
          level: SurfaceLevel.card,
          onPressed: taps(exitNode(routeGhostId)),
        ),
      for (final exit in data.exits)
        exitNode(exit.id): RouteNodeTile.exit(
          exit,
          serverId: _serverId,
          pending: draft.exitChanges.containsKey(exit.id),
          compact: !wide,
          onPressed: taps(exitNode(exit.id)),
        ),
      internetNode: RouteNodeTile.internet(
        context,
        compact: !wide,
        onPressed: wide ? null : taps(internetNode),
      ),
    };
  }

  Set<RouteNode> _blockedFrom(
    _GraphData data,
    PanelRoutingDraft draft,
    RouteNode from,
  ) => {
    visitorsNode,
    for (final line in data.lines)
      if (lineNode(line.id) != from) lineNode(line.id),
    for (final exit in data.exits)
      if (exitNode(exit.id) != from &&
          routeProblem(draft, from, exit.id) != null)
        exitNode(exit.id),
  };

  Widget? _detailsOf(
    _GraphData data,
    PanelRoutingDraft draft,
    RouteBoard board,
    RouteNode node,
  ) {
    void close() => setState(() => board.pick(null));
    VoidCallback? cut(int? to) => to == null ? null : () => _cut(data, node);
    switch (node.kind) {
      case RouteNodeKind.line:
        final line = data.lines.firstWhereOrNull((line) => line.id == node.id);
        return line == null
            ? null
            : RouteNodeDetails.line(
                key: ValueKey(node),
                server: data.server,
                line: line,
                onCut: cut(draft.lineExit[line.id]),
                onClose: close,
              );
      case RouteNodeKind.exit:
        final exit = data.exits.firstWhereOrNull((exit) => exit.id == node.id);
        return exit == null
            ? null
            : RouteNodeDetails.exit(
                server: data.server,
                exit: exit,
                onCut: cut(draft.exitNext[exit.id]),
                onClose: close,
              );
      case _:
        return null;
    }
  }

  RouteScene _sceneOf(
    _GraphData data,
    PanelRoutingDraft draft, {
    required bool wide,
  }) {
    return RouteScene(
      board: wide ? _plane : _columns,
      wires: routeWires(
        lines: data.lines,
        exits: data.exits,
        draft: draft,
        failed: data.failed,
      ),
      tiles: _tilesOf(data, draft, wide: wide),
      blockedFrom: (from) => _blockedFrom(data, draft, from),
      onConnect: (from, to) => _connect(data, from, to),
      onCut: (from) => _cut(data, from),
      onTap: (node) => _tap(data, draft, node, wide: wide),
      onPick: () => setState(() {}),
    );
  }

  Widget _shortcuts(_GraphData data, {required bool narrow}) {
    final l = context.appLocalizations;
    final enabled = data.lines.where((line) => line.enabled).length;
    return RouteShortcuts(
      narrow: narrow,
      shortcuts: [
        (
          glyph: AppGlyphs.nodeGroup,
          label: l.panelLines,
          value: '$enabled/${data.lines.length}',
          busy: false,
          onPressed: () => _openLines(data.server),
        ),
        (
          glyph: AppGlyphs.devices,
          label: l.panelVisitors,
          value: '${data.visitors ?? '—'}',
          busy: false,
          onPressed: () => _openVisitors(data.server),
        ),
        (
          glyph: AppGlyphs.speed,
          label: l.panelExitMeasure,
          value: null,
          busy: data.measuring,
          onPressed: data.exits.isEmpty ? null : () => unawaited(_measure()),
        ),
        (
          glyph: AppGlyphs.add,
          label: l.panelAddLine,
          value: null,
          busy: false,
          onPressed: () => _addLine(data.server),
        ),
        (
          glyph: AppGlyphs.split,
          label: l.panelExitAdd,
          value: null,
          busy: false,
          onPressed: _addExit,
        ),
      ],
    );
  }

  Widget _pendingBar(
    PanelRouting routing,
    int pending, {
    required bool stacked,
  }) => RoutePendingBar(
    pending: pending,
    applying: _applying,
    stacked: stacked,
    onUndo: () => _undo(routing),
    onApply: () => unawaited(_apply(routing)),
  );

  Widget _hint(String text) => Text(
    text,
    style: AppTextStyle.footnote
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant),
  );

  Widget _wide(_GraphData data, PanelRoutingDraft draft, double width) {
    final l = context.appLocalizations;
    final top = context.contentTopPadding;
    final side = context.listInsets.margin;
    final foot = 16 + context.bottomInset;
    final pending = draft.pending;
    final roomy = width >= _roomyFrom;
    final bar = pending == 0
        ? null
        : FadeScaleEnterBox(
            child: _pendingBar(data.routing, pending, stacked: false),
          );
    return RouteCanvas(
      scene: _sceneOf(data, draft, wide: true),
      spots: placeRouteNodes(data.layout, data.lines, data.exits, draft),
      padding: EdgeInsets.fromLTRB(
        28,
        top + RouteShortcuts.heightOf(narrow: !roomy) + 24,
        28,
        foot + 64,
      ),
      cardOf: (node) => _detailsOf(data, draft, _plane, node),
      onMoved: (spots) => _arrange(routeLayoutOf(spots)),
      onTidy: () => _arrange(const PanelGraphLayout()),
      onUndo: pending > 0 && !_applying ? () => _undo(data.routing) : null,
      overlay: (tools) => [
        Positioned(
          top: top,
          left: side,
          right: side,
          child: _shortcuts(data, narrow: !roomy),
        ),
        if (bar != null && !roomy)
          Positioned(
            left: side,
            right: side,
            bottom: foot,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 12,
              children: [tools, bar],
            ),
          )
        else ...[
          if (bar != null)
            Positioned(
              left: side,
              width: math.min(560, width - 240),
              bottom: foot,
              child: bar,
            )
          else if (data.lines.isNotEmpty && data.exits.isNotEmpty)
            Positioned(
              left: side + 4,
              right: side + 200,
              bottom: foot + 13,
              child: IgnorePointer(child: _hint(l.panelRouteDragHint)),
            ),
          Positioned(right: side, bottom: foot, child: tools),
        ],
      ],
    );
  }

  Widget _narrow(_GraphData data, PanelRoutingDraft draft) {
    final l = context.appLocalizations;
    final picked = _columns.picked;
    final details = picked == null
        ? null
        : _detailsOf(data, draft, _columns, picked);
    final foot =
        details ??
        (draft.pending > 0
            ? _pendingBar(data.routing, draft.pending, stacked: true)
            : null);
    final side = context.listInsets.margin;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              side,
              context.contentTopPadding,
              side,
              24 + (foot == null ? context.bottomInset : 0),
            ),
            children: [
              _shortcuts(data, narrow: true),
              const SizedBox(height: 16),
              if (data.lines.isNotEmpty && data.exits.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 12),
                  child: _hint(
                    picked == null
                        ? l.panelRouteTapHint
                        : l.panelRouteTapTargetHint,
                  ),
                ),
              RouteColumns(
                scene: _sceneOf(data, draft, wide: false),
                layoutOf: (width) =>
                    narrowRouteRects(width, data.lines, data.exits, draft),
              ),
            ],
          ),
        ),
        AnimatedSize(
          duration: context.motionDuration(commonDuration),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: foot == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: EdgeInsets.fromLTRB(
                    side,
                    4,
                    side,
                    12 + context.bottomInset,
                  ),
                  child: foot,
                ),
        ),
      ],
    );
  }

  Widget _empty(PanelServer server) {
    final l = context.appLocalizations;
    return PanelEmptyState(
      glyph: AppGlyphs.routeGraph,
      title: l.panelLinesEmpty,
      action: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: [
          FilledButton.icon(
            onPressed: () => _addLine(server),
            icon: const GlyphIcon(AppGlyphs.add, fill: 1),
            label: Text(l.panelAddLine),
          ),
          TonalButton(
            glyph: AppGlyphs.split,
            label: l.panelExitAdd,
            onPressed: _addExit,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    ref
      ..listen(
        panelExitLatenciesProvider(
          _serverId,
        ).select((value) => value.value?.refreshing ?? false),
        (previous, refreshing) {
          if (refreshing && previous != true) {
            restartPolling();
          }
        },
      )
      ..listen(panelRoutingProvider(_serverId), (_, routing) {
        if (!_applying && routing.hasValue && _edits.length > 0) {
          setState(() {
            _edits = _edits.settle(_edits.over(routing.requireValue));
          });
        }
      });
    final data = _data();
    final draft = switch (data.value) {
      final data? => _edits.over(data.routing),
      null => null,
    };
    final pending = draft?.pending ?? 0;
    return PopGuard(
      onPop: pending > 0
          ? (_) => _leave(data.requireValue.routing, pending)
          : null,
      child: PanelBackdrop(
        child: Scaffold(
          backgroundColor: SkyColors.of(context).clear,
          title: l.panelRouteGraph,
          iconActions: [
            IconButtonData(
              glyph: AppGlyphs.refresh,
              tooltip: l.refresh,
              onPressed: _refresh,
            ),
          ],
          body: PanelAsyncBody(
            value: data,
            onRetry: _refresh,
            builder: (data) => data.lines.isEmpty && data.exits.isEmpty
                ? _empty(data.server)
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.maxWidth;
                      final view = View.of(context);
                      final keyboard =
                          view.viewInsets.bottom / view.devicePixelRatio;
                      return width < _wideFrom ||
                              constraints.maxHeight + keyboard < _tallFrom
                          ? _narrow(data, draft!)
                          : _wide(data, draft!, width);
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

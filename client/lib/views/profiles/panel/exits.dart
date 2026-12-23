import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/exits_form.dart';
import 'package:fl_clash/views/profiles/panel/exits_routing.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef _ExitsData = ({
  List<PanelExit> exits,
  PanelRouting routing,
  List<PanelLine> lines,
});

/// Times every exit again; the readings come in as the panel takes them.
Future<void> measurePanelExits(WidgetRef ref, String serverId) async {
  try {
    await ref.read(panelAdminProvider.notifier).measureExitLatencies(serverId);
  } on PanelException catch (error) {
    dialogs.showBanner(
      panelErrorMessage(error),
      level: error.status == 429 ? BannerLevel.info : BannerLevel.error,
    );
  } catch (error) {
    dialogs.showBanner(panelErrorMessage(error), level: BannerLevel.error);
  }
}

/// The exits a panel's lines can leave through, and which way each line and
/// exit hands its traffic on.
class PanelExitsView extends ConsumerStatefulWidget {
  const PanelExitsView({super.key, required this.serverId});

  final String serverId;

  @override
  ConsumerState<PanelExitsView> createState() => _PanelExitsViewState();
}

class _PanelExitsViewState extends ConsumerState<PanelExitsView>
    with WidgetsBindingObserver, ActivePollingMixin<PanelExitsView> {
  static const _measuringPoll = Duration(milliseconds: 1500);
  static const _idlePoll = Duration(seconds: 15);

  final _lineEdits = <int, PanelRouteEdit>{};
  final _exitEdits = <int, PanelRouteEdit>{};
  bool _measuring = false;
  bool _applying = false;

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
    ref.invalidate(panelExitLatenciesProvider(_serverId));
    await ref.read(panelExitLatenciesProvider(_serverId).future);
  }

  void _refresh() {
    if (ref.read(panelApiProvider(_serverId)).hasError) {
      ref.invalidate(panelApiProvider(_serverId));
    }
    ref
      ..invalidate(panelExitsProvider(_serverId))
      ..invalidate(panelRoutingProvider(_serverId))
      ..invalidate(panelLineListProvider(_serverId))
      ..invalidate(panelExitLatenciesProvider(_serverId));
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

  void _setLineExit(PanelRoutingDraft draft, int lineId, int? exitId) {
    final from = draft.baseLines[lineId];
    setState(() {
      if (exitId == from) {
        _lineEdits.remove(lineId);
      } else {
        _lineEdits[lineId] = (from: from, to: exitId);
      }
    });
  }

  void _setNextHop(
    PanelRoutingDraft draft,
    Map<int, String> names,
    int exitId,
    int? nextId,
  ) {
    final appLocalizations = context.appLocalizations;
    final problem = panelWiringProblem({
      ...draft.exitNext,
      exitId: nextId,
    }, first: exitId);
    if (problem != null) {
      dialogs.showBanner(
        problem.loop
            ? appLocalizations.panelExitRoutingLoop(
                problem.ids.map((id) => names[id] ?? '#$id').join(' → '),
              )
            : appLocalizations.panelExitRoutingTooLong(panelMaxExitHops),
        level: BannerLevel.warning,
      );
      return;
    }
    final from = draft.baseExits[exitId];
    setState(() {
      if (nextId == from) {
        _exitEdits.remove(exitId);
      } else {
        _exitEdits[exitId] = (from: from, to: nextId);
      }
    });
  }

  void _discard() {
    setState(() {
      _lineEdits.clear();
      _exitEdits.clear();
    });
  }

  /// True once the panel took the changes, also when Xray did not.
  Future<bool> _apply(PanelRoutingDraft draft) async {
    if (_applying) {
      return false;
    }
    final appLocalizations = context.appLocalizations;
    final admin = ref.read(panelAdminProvider.notifier);
    final sentLines = {...draft.lineChanges};
    final sentExits = {...draft.exitChanges};
    setState(() {
      _applying = true;
    });
    var applied = false;
    final saved = await panelRun(() async {
      await admin.updateRouting(_serverId, draft.changes);
      applied = true;
    });
    if (applied) {
      dialogs.showBanner(
        appLocalizations.panelExitRoutingApplied,
        level: BannerLevel.success,
      );
    }
    if (mounted) {
      setState(() {
        _applying = false;
        if (saved) {
          _forgetSent(_lineEdits, sentLines);
          _forgetSent(_exitEdits, sentExits);
        }
      });
    }
    return saved;
  }

  void _forgetSent(Map<int, PanelRouteEdit> edits, Map<int, int?> sent) {
    edits.removeWhere(
      (id, edit) => sent.containsKey(id) && sent[id] == edit.to,
    );
  }

  /// True once the page may close: the edits went out or were dropped.
  Future<bool> _leave(PanelRoutingDraft draft) async {
    if (_applying) {
      return false;
    }
    final appLocalizations = context.appLocalizations;
    final apply = await dialogs.showMessage(
      title: appLocalizations.panelExitRoutingPending,
      message: TextSpan(text: appLocalizations.panelExitRoutingLeaveTip),
      confirmText: appLocalizations.panelExitRoutingApply(draft.pending),
      cancelText: appLocalizations.panelExitRoutingDiscard,
    );
    if (apply == null || !mounted) {
      return false;
    }
    if (apply) {
      return _apply(draft);
    }
    _discard();
    return true;
  }

  AsyncValue<_ExitsData> _data() {
    final exits = ref.watch(panelExitsProvider(_serverId));
    final routing = ref.watch(panelRoutingProvider(_serverId));
    final lines = ref.watch(panelLinesProvider(_serverId));
    if (exits.hasValue && routing.hasValue && lines.hasValue) {
      return AsyncData((
        exits: exits.requireValue,
        routing: routing.requireValue,
        lines: lines.requireValue,
      ));
    }
    for (final value in [exits, routing, lines]) {
      if (value.hasError && !value.hasValue && !value.isLoading) {
        return AsyncError(value.error!, value.stackTrace ?? StackTrace.empty);
      }
    }
    return const AsyncLoading();
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    ref.listen(
      panelExitLatenciesProvider(
        _serverId,
      ).select((value) => value.value?.refreshing ?? false),
      (previous, refreshing) {
        if (refreshing && previous != true) {
          restartPolling();
        }
      },
    );
    final data = _data();
    final draft = switch (data.value) {
      final data? => PanelRoutingDraft(
        data.routing,
        lineEdits: _lineEdits,
        exitEdits: _exitEdits,
      ),
      null => null,
    };
    final pending = draft?.pending ?? 0;
    return PopGuard(
      onPop: draft != null && pending > 0 ? (_) => _leave(draft) : null,
      child: PanelBackdrop(
        child: Scaffold(
          backgroundColor: SkyColors.of(context).clear,
          title: appLocalizations.panelExitsAndRouting,
          iconActions: [
            IconButtonData(
              glyph: AppGlyphs.speed,
              tooltip: appLocalizations.panelExitMeasure,
              isLoading: _measuring,
              onPressed: _measuring ? null : _measure,
            ),
            if (draft != null && pending > 0)
              IconButtonData(
                glyph: AppGlyphs.undo,
                tooltip: appLocalizations.panelExitRoutingDiscard,
                onPressed: _applying ? null : _discard,
              ),
            IconButtonData(
              glyph: AppGlyphs.refresh,
              tooltip: appLocalizations.refresh,
              onPressed: _refresh,
            ),
          ],
          confirmationAction: draft != null && pending > 0
              ? IconButtonData(
                  glyph: AppGlyphs.check,
                  tooltip: appLocalizations.panelExitRoutingApply(pending),
                  isLoading: _applying,
                  onPressed: _applying ? null : () => _apply(draft),
                )
              : null,
          body: PanelAsyncBody(
            value: data,
            onRetry: _refresh,
            builder: (data) => _ExitsBody(
              serverId: _serverId,
              data: data,
              draft: draft!,
              onLineExit: (lineId, exitId) =>
                  _setLineExit(draft, lineId, exitId),
              onNextHop: (names, exitId, nextId) =>
                  _setNextHop(draft, names, exitId, nextId),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExitsBody extends StatelessWidget {
  const _ExitsBody({
    required this.serverId,
    required this.data,
    required this.draft,
    required this.onLineExit,
    required this.onNextHop,
  });

  final String serverId;
  final _ExitsData data;
  final PanelRoutingDraft draft;
  final void Function(int lineId, int? exitId) onLineExit;
  final void Function(Map<int, String> names, int exitId, int? nextId)
  onNextHop;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final exits = data.exits;
    final names = {for (final exit in exits) exit.id: exit.name};
    final linesById = {for (final line in data.lines) line.id: line};
    final routedLines = [
      for (final route in data.routing.lines)
        linesById[route.id] ?? PanelLine(id: route.id, name: '#${route.id}'),
    ];
    final addAction = IconButtonData(
      glyph: AppGlyphs.add,
      tooltip: appLocalizations.panelExitAdd,
      onPressed: () => openPanelExitEditor(context, serverId),
    );
    String target(int? exitId) => exitId == null
        ? appLocalizations.panelExitRoutingDirect
        : names[exitId] ?? '#$exitId';
    final liveExits = {
      for (final line in routedLines)
        if (line.enabled) ...draft.chainFrom(draft.lineExit[line.id]),
    };
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: context.listInsets.page().copyWith(
            top: context.contentTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              if (exits.isEmpty)
                SliverToBoxAdapter(
                  child: generateSection(
                    atTop: true,
                    title: appLocalizations.panelExitList,
                    actions: [addAction],
                    items: [
                      DecorationListItem(
                        title: Text(
                          appLocalizations.panelExitEmpty,
                          style: AppTextStyle.body.of(context).toLight,
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                generateSliverSection(
                  atTop: true,
                  title: appLocalizations.panelExitList,
                  actions: [addAction],
                  items: exits,
                  itemBuilder: (exit) => _ExitItem(
                    key: ValueKey(exit.id),
                    serverId: serverId,
                    exit: exit,
                  ),
                ),
                if (routedLines.isNotEmpty)
                  generateSliverSection(
                    title: appLocalizations.panelExitRoutingLines,
                    footer: draft.pending > 0
                        ? appLocalizations.panelExitRoutingApplyHint
                        : appLocalizations.panelExitRoutingLinesHelp,
                    items: routedLines,
                    itemBuilder: (line) => _RouteItem(
                      key: ValueKey(line.id),
                      serverId: serverId,
                      names: names,
                      title: line.name,
                      details: [
                        if (line.protocol.isNotEmpty) ...[
                          panelProtocolLabel(line.protocol, appLocalizations),
                          '${line.port}',
                        ],
                        if (!line.enabled) appLocalizations.disabled,
                      ],
                      chain: draft.chainFrom(draft.lineExit[line.id]),
                      pending: draft.lineChanges.containsKey(line.id),
                      options: [null, for (final exit in exits) exit.id],
                      value: draft.lineExit[line.id],
                      label: target,
                      onChanged: (exitId) => onLineExit(line.id, exitId),
                    ),
                  ),
                generateSliverSection(
                  title: appLocalizations.panelExitRoutingNext,
                  footer: appLocalizations.panelExitRoutingNextHelp,
                  items: exits,
                  itemBuilder: (exit) => _RouteItem(
                    key: ValueKey(exit.id),
                    serverId: serverId,
                    names: names,
                    title: exit.name,
                    details: [
                      if (liveExits.contains(exit.id))
                        appLocalizations.panelExitRoutingLive
                      else
                        appLocalizations.panelExitRoutingIdle,
                    ],
                    chain: draft.chainFrom(draft.exitNext[exit.id]),
                    pending: draft.exitChanges.containsKey(exit.id),
                    options: [
                      null,
                      for (final other in exits)
                        if (other.id != exit.id) other.id,
                    ],
                    value: draft.exitNext[exit.id],
                    label: target,
                    onChanged: (nextId) => onNextHop(names, exit.id, nextId),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ExitItem extends ConsumerWidget {
  const _ExitItem({super.key, required this.serverId, required this.exit});

  final String serverId;
  final PanelExit exit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final (refreshing, latency) = ref.watch(
      panelExitLatenciesProvider(serverId).select(
        (value) => (
          value.value?.refreshing ?? false,
          value.value?.exits.firstWhereOrNull((item) => item.id == exit.id),
        ),
      ),
    );
    final description = panelExitDescription(appLocalizations, exit.summary);
    return ContextMenuRegion(
      menuItems: [
        PopupMenuItem(
          glyph: AppGlyphs.edit,
          label: appLocalizations.edit,
          onPressed: () => openPanelExitEditor(context, serverId, exit: exit),
        ),
        PopupMenuItem(
          glyph: AppGlyphs.copy,
          label: appLocalizations.panelExitDuplicate,
          onPressed: () => copyPanelExit(ref, serverId, exit),
        ),
        PopupMenuItem(
          danger: true,
          glyph: AppGlyphs.delete,
          label: appLocalizations.delete,
          onPressed: () => deletePanelExit(ref, serverId, exit),
        ),
      ],
      child: DecorationListItem(
        leading: GlyphIcon(ProtocolGlyphs.of(exit.summary.protocol)),
        title: Text(exit.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          exit.region.isEmpty
              ? description
              : '${panelExitRegionLabel(appLocalizations, exit.region)} · '
                    '$description',
        ),
        trailing: PanelExitLatencyText(
          latency: latency,
          refreshing: refreshing,
        ),
        onPressed: () => openPanelExitEditor(context, serverId, exit: exit),
      ),
    );
  }
}

class PanelExitLatencyText extends StatelessWidget {
  const PanelExitLatencyText({
    super.key,
    required this.latency,
    required this.refreshing,
    this.style = AppTextStyle.subheadline,
  });

  static const _slowMs = 250;

  final PanelExitLatency? latency;
  final bool refreshing;
  final AppTextStyle style;

  @override
  Widget build(BuildContext context) {
    final latency = this.latency;
    if (latency == null) {
      return const SizedBox.shrink();
    }
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final rttMs = latency.rttMs?.round();
    final (text, color) = switch (latency.unmeasured) {
      'udp' => (appLocalizations.panelExitLatencyUdp, muted),
      'local' => (appLocalizations.panelExitLatencyLocal, muted),
      'inner' => (appLocalizations.panelExitLatencyInner, muted),
      _ when latency.error.isNotEmpty => (
        appLocalizations.panelExitLatencyFailed,
        colorScheme.error,
      ),
      _ when rttMs != null => (
        '$rttMs ms',
        rttMs > _slowMs ? colorScheme.warning : colorScheme.success,
      ),
      _ => (
        refreshing ? appLocalizations.panelExitLatencyMeasuring : '—',
        muted,
      ),
    };
    return Tooltip(
      message: latency.error,
      child: Text(
        text,
        style: style.of(context).toTabular.copyWith(color: color),
      ),
    );
  }
}

class _RouteItem extends ConsumerWidget {
  const _RouteItem({
    super.key,
    required this.serverId,
    required this.names,
    required this.title,
    required this.details,
    required this.chain,
    required this.pending,
    required this.options,
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final String serverId;
  final Map<int, String> names;
  final String title;
  final List<String> details;

  /// The exits the traffic passes from here on, in order.
  final List<int> chain;
  final bool pending;
  final List<int?> options;
  final int? value;
  final String Function(int? exitId) label;
  final ValueChanged<int?> onChanged;

  String _name(int id) => names[id] ?? '#$id';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final unreachable = ref.watch(
      panelExitLatenciesProvider(serverId).select((value) {
        final latencies = value.value?.exits ?? const <PanelExitLatency>[];
        final failed = {
          for (final latency in latencies)
            if (latency.error.isNotEmpty) latency.id,
        };
        return [
          for (final id in chain)
            if (failed.contains(id)) _name(id),
        ].join(appLocalizations.panelRuleListSeparator);
      }),
    );
    final lines = [
      if (details.isNotEmpty) TextSpan(text: details.join(' · ')),
      if (chain.length > 1)
        TextSpan(
          text: [
            ...chain.map(_name),
            appLocalizations.panelExitRoutingDirect,
          ].join(' → '),
        ),
      if (unreachable.isNotEmpty)
        TextSpan(
          text: appLocalizations.panelExitRoutingBroken(unreachable),
          style: TextStyle(color: colorScheme.error),
        ),
      if (pending)
        TextSpan(
          text: appLocalizations.panelExitRoutingPending,
          style: TextStyle(color: colorScheme.warning),
        ),
    ];
    return ListItem<int?>.options(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: lines.isEmpty
          ? null
          : Text.rich(
              TextSpan(
                children: [
                  for (final (index, line) in lines.indexed) ...[
                    if (index > 0) const TextSpan(text: '\n'),
                    line,
                  ],
                ],
              ),
            ),
      options: options,
      value: value,
      textBuilder: label,
      sectionStarts: {?options.elementAtOrNull(1)},
      onChanged: onChanged,
    );
  }
}

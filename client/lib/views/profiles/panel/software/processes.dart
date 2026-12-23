import 'dart:async';
import 'dart:math' as math;

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/host_readings.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/process_names.dart';
import 'package:fl_clash/views/profiles/panel/software/process_table.dart';
import 'package:fl_clash/views/profiles/panel/software/software_slivers.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _pollInterval = Duration(seconds: 3);
const _samples = 60;

/// How many readings a program may still be in once asked to end, the first of
/// them taken at once, before "force" is offered.
const _endPatience = 3;

class PanelProcessesWindow extends StatelessWidget {
  const PanelProcessesWindow({
    super.key,
    required this.serverId,
    this.onOpenTerminal,
  });

  final String serverId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context) {
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: 'htop',
      onOpenTerminal: onOpenTerminal,
      needsRunning: false,
      needsInstalled: false,
      tabs: [
        (
          label: context.appLocalizations.panelAppPurposeHtop,
          builder: (_) => _Processes(serverId: serverId),
        ),
      ],
    );
  }
}

class _Processes extends ConsumerStatefulWidget {
  const _Processes({required this.serverId});

  final String serverId;

  @override
  ConsumerState<_Processes> createState() => _ProcessesState();
}

class _ProcessesState extends ConsumerState<_Processes>
    with WidgetsBindingObserver, ActivePollingMixin<_Processes> {
  final _search = TextEditingController();
  final _cpu = <double>[];
  final _memory = <double>[];
  final _ending = <PanelProcessId, ({String name, int seen})>{};
  var _revision = 0;
  List<PanelProcessRow>? _rows;
  PanelHostHealth? _health;
  Object? _error;
  var _sort = PanelProcessSort.cpu;
  var _descending = true;
  PanelProcessId? _selected;

  @override
  Duration get pollInterval => _pollInterval;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Future<void> poll(PollGuard isCurrent) async {
    try {
      final api = await ref.read(panelApiProvider(widget.serverId).future);
      final health = api.hostHealth().then<PanelHostHealth?>(
        (health) => health,
        onError: (Object _) => null,
      );
      final processes = await api.processes();
      final read = await health;
      if (mounted && isCurrent()) {
        setState(() => _take(processes, read ?? _health));
      }
    } catch (error) {
      if (mounted && isCurrent()) {
        setState(() => _error = error);
      }
    }
  }

  void _take(List<PanelHostProcess> processes, PanelHostHealth? health) {
    final rows = panelProcessRows(
      processes,
      cores: math.max(1, health?.cpus ?? 1),
    );
    _error = null;
    _health = health;
    _rows = _ordered(rows, before: _rows);
    _add(_cpu, rows.fold(0, (sum, row) => sum + row.cpu));
    _add(_memory, health == null ? 0 : panelHostMemoryPercent(health) ?? 0);
    _revision++;
    final present = {for (final row in rows) row.id};
    for (final MapEntry(:key, :value) in [..._ending.entries]) {
      if (present.contains(key)) {
        _ending[key] = (name: value.name, seen: value.seen + 1);
      } else {
        _ending.remove(key);
        dialogs.showBanner(
          context.appLocalizations.panelProcessEnded(value.name),
          level: BannerLevel.success,
        );
      }
    }
    if (!present.contains(_selected)) {
      _selected = null;
    }
  }

  void _add(List<double> values, double value) {
    values.add(value.clamp(0, 100));
    if (values.length > _samples) {
      values.removeAt(0);
    }
  }

  List<PanelProcessRow> _ordered(
    List<PanelProcessRow> rows, {
    List<PanelProcessRow>? before,
  }) => panelOrderProcesses(
    rows,
    sort: _sort,
    descending: _descending,
    titleOf: _titleOf,
    before: [for (final row in before ?? const <PanelProcessRow>[]) row.id],
    held: _selected != null,
  );

  String _titleOf(PanelProcessRow row) => row.tasks > 0
      ? context.appLocalizations.panelProcessKernel
      : panelProcessTitle(context.appLocalizations, row.process);

  void _sortBy(PanelProcessSort sort) => setState(() {
    _descending = sort == _sort ? !_descending : sort != PanelProcessSort.name;
    _sort = sort;
    _rows = _ordered(_rows ?? const []);
  });

  void _select(PanelProcessId id) =>
      setState(() => _selected = _selected == id ? null : id);

  Future<void> _end(PanelHostProcess process, {bool force = false}) async {
    final l = context.appLocalizations;
    final name = panelProcessCalled(l, process);
    final confirmed = await dialogs.showMessage(
      title: force ? l.panelProcessKillAsk(name) : l.panelProcessEndAsk(name),
      message: TextSpan(
        text: force ? l.panelProcessKillTip : l.panelProcessEndTip,
      ),
      confirmText: force ? l.panelProcessKill : l.panelProcessEnd,
      destructive: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final id = (process.pid, process.started);
    setState(() => _ending[id] = (name: name, seen: 0));
    final sent = await panelRun(() async {
      try {
        await ref
            .read(panelDeskProvider.notifier)
            .endProcess(widget.serverId, process, force: force);
      } on PanelException catch (error) {
        final isGone =
            (error.status == 404 && !error.isOutdated) ||
            error.conflictsOn('state');
        if (!isGone) {
          rethrow;
        }
      }
    });
    if (!mounted) {
      return;
    }
    if (!sent) {
      setState(() => _ending.remove(id));
    }
    restartPolling();
  }

  bool _matches(PanelProcessRow row, String query) => [
    _titleOf(row),
    row.process.name,
    row.process.command,
    row.process.user,
    if (row.tasks == 0) '${row.process.pid}',
  ].any((text) => text.toLowerCase().contains(query));

  Widget _gauges() {
    final l = context.appLocalizations;
    final health = _health;
    final cpus = health?.cpus;
    final total = health?.memTotal;
    final available = health?.memAvailable;
    final gauges = [
      _Gauge(
        title: l.panelCpu,
        caption: cpus == null ? '' : l.panelHostCpus(cpus),
        percent: health == null ? null : _cpu.lastOrNull,
        values: _cpu,
        revision: _revision,
      ),
      _Gauge(
        title: l.panelHostMemory,
        caption: total == null || available == null
            ? ''
            : '${(total - available).traffic.show} / ${total.traffic.show}',
        percent: health == null ? null : _memory.lastOrNull,
        values: _memory,
        revision: _revision,
      ),
    ];
    return WidthBuilder(
      builder: (_, width) => width < panelNarrowWidth
          ? Column(spacing: 12, children: gauges)
          : Row(
              spacing: 12,
              children: [for (final gauge in gauges) Expanded(child: gauge)],
            ),
    );
  }

  Widget _tile(PanelProcessRow row) => _ProcessTile(
    key: ValueKey(row.id),
    row: row,
    title: _titleOf(row),
    memoryTotal: _health?.memTotal,
    selected: _selected == row.id,
    ending: _ending.containsKey(row.id),
    stuck: (_ending[row.id]?.seen ?? 0) >= _endPatience,
    onPressed: () => _select(row.id),
    onEnd: (force) => unawaited(_end(row.process, force: force)),
  );

  Widget _table(List<PanelProcessRow> rows) {
    final l = context.appLocalizations;
    final query = _search.text.trim().toLowerCase();
    final shown = query.isEmpty
        ? rows
        : [
            for (final row in rows)
              if (_matches(row, query)) row,
          ];
    return PanelSoftwareSlivers(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              _gauges(),
              SearchField(
                controller: _search,
                fill: context.raisedSurfaceLevel.colorOf(context.colorScheme),
                hintText: l.search,
                onChanged: (_) => setState(() {}),
              ),
              if (shown.isNotEmpty)
                _TableHead(
                  sort: _sort,
                  descending: _descending,
                  onSort: _sortBy,
                ),
            ],
          ),
        ),
        if (shown.isEmpty)
          SliverToBoxAdapter(
            child: PanelEmptyState(
              glyph: AppGlyphs.search,
              title: l.noSearchResults,
            ),
          )
        else
          generateSliverSection(
            atTop: true,
            last: true,
            items: shown,
            itemBuilder: _tile,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final error = _error;
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: rows != null
          ? AsyncData(rows)
          : error != null
          ? AsyncError<List<PanelProcessRow>>(error, StackTrace.empty)
          : const AsyncLoading<List<PanelProcessRow>>(),
      onRetry: () {
        setState(() => _error = null);
        restartPolling();
      },
      builder: _table,
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({
    required this.title,
    required this.caption,
    required this.percent,
    required this.values,
    required this.revision,
  });

  final String title;
  final String caption;

  /// Null while the server's own readings are out of reach.
  final double? percent;
  final List<double> values;
  final int revision;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final percent = this.percent;
    final share = (percent ?? 0) / 100;
    final color =
        PanelTone.ofLoad(share).colorOf(colorScheme) ?? colorScheme.primary;
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          spacing: 14,
          children: [
            PanelRing(
              size: 80,
              share: share,
              value: percent == null ? '—' : '${percent.round()}%',
              color: color,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Text(title, style: DashboardText.rowTitle(context)),
                      Expanded(
                        child: Text(
                          caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: DashboardText.label(context),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 48,
                    child: RepaintBoundary(
                      child: ClipRSuperellipse(
                        borderRadius: AppRadius.all(AppCorner.sm),
                        child: LineChart(
                          values: values,
                          revision: revision,
                          capacity: _samples,
                          minScale: 100,
                          baselineRatio: 1,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How wide the two readings of a row and their heads are.
({double cpu, double memory, double gap}) _columnsOf(BuildContext context) =>
    ViewScope.isMobileOf(context)
    ? (cpu: 52, memory: 60, gap: 10)
    : (cpu: 96, memory: 96, gap: 24);

class _TableHead extends StatelessWidget {
  const _TableHead({
    required this.sort,
    required this.descending,
    required this.onSort,
  });

  final PanelProcessSort sort;
  final bool descending;
  final ValueChanged<PanelProcessSort> onSort;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final columns = _columnsOf(context);
    Widget cell(PanelProcessSort column, String label) => RecordHeaderCell(
      label: label,
      end: column != PanelProcessSort.name,
      style: DashboardText.label(context),
      inset: 0,
      descending: column == sort ? descending : null,
      onTap: () => onSort(column),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.listInsets.leading),
      child: SizedBox(
        height: 28.ap(context),
        child: Row(
          spacing: columns.gap,
          children: [
            Expanded(child: cell(PanelProcessSort.name, l.panelProcessName)),
            SizedBox(
              width: columns.cpu,
              child: cell(PanelProcessSort.cpu, l.panelCpu),
            ),
            SizedBox(
              width: columns.memory,
              child: cell(PanelProcessSort.memory, l.panelHostMemory),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProcessTile extends StatelessWidget {
  const _ProcessTile({
    super.key,
    required this.row,
    required this.title,
    required this.memoryTotal,
    required this.selected,
    required this.ending,
    required this.stuck,
    required this.onPressed,
    required this.onEnd,
  });

  static const _iconSize = 32.0;
  static const _iconGap = 10.0;

  final PanelProcessRow row;
  final String title;
  final int? memoryTotal;
  final bool selected;
  final bool ending;

  /// Asked to end a while ago, and still there.
  final bool stuck;
  final VoidCallback onPressed;
  final ValueChanged<bool> onEnd;

  void _reveal(BuildContext context) => unawaited(
    Scrollable.ensureVisible(
      context,
      duration: context.motionDuration(commonDuration),
      curve: Easing.standard,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    ),
  );

  Widget _icon(BuildContext context, {required bool harmful}) {
    final colorScheme = context.colorScheme;
    final glyph = row.tasks > 0
        ? PanelProcessKind.kernel.glyph
        : panelProcessKind(row.process)?.glyph ?? AppGlyphs.appsList;
    return SizedBox.square(
      dimension: _iconSize,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: harmful
              ? colorScheme.errorContainer
              : SurfaceLevel.inset.colorOf(colorScheme),
          shape: AppShape.all(AppCorner.sm),
        ),
        child: Center(
          child: GlyphIcon(
            glyph,
            size: 18,
            color: harmful
                ? colorScheme.onErrorContainer
                : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _name(BuildContext context, {required bool harmful}) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final process = row.process;
    final role = panelProcessRole(l, process.role);
    final detail = row.tasks > 0
        ? l.panelProcessKernelTasks(row.tasks)
        : process.name == title
        ? ''
        : process.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: DashboardText.rowTitle(
            context,
          ).copyWith(color: harmful ? colorScheme.error : null),
        ),
        if (detail.isNotEmpty || role != null)
          Row(
            spacing: 6,
            children: [
              if (detail.isNotEmpty)
                Flexible(
                  child: Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DashboardText.label(context),
                  ),
                ),
              if (role != null && role != title)
                TonalChip(
                  label: role,
                  color: SurfaceLevel.inset.colorOf(colorScheme),
                  foregroundColor: colorScheme.onSurfaceVariant,
                ),
              if (role != null)
                GlyphIcon(
                  AppGlyphs.lock,
                  size: 12,
                  color: colorScheme.onSurfaceVariant,
                ),
            ],
          ),
      ],
    );
  }

  Widget _details(BuildContext context) {
    final l = context.appLocalizations;
    final process = row.process;
    final muted = AppTextStyle.footnote
        .of(context)
        .copyWith(color: context.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        const SizedBox(height: 2),
        if (process.command.isNotEmpty)
          Text(
            process.command,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.footnote.of(context).toJetBrainsMono,
          ),
        if (row.tasks == 0)
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              if (process.user.isNotEmpty)
                Text('${l.account} ${process.user}', style: muted),
              Text(
                '${l.panelProcessPid} ${process.pid}',
                style: muted.toTabular,
              ),
            ],
          ),
        if (process.role.isNotEmpty)
          Row(
            spacing: 6,
            children: [
              GlyphIcon(AppGlyphs.lock, size: 15, color: muted.color),
              Expanded(
                child: Text(
                  panelProcessKeepReason(l, process.role),
                  style: muted,
                ),
              ),
            ],
          )
        else if (stuck)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l.panelProcessStuck, style: muted),
              TonalButton(
                glyph: AppGlyphs.stopLarge,
                label: l.panelProcessKill,
                onPressed: () => onEnd(true),
              ),
            ],
          )
        else if (ending)
          Row(
            spacing: 8,
            children: [
              const ActivityIndicator(size: 18),
              Text(l.panelProcessEnding, style: muted),
            ],
          )
        else
          TonalButton(
            glyph: AppGlyphs.stopLarge,
            label: l.panelProcessEnd,
            onPressed: () => onEnd(false),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final columns = _columnsOf(context);
    final harmful = panelProcessKind(row.process) == PanelProcessKind.miner;
    final total = memoryTotal;
    return DecorationListItem(
      onPressed: onPressed,
      isSelected: selected,
      minVerticalPadding: 9,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            spacing: columns.gap,
            children: [
              Expanded(
                child: Row(
                  spacing: _iconGap,
                  children: [
                    _icon(context, harmful: harmful),
                    Expanded(child: _name(context, harmful: harmful)),
                  ],
                ),
              ),
              _Usage(
                width: columns.cpu,
                text: '${row.cpu.toStringAsFixed(row.cpu < 9.95 ? 1 : 0)}%',
                share: row.cpu / 100,
              ),
              _Usage(
                width: columns.memory,
                text: row.tasks > 0 ? '—' : row.memory.traffic.show,
                share: total == null || total <= 0 ? 0 : row.memory / total,
              ),
            ],
          ),
          AnimatedSize(
            duration: context.motionDuration(commonDuration),
            curve: Easing.standard,
            alignment: Alignment.topCenter,
            onEnd: selected ? () => _reveal(context) : null,
            child: selected
                ? Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: _iconSize + _iconGap,
                    ),
                    child: _details(context),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// A reading over a bar of how much of the server it takes.
class _Usage extends StatelessWidget {
  const _Usage({required this.width, required this.text, required this.share});

  final double width;
  final String text;
  final double share;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          Text(
            text,
            maxLines: 1,
            textAlign: TextAlign.end,
            style: AppTextStyle.footnote.of(context).toTabular,
          ),
          SizedBox(
            height: 4,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: SurfaceLevel.inset.colorOf(colorScheme),
                shape: AppShape.full,
              ),
              child: FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: share.clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color:
                        PanelTone.ofLoad(share).colorOf(colorScheme) ??
                        colorScheme.primary,
                    shape: AppShape.full,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/app_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/docker_apps.dart';
import 'package:fl_clash/views/profiles/panel/software/docker_images.dart';
import 'package:fl_clash/views/profiles/panel/software/docker_status.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _pollInterval = Duration(seconds: 15);
const _statsPollInterval = Duration(seconds: 5);

/// The panel leaves the usage out while it still counts it.
const _countingPollInterval = Duration(seconds: 3);
const _gap = 12.0;
const _ringSize = 132.0;
const _runningWidth = 232.0;
const _maxMeters = 8;
const _maxTroubles = 3;
const _cleanable = {'images', 'cache'};

class PanelDockerWindow extends ConsumerWidget {
  const PanelDockerWindow({
    super.key,
    required this.serverId,
    this.onOpenTerminal,
  });

  final String serverId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final docker = panelDockerProvider(serverId);
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: 'docker',
      onOpenTerminal: onOpenTerminal,
      foreign: ref.watch(
        docker.select((value) => value.value?.installed ?? false),
      ),
      onRefresh: () => ref
        ..invalidate(docker)
        ..invalidate(panelDockerStatsProvider(serverId)),
      tabs: [
        (
          label: l.overview,
          builder: (_) => _DockerTab(
            serverId: serverId,
            builder: (docker) => _Overview(serverId: serverId, docker: docker),
          ),
        ),
        (
          label: l.panelApps,
          builder: (_) => _DockerTab(
            serverId: serverId,
            builder: (docker) => PanelDockerApps(
              serverId: serverId,
              containers: docker.containers,
            ),
          ),
        ),
        (
          label: l.panelDockerImages,
          builder: (_) => _DockerTab(
            serverId: serverId,
            builder: (docker) =>
                PanelDockerImages(serverId: serverId, images: docker.images),
          ),
        ),
      ],
    );
  }
}

/// A tab over what Docker holds, read again while it shows.
class _DockerTab extends ConsumerStatefulWidget {
  const _DockerTab({required this.serverId, required this.builder});

  final String serverId;
  final Widget Function(PanelDocker docker) builder;

  @override
  ConsumerState<_DockerTab> createState() => _DockerTabState();
}

class _DockerTabState extends ConsumerState<_DockerTab>
    with WidgetsBindingObserver, ActivePollingMixin<_DockerTab> {
  PanelDockerProvider get _provider => panelDockerProvider(widget.serverId);

  static bool _isCounting(AsyncValue<PanelDocker> value) =>
      switch (value.value) {
        final docker? => docker.running && docker.usage.isEmpty,
        null => false,
      };

  @override
  void initState() {
    super.initState();
    ref.listenManual(_provider.select(_isCounting), (_, _) => restartPolling());
  }

  @override
  Duration get pollInterval =>
      _isCounting(ref.read(_provider)) ? _countingPollInterval : _pollInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) {
    final value = ref.read(_provider);
    if (!value.hasValue || value.isLoading) {
      return Future.value();
    }
    return ref.refresh(_provider.future);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: ref.watch(_provider),
      onRetry: () => ref.invalidate(_provider),
      builder: (docker) => docker.running
          ? widget.builder(docker)
          : PanelEmptyState(
              glyph: AppGlyphs.power,
              title: l.panelAppNotRunning(panelAppName('docker')),
            ),
    );
  }
}

class _Overview extends ConsumerStatefulWidget {
  const _Overview({required this.serverId, required this.docker});

  final String serverId;
  final PanelDocker docker;

  @override
  ConsumerState<_Overview> createState() => _OverviewState();
}

class _OverviewState extends ConsumerState<_Overview> {
  var _cleaning = false;

  Future<void> _clean(int freeable) async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: l.panelDockerClean,
      message: TextSpan(text: l.panelDockerCleanConfirm(freeable.traffic.show)),
      confirmText: l.panelDockerClean,
      destructive: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final desk = ref.read(panelDeskProvider.notifier);
    setState(() => _cleaning = true);
    int? freed;
    await panelRun(() async => freed = await desk.pruneDocker(widget.serverId));
    if (freed case final freed?) {
      dialogs.showBanner(
        l.panelDockerCleaned(freed.traffic.show),
        level: BannerLevel.success,
      );
    }
    if (mounted) {
      setState(() => _cleaning = false);
    }
  }

  Widget _trouble(
    PanelDockerContainer container,
    PanelDockerState state, {
    required bool narrow,
  }) {
    final name = panelDockerName(container);
    return DecorationListItem(
      leading: PanelAppIcon(monogram: name, size: 40),
      title: PanelDockerTitle(name: name, status: state.status),
      subtitle: state.detail.isEmpty ? null : Text(state.detail),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (!narrow) Text(context.appLocalizations.panelDockerSeeLog),
          const DisclosureIndicator(),
        ],
      ),
      onPressed: () => openPanelDockerLog(context, widget.serverId, container),
    );
  }

  Widget _running() {
    final l = context.appLocalizations;
    final containers = widget.docker.containers;
    final up = containers.where((item) => item.state == 'running').length;
    return PanelBlock(
      title: l.panelDockerAppsHeading,
      detail: l.panelDockerTotal(containers.length),
      child: Center(
        child: PanelRing(
          size: _ringSize,
          share: containers.isEmpty ? 0 : up / containers.length,
          value: '$up',
          label: l.running,
        ),
      ),
    );
  }

  Widget _space() {
    final l = context.appLocalizations;
    final usage = {for (final item in widget.docker.usage) item.kind: item};
    int sizeOf(String kind) => usage[kind]?.size ?? 0;
    final freeable = _cleanable.fold(
      0,
      (sum, kind) => sum + (usage[kind]?.reclaimable ?? 0),
    );
    return PanelBlock(
      title: l.panelDockerSpace,
      detail: usage.isEmpty
          ? l.panelDockerSpaceCounting
          : freeable == 0
          ? l.panelDockerNothingToFree
          : l.panelDockerCanFree(freeable.traffic.show),
      trailing: TonalButton(
        size: TonalButtonSize.compact,
        glyph: AppGlyphs.broom,
        label: _cleaning ? l.panelDockerCleaning : l.panelDockerClean,
        onPressed: _cleaning || freeable == 0
            ? null
            : () => unawaited(_clean(freeable)),
      ),
      child: usage.isEmpty
          ? const SizedBox(
              height: _ringSize,
              child: Center(child: ActivityIndicator()),
            )
          : PanelDonut(
              size: _ringSize,
              total: usage.keys
                  .fold(0, (sum, kind) => sum + sizeOf(kind))
                  .traffic
                  .show,
              shares: [
                for (final (kind, label) in [
                  ('images', l.panelDockerImagesHeading),
                  ('volumes', l.panelDockerAppData),
                  ('containers', l.panelDockerAppFiles),
                  ('cache', l.panelDockerCache),
                ])
                  (
                    label: label,
                    value: sizeOf(kind),
                    text: sizeOf(kind).traffic.show,
                  ),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final containers = widget.docker.containers;
    final troubles = [
      for (final container in containers)
        (container, panelDockerState(l, container)),
    ].where((item) => item.$2.troubled).take(_maxTroubles).toList();
    final running = [
      for (final container in containers)
        if (container.state == 'running') container,
    ];
    return PanelSoftwarePage(
      gap: _gap,
      children: [
        if (troubles.isNotEmpty)
          WidthBuilder(
            builder: (_, width) => generateGroup([
              for (final (container, state) in troubles)
                _trouble(container, state, narrow: width < panelNarrowWidth),
            ]),
          ),
        WidthBuilder(
          builder: (_, width) => width < panelNarrowWidth
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: _gap,
                  children: [_running(), _space()],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: _gap,
                  children: [
                    SizedBox(width: _runningWidth, child: _running()),
                    Expanded(child: _space()),
                  ],
                ),
        ),
        if (running.isNotEmpty)
          _AppLoad(serverId: widget.serverId, containers: running),
      ],
    );
  }
}

/// What each running app takes of the processor and of memory, on its own
/// clock: Docker watches them for about two seconds before it answers.
class _AppLoad extends ConsumerStatefulWidget {
  const _AppLoad({required this.serverId, required this.containers});

  final String serverId;
  final List<PanelDockerContainer> containers;

  @override
  ConsumerState<_AppLoad> createState() => _AppLoadState();
}

class _AppLoadState extends ConsumerState<_AppLoad>
    with WidgetsBindingObserver, ActivePollingMixin<_AppLoad> {
  PanelDockerStatsProvider get _provider =>
      panelDockerStatsProvider(widget.serverId);

  @override
  Duration get pollInterval => _statsPollInterval;

  @override
  bool get pollOnStart => false;

  @override
  Future<void> poll(PollGuard isCurrent) {
    final value = ref.read(_provider);
    if (!value.hasValue || value.isLoading) {
      return Future.value();
    }
    return ref.refresh(_provider.future);
  }

  static String _percent(double value) =>
      '${value.toStringAsFixed(value < 10 ? 1 : 0)}%';

  Widget _meters({
    required String title,
    required Map<String, PanelDockerStats>? stats,
    required num Function(PanelDockerStats stats) amount,
    required double Function(PanelDockerStats stats) share,
    required String Function(PanelDockerStats stats) text,
  }) {
    var shown = widget.containers;
    if (shown.length > _maxMeters) {
      num amountOf(PanelDockerContainer container) =>
          switch (stats?[container.id]) {
            final stats? => amount(stats),
            null => 0,
          };
      final busiest = shown.sorted(
        (a, b) => amountOf(b).compareTo(amountOf(a)),
      );
      shown = busiest.take(_maxMeters).toList();
    }
    return PanelBlock(
      title: title,
      child: Column(
        spacing: 14,
        children: [
          for (final container in shown)
            () {
              final own = stats?[container.id];
              final used = own == null ? 0.0 : share(own);
              final name = panelDockerName(container);
              return PanelMeter(
                key: ValueKey(container.id),
                leading: PanelAppIcon(monogram: name, size: 32),
                label: name,
                value: own != null
                    ? text(own)
                    : stats == null
                    ? '…'
                    : '—',
                share: used,
                color: PanelTone.ofLoad(used).colorOf(context.colorScheme),
              );
            }(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final value = ref.watch(_provider);
    final error = value.hasValue ? null : value.error;
    if (error != null && !value.isLoading) {
      return PanelNotice(
        title: l.panelLoadFailed,
        message: panelErrorMessage(error),
        action: TonalButton(
          size: TonalButtonSize.compact,
          glyph: AppGlyphs.refresh,
          label: l.retry,
          onPressed: () => ref.invalidate(_provider),
        ),
      );
    }
    final list = value.value;
    final stats = list == null
        ? null
        : {for (final item in list) item.id: item};
    // One core busy is 100, so apps on several can pass it.
    final cores = math.max(
      1,
      ((list ?? const []).fold<double>(
                0,
                (peak, item) => math.max(peak, item.cpuPercent),
              ) /
              100)
          .ceil(),
    );
    final processor = _meters(
      title: l.panelCpu,
      stats: stats,
      amount: (stats) => stats.cpuPercent,
      share: (stats) => stats.cpuPercent / 100 / cores,
      text: (stats) => _percent(stats.cpuPercent),
    );
    final memory = _meters(
      title: l.panelHostMemory,
      stats: stats,
      amount: (stats) => stats.memUsed,
      share: (stats) =>
          stats.memLimit == 0 ? 0 : stats.memUsed / stats.memLimit,
      text: (stats) => stats.memUsed.traffic.show,
    );
    return WidthBuilder(
      builder: (_, width) => width < panelNarrowWidth
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _gap,
              children: [processor, memory],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: _gap,
              children: [
                Expanded(child: processor),
                Expanded(child: memory),
              ],
            ),
    );
  }
}

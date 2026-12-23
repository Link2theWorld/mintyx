import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/deploy_panel_server.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_charts.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_gauge.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_problems.dart';
import 'package:fl_clash/views/profiles/panel/software/iperf3_tester.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _defaultPort = 5201;

/// What one 1080p stream takes, in bits a second.
const _videoRate = 8e6;
const _gaugeSize = 252.0;
const _stageHeight = 276.0;
const _videosHeight = 24.0;

class PanelIperf3Window extends ConsumerWidget {
  const PanelIperf3Window({
    super.key,
    required this.serverId,
    this.onOpenTerminal,
  });

  final String serverId;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: 'iperf3',
      onOpenTerminal: onOpenTerminal,
      needsRunning: false,
      onRefresh: () => ref.invalidate(panelIperf3Provider),
      tabs: [(label: '', builder: (_) => _SpeedPage(serverId: serverId))],
    );
  }
}

class _SpeedPage extends ConsumerStatefulWidget {
  const _SpeedPage({required this.serverId});

  final String serverId;

  @override
  ConsumerState<_SpeedPage> createState() => _SpeedPageState();
}

class _SpeedPageState extends ConsumerState<_SpeedPage> {
  late bool _elsewhere;
  String? _peerId;
  late final TextEditingController _host;
  late final TextEditingController _port;
  String? _invalid;

  PanelSpeedTester get _tester =>
      ref.read(panelSpeedTesterProvider(widget.serverId).notifier);

  @override
  void initState() {
    super.initState();
    final state = ref.read(panelSpeedTesterProvider(widget.serverId));
    final last = state.record?.target ?? state.history.firstOrNull?.target;
    _elsewhere = last != null && last.serverId == null;
    _peerId = last?.serverId;
    _host = TextEditingController(text: _elsewhere ? last?.host : null);
    _port = TextEditingController(
      text: '${_elsewhere ? last?.port : _defaultPort}',
    );
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  void _choose(VoidCallback change) {
    setState(() {
      change();
      _invalid = null;
    });
    _tester.forget();
  }

  void _start(PanelServer? peer) {
    FocusScope.of(context).unfocus();
    final l = context.appLocalizations;
    if (!_elsewhere) {
      if (peer != null) {
        unawaited(_tester.start(PanelSpeedTarget.server(peer.id, peer.name)));
      }
      return;
    }
    final host = _host.text.trim();
    final port = int.tryParse(_port.text);
    final invalid = host.isEmpty || host.contains(RegExp(r'[\s/]'))
        ? l.invalidHostContent
        : port == null || port < 1 || port > 65535
        ? l.panelLinePortInvalid
        : null;
    setState(() => _invalid = invalid);
    if (invalid == null) {
      unawaited(_tester.start(PanelSpeedTarget.address(host, port!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = panelIperf3Provider(widget.serverId);
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      builder: (_) => _page(),
    );
  }

  Widget _page() {
    final l = context.appLocalizations;
    final servers = ref.watch(panelServersProvider);
    final speed = ref.watch(panelSpeedTesterProvider(widget.serverId));
    final others = [
      for (final server in servers)
        if (server.id != widget.serverId) server,
    ];
    final peer =
        others.firstWhereOrNull((server) => server.id == _peerId) ??
        others.firstOrNull;
    final record = speed.record;
    final lines =
        record != null &&
        PanelSpeedWay.values.any(
          (way) => record.of(way)?.samples.isNotEmpty ?? false,
        );
    return PanelSoftwarePage(
      children: [
        Card(
          inert: true,
          radius: AppCorner.lg,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              IgnorePointer(
                ignoring: speed.isBusy,
                child: Center(
                  child: SegmentedControl<bool>(
                    size: TonalButtonSize.compact,
                    segments: [
                      (false, l.panelSpeedServers),
                      (true, l.panelSpeedElsewhere),
                    ],
                    value: _elsewhere,
                    onChanged: (value) => _choose(() => _elsewhere = value),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (_elsewhere)
                _AddressFields(
                  host: _host,
                  port: _port,
                  enabled: !speed.isBusy,
                  invalid: _invalid,
                  onChanged: () {
                    if (_invalid != null || speed.error != null) {
                      _choose(() {});
                    }
                  },
                  onSubmitted: () => _start(null),
                ),
              if (_elsewhere || peer != null)
                _Machines(
                  here:
                      ref.watch(panelServerProvider(widget.serverId))?.name ??
                      '',
                  peer: _elsewhere ? null : peer,
                  peers: others,
                  locked: speed.isBusy,
                  speed: speed,
                  onPeer: (id) => _choose(() => _peerId = id),
                ),
              const SizedBox(height: 10),
              _stage(speed, peer),
            ],
          ),
        ),
        if (record != null && lines)
          PanelBlock(
            title: l.panelSpeedEverySecond,
            child: PanelSpeedLines(record: record),
          ),
        if (speed.history.length > 1) _History(records: speed.history),
      ],
    );
  }

  Widget _stage(PanelSpeedState speed, PanelServer? peer) {
    final l = context.appLocalizations;
    if (speed.isInstalling && peer != null) {
      return _Stage(
        picture: const ActivityIndicator(size: 28),
        title: l.panelSpeedPeerInstalling(peer.name),
      );
    }
    if (speed.isBusy) {
      return _dial(speed, peer);
    }
    if (!_elsewhere && peer == null) {
      return _Stage(
        glyph: AppGlyphs.dns,
        title: l.panelSpeedAlone,
        message: l.panelSpeedAloneTip,
        action: TonalButton(
          glyph: AppGlyphs.edit,
          label: l.panelSpeedUseAddress,
          onPressed: () => _choose(() => _elsewhere = true),
        ),
      );
    }
    final error = speed.error;
    if (error != null) {
      final target = _elsewhere || peer == null
          ? PanelSpeedTarget.address(_host.text.trim(), _defaultPort)
          : PanelSpeedTarget.server(peer.id, peer.name);
      return _problem(
        panelSpeedProblem(l, target, error),
        peer,
        retry: () => _start(peer),
      );
    }
    if (_elsewhere || peer == null) {
      return _dial(speed, peer);
    }
    final there = ref.watch(panelIperf3Provider(peer.id));
    final failure = there.hasValue ? null : there.error;
    if (failure != null) {
      return _problem(
        panelSpeedPeerProblem(l, peer.name, failure),
        peer,
        retry: () => ref.invalidate(panelIperf3Provider(peer.id)),
      );
    }
    return switch (there.value) {
      PanelIperf3(supported: false) => _Stage(
        glyph: AppGlyphs.block,
        title: l.panelSpeedPeerMissing(peer.name),
        message: l.panelAppUnsupported,
      ),
      PanelIperf3(installed: false) => _Stage(
        glyph: AppGlyphs.cloudDownload,
        title: l.panelSpeedPeerMissing(peer.name),
        message: l.panelSpeedPeerMissingTip,
        action: FilledButton.icon(
          onPressed: () => panelRun(
            () =>
                _tester.installOn(PanelSpeedTarget.server(peer.id, peer.name)),
          ),
          icon: const GlyphIcon(AppGlyphs.cloudDownload, fill: 1),
          label: Text(l.panelSpeedPeerInstall),
        ),
      ),
      final ready => _dial(speed, peer, ready: ready != null),
    };
  }

  Widget _problem(
    PanelSpeedProblem problem,
    PanelServer? peer, {
    required VoidCallback retry,
  }) {
    final l = context.appLocalizations;
    final upgrades =
        problem.outdated &&
        peer != null &&
        ref.watch(secretStoreProvider) != null &&
        canRepairPanelServerOverSsh(peer);
    return _Stage(
      glyph: AppGlyphs.warning,
      color: context.colorScheme.warning,
      title: problem.title,
      message: problem.message,
      action: upgrades
          ? FilledButton.icon(
              onPressed: () async {
                await showUpgradePanelServerSheet(context, peer);
                if (mounted) {
                  _tester.forget();
                  ref.invalidate(panelIperf3Provider(peer.id));
                }
              },
              icon: const GlyphIcon(AppGlyphs.cloudSync, fill: 1),
              label: Text(l.mintyxUpgradeTitle),
            )
          : FilledButton.icon(
              onPressed: retry,
              icon: const GlyphIcon(AppGlyphs.refresh, fill: 1),
              label: Text(l.retry),
            ),
    );
  }

  Widget _dial(PanelSpeedState speed, PanelServer? peer, {bool ready = true}) {
    final l = context.appLocalizations;
    final muted = context.colorScheme.onSurfaceVariant;
    final caption = AppTextStyle.footnote.of(context).copyWith(color: muted);
    final record = speed.record;
    final reading = record?.of(speed.way)?.bitsPerSecond;
    final down = speed.way == PanelSpeedWay.down;
    final rates = [
      for (final way in PanelSpeedWay.values) ?record?.of(way)?.bitsPerSecond,
    ];
    final videos = speed.isBusy || rates.isEmpty
        ? null
        : rates.reduce(math.min) ~/ _videoRate;
    return Column(
      children: [
        PanelSpeedGauge(
          size: _gaugeSize,
          reading: reading,
          waiting: speed.isBusy && reading == null,
          caption: reading != null
              ? Text(down ? l.download : l.upload, style: caption)
              : speed.phase == PanelSpeedPhase.testing
              ? _Countdown(
                  key: ValueKey(speed.way),
                  since: speed.since,
                  title: down ? l.panelSpeedDown : l.panelSpeedUp,
                )
              : speed.isBusy
              ? Text(l.panelSpeedPreparing, style: caption)
              : const SizedBox.shrink(),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _videosHeight),
          child: videos == null
              ? null
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 6,
                  children: [
                    GlyphIcon(AppGlyphs.play, size: 16, color: muted),
                    Flexible(
                      child: Text(
                        videos == 0
                            ? l.panelSpeedVideosNone
                            : l.panelSpeedVideos(videos),
                        style: AppTextStyle.subheadline.of(context),
                      ),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: TonalButtonSize.section.button,
          child: Center(
            child: speed.isBusy
                ? TonalButton(
                    glyph: AppGlyphs.stopLarge,
                    label: l.cancel,
                    onPressed: _tester.cancel,
                  )
                : FilledButton.icon(
                    onPressed: ready ? () => _start(peer) : null,
                    icon: const GlyphIcon(AppGlyphs.speed, fill: 1),
                    label: Text(
                      rates.isEmpty ? l.panelSpeedStart : l.panelSpeedAgain,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          speed.isBusy || record == null || rates.isEmpty
              ? l.panelSpeedCosts
              : l.panelSpeedCost(record.bytes.traffic.show),
          style: caption,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// A test always takes about as long, so the wait can be counted down though
/// nothing of the result is known yet.
class _Countdown extends StatefulWidget {
  const _Countdown({super.key, required this.since, required this.title});

  /// Earlier than this was built where the window was opened mid-test.
  final DateTime? since;
  final String title;

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  late final Timer _timer;
  late int _left;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final gone = now.difference(widget.since ?? now);
    _left = panelSpeedRunTime.inSeconds - gone.inSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _left--);
      if (_left <= 0) {
        timer.cancel();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        Text(
          widget.title,
          style: AppTextStyle.headline.of(context),
          textAlign: TextAlign.center,
        ),
        Text(
          _left > 0 ? l.panelSpeedSecondsLeft(_left) : l.panelSpeedAlmost,
          style: DashboardText.label(context).toTabular,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

/// Stands where the dial does while there is something to sort out first.
class _Stage extends StatelessWidget {
  const _Stage({
    this.glyph = AppGlyphs.info,
    this.picture,
    this.color,
    required this.title,
    this.message,
    this.action,
  });

  final Glyph glyph;
  final Widget? picture;
  final Color? color;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final muted = context.colorScheme.onSurfaceVariant;
    final message = this.message;
    final action = this.action;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _stageHeight),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              picture ?? GlyphIcon(glyph, size: 40, color: color ?? muted),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyle.headline.of(context),
              ),
              if (message != null) ...[
                const SizedBox(height: 4),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.subheadline
                      .of(context)
                      .copyWith(color: muted),
                ),
              ],
              if (action != null) ...[const SizedBox(height: 18), action],
            ],
          ),
        ),
      ),
    );
  }
}

class _AddressFields extends StatelessWidget {
  const _AddressFields({
    required this.host,
    required this.port,
    required this.enabled,
    required this.invalid,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController host;
  final TextEditingController port;
  final bool enabled;
  final String? invalid;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final invalid = this.invalid;
    Widget field(
      TextEditingController controller,
      String hint,
      TextInputType keyboardType, [
      List<TextInputFormatter>? formatters,
    ]) => FilledInputTheme(
      borderRadius: AppRadius.md,
      fillColor: context.raisedSurfaceLevel.colorOf(context.colorScheme),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: TextField(
        controller: controller,
        enabled: enabled,
        autocorrect: false,
        keyboardType: keyboardType,
        inputFormatters: formatters,
        style: AppTextStyle.callout.of(context),
        decoration: InputDecoration(hintText: hint),
        onChanged: (_) => onChanged(),
        onSubmitted: (_) => onSubmitted(),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Row(
                spacing: 10,
                children: [
                  Expanded(child: field(host, l.address, TextInputType.url)),
                  SizedBox(
                    width: 92,
                    child: field(port, l.port, TextInputType.number, [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(5),
                    ]),
                  ),
                ],
              ),
              if (invalid != null)
                Text(
                  invalid,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: context.colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// This server, the machine at the other end, and what runs between them.
class _Machines extends StatelessWidget {
  const _Machines({
    required this.here,
    required this.peer,
    required this.peers,
    required this.locked,
    required this.speed,
    required this.onPeer,
  });

  final String here;

  /// Null for an address.
  final PanelServer? peer;
  final List<PanelServer> peers;
  final bool locked;
  final PanelSpeedState speed;
  final ValueChanged<String> onPeer;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final peer = this.peer;
    final link = PanelSpeedLink(
      record: speed.record,
      testing: speed.phase == PanelSpeedPhase.testing ? speed.way : null,
    );
    final there = peer == null || peers.length < 2
        ? _Machine(
            glyph: peer == null ? AppGlyphs.proxies : AppGlyphs.dns,
            name: peer?.name ?? l.panelSpeedThere,
            role: peer == null ? null : l.panelSpeedThere,
          )
        : PopupAnchor(
            targetBuilder: (open) => _Machine(
              glyph: AppGlyphs.dns,
              name: peer.name,
              role: l.panelSpeedThere,
              onPressed: locked ? null : open,
              picks: true,
            ),
            popupBuilder: (_) => PopupMenu(
              items: [
                for (final server in peers)
                  PopupMenuItem(
                    label: server.name,
                    checked: server.id == peer.id,
                    onPressed: () => onPeer(server.id),
                  ),
              ],
            ),
          );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            _Machine(glyph: AppGlyphs.dns, name: here, role: l.panelSpeedHere),
            Expanded(child: link),
            there,
          ],
        ),
      ),
    );
  }
}

class _Machine extends StatelessWidget {
  const _Machine({
    required this.glyph,
    required this.name,
    this.role,
    this.onPressed,
    this.picks = false,
  });

  final Glyph glyph;
  final String name;
  final String? role;
  final VoidCallback? onPressed;
  final bool picks;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final role = this.role;
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox.square(
            dimension: 40,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: SurfaceLevel.inset.colorOf(colorScheme),
                shape: AppShape.full,
              ),
              child: Center(child: GlyphIcon(glyph, size: 22, color: muted)),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.footnote.of(context, emphasized: true),
                ),
              ),
              if (picks) GlyphIcon(AppGlyphs.picker, size: 14, color: muted),
            ],
          ),
          if (role != null)
            Text(
              role,
              textAlign: TextAlign.center,
              style: AppTextStyle.caption2.of(context).copyWith(color: muted),
            ),
        ],
      ),
    );
    return SizedBox(
      width: 92,
      child: picks
          ? Card(
              radius: AppCorner.md,
              padding: EdgeInsets.zero,
              onPressed: onPressed,
              child: body,
            )
          : body,
    );
  }
}

/// The last few tests beside each other, their bars on one scale.
class _History extends StatelessWidget {
  const _History({required this.records});

  final List<PanelSpeedRecord> records;

  static String _time(DateTime at) =>
      '${at.hour}:${at.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final muted = context.colorScheme.onSurfaceVariant;
    final top = [
      for (final record in records)
        for (final way in PanelSpeedWay.values)
          record.of(way)?.bitsPerSecond ?? 0,
    ].reduce(math.max);

    Widget name(PanelSpeedRecord record) => Row(
      spacing: 6,
      children: [
        Flexible(
          child: Text(
            record.target.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.subheadline.of(context),
          ),
        ),
        Text(
          _time(record.at),
          style: AppTextStyle.footnote
              .of(context)
              .copyWith(color: muted)
              .toTabular,
        ),
      ],
    );

    Widget bar(PanelSpeedWay way, PanelIperf3Result? result) => Row(
      spacing: 8,
      children: [
        GlyphIcon(
          way == PanelSpeedWay.down ? AppGlyphs.arrowDown : AppGlyphs.arrowUp,
          size: 14,
          color: muted,
        ),
        Expanded(
          child: SizedBox(
            height: 8,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: result == null || top <= 0
                    ? 0
                    : (result.bitsPerSecond / top).clamp(0.01, 1.0),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: panelSeriesColor(context, way.index),
                    shape: AppShape.full,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ),
        SizedBox(
          width: 84,
          child: Text(
            result == null ? '–' : panelSpeedLabel(result.bitsPerSecond),
            textAlign: TextAlign.end,
            style: AppTextStyle.footnote
                .of(context, emphasized: true)
                .toTabular,
          ),
        ),
      ],
    );

    return PanelBlock(
      title: l.panelSpeedRecent,
      child: WidthBuilder(
        builder: (_, width) {
          final narrow = width < panelNarrowWidth - 60;
          return Column(
            spacing: narrow ? 14 : 12,
            children: [
              for (final record in records)
                if (narrow)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 4,
                    children: [
                      name(record),
                      for (final way in PanelSpeedWay.values)
                        bar(way, record.of(way)),
                    ],
                  )
                else
                  Row(
                    spacing: 16,
                    children: [
                      SizedBox(width: 160, child: name(record)),
                      Expanded(
                        child: Column(
                          spacing: 2,
                          children: [
                            for (final way in PanelSpeedWay.values)
                              bar(way, record.of(way)),
                          ],
                        ),
                      ),
                    ],
                  ),
            ],
          );
        },
      ),
    );
  }
}

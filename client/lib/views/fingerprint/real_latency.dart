import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/real_latency.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/add_panel_server.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks the paired servers again for what [realLatencyProvider] tells.
void askRealLatencyAgain(WidgetRef ref) {
  for (final PanelServer(:id) in ref.read(panelServersProvider)) {
    panelAskAgain(ref, id, [
      panelExitsProvider(id),
      panelLineListProvider(id),
      panelOverviewProvider(id),
    ]);
  }
}

String _listed(AppLocalizations l, Iterable<String> names) =>
    names.toSet().join(l.panelRuleListSeparator);

/// The names of the servers that keep [pairs] out of reach.
List<String> _lostOf(Iterable<RealLatencyPair> pairs) => [
  for (final pair in pairs) ?pair.failure?.server.name,
];

/// What keeps [pair] from working, by the server to look at.
List<(PanelServer, String)> _troublesOf(
  AppLocalizations l,
  RealLatencyPair pair,
) {
  final RealLatencyPair(:relay, :landing, :failure) = pair;
  if (landing == null) return const [];
  if (failure != null) {
    return [(failure.server, panelErrorMessage(failure.error))];
  }
  return [
    for (final server in pair.outdated) (server, l.panelFeatureOutdated),
    if (panelLineRttTrouble(l, pair.landingEngine) case final why?)
      (landing, why),
    if (panelExitRttTrouble(l, pair.relayEngine) case final why?) (relay, why),
  ];
}

/// How [pairs] stand, each of which leads to a paired server. Those out of
/// reach count only when there are no others.
({String text, Glyph? mark, Color color}) _standingOf(
  BuildContext context,
  List<RealLatencyPair> pairs,
) {
  final l = context.appLocalizations;
  final muted = SkyColors.of(context).inkMuted;
  final warning = context.colorScheme.warning;
  final reached = pairs.where((pair) => pair.failure == null);
  if (reached.isEmpty) {
    return (
      text: l.realLatencyUnread(_listed(l, _lostOf(pairs))),
      mark: AppGlyphs.warning,
      color: warning,
    );
  }
  final states = {for (final pair in reached) pair.state};
  final isOn = states.contains(RealLatencyState.on);
  if (states.length > 1 && (isOn || states.contains(RealLatencyState.half))) {
    return (text: l.realLatencyPartly, mark: AppGlyphs.warning, color: warning);
  }
  if (isOn && reached.any((pair) => _troublesOf(l, pair).isNotEmpty)) {
    return (
      text: l.realLatencyTrouble,
      mark: AppGlyphs.warning,
      color: warning,
    );
  }
  if (states.contains(RealLatencyState.off)) {
    return (text: l.realLatencyOff, mark: null, color: muted);
  }
  return switch (states.first) {
    RealLatencyState.on => (
      text: l.realLatencyOn,
      mark: AppGlyphs.check,
      color: context.colorScheme.success,
    ),
    RealLatencyState.half => (
      text: l.realLatencyHalf,
      mark: AppGlyphs.warning,
      color: warning,
    ),
    _ => (text: l.realLatencyOutdated, mark: AppGlyphs.warning, color: warning),
  };
}

/// Turns the pairs of [latency] over once the person agrees to the servers
/// that restart for it, then tells what did not come of it.
Future<void> _turn(WidgetRef ref, RealLatency latency, bool on) async {
  final l = currentAppLocalizations;
  final servers = latency.toRestart(on: on).map((server) => server.name);
  final confirmed = await dialogs.showMessage(
    title: l.realLatency,
    message: TextSpan(
      text: [
        l.realLatencyMessage(_listed(l, servers)),
        if (on) l.realLatencyPrice,
      ].join('\n\n'),
    ),
    confirmText: on ? l.turnOn : l.turnOff,
  );
  if (confirmed != true || !ref.context.mounted) return;
  final turned = latency.toTurn(on: on);
  final failures = await ref
      .read(realLatencySwitchProvider.notifier)
      .turn(turned, on: on);
  if (!ref.context.mounted) return;
  final troubles = {
    for (final (:server, :error) in failures)
      (server, panelErrorMessage(error)),
    if (on)
      for (final pair in ref.read(realLatencyProvider).pairs)
        if (turned.any(
          (it) => it.relay.id == pair.relay.id && it.exit.id == pair.exit.id,
        ))
          ..._troublesOf(l, pair),
  };
  if (troubles.isEmpty) {
    dialogs.showBanner(l.fingerprintChanged, level: BannerLevel.success);
    return;
  }
  await dialogs.showAlert(
    title: failures.isEmpty ? l.realLatencyTrouble : l.realLatencyFailed,
    message: TextSpan(
      text: [
        for (final (server, why) in troubles) '${server.name}\n$why',
      ].join('\n\n'),
    ),
  );
}

/// One switch for both ends of every chain of two paired servers, so that a
/// website times the last of them as far away as the person is.
class RealLatencyCard extends ConsumerWidget {
  const RealLatencyCard({super.key});

  static const _discSize = 44.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final colors = SkyColors.of(context);
    final latency = ref.watch(realLatencyProvider);
    final turning = ref.watch(realLatencySwitchProvider);
    final linked = [
      for (final pair in latency.pairs)
        if (pair.landing != null) pair,
    ];
    final unpaired = [
      for (final pair in latency.pairs)
        if (pair.landing == null) pair.exit.name,
    ];
    final lost = _lostOf(linked);
    // With nothing in reach, a server to add is the only way on.
    final asksToAdd =
        turning == null && unpaired.isNotEmpty && lost.length == linked.length;
    final isOn = turning?.on ?? latency.isOn;
    final (:text, :mark, :color) = turning != null
        ? (
            text: turning.server == null
                ? l.fingerprintChecking
                : l.realLatencyChanging(turning.server!.name),
            mark: null,
            color: colors.inkMuted,
          )
        : asksToAdd
        ? (
            text: l.realLatencyUnpaired(_listed(l, unpaired)),
            mark: null,
            color: colors.inkMuted,
          )
        : _standingOf(context, linked);
    final note =
        turning == null &&
            lost.isNotEmpty &&
            (asksToAdd || lost.length < linked.length)
        ? l.realLatencyUnread(_listed(l, lost))
        : null;
    final canTurn =
        turning == null && latency.toTurn(on: !latency.isOn).isNotEmpty;
    return PressSurface(
      fill: colors.card,
      shape: AppShape.all(SkyCard.radius),
      side: BorderSide(color: colors.cardEdge),
      look: PressLook.tint,
      padding: const EdgeInsets.fromLTRB(20, 14, 16, 14),
      onPressed: () {
        askRealLatencyAgain(ref);
        unawaited(
          showNestedSheet<void>(
            context,
            builder: (_) => const _RealLatencySheet(),
          ),
        );
      },
      child: Row(
        spacing: 14,
        children: [
          Container(
            width: _discSize,
            height: _discSize,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: isOn ? colors.accentSoft : colors.well,
              shape: AppShape.circle,
            ),
            child: turning != null
                ? ActivityIndicator(size: 22, color: colors.inkMuted)
                : GlyphIcon(
                    AppGlyphs.speed,
                    size: 24,
                    color: isOn ? colors.accent : colors.inkMuted,
                  ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  l.realLatency,
                  style: AppTextStyle.headline
                      .of(context)
                      .copyWith(color: colors.ink),
                ),
                Row(
                  spacing: 5,
                  children: [
                    if (mark != null) GlyphIcon(mark, size: 16, color: color),
                    Flexible(
                      child: Text(
                        text,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: color),
                      ),
                    ),
                  ],
                ),
                if (note != null)
                  Text(
                    note,
                    style: AppTextStyle.footnote
                        .of(context)
                        .copyWith(color: colors.inkMuted),
                  ),
              ],
            ),
          ),
          if (asksToAdd)
            TonalButton(
              size: TonalButtonSize.compact,
              label: l.add,
              onPressed: () => showAddPanelServerSheet(context),
            )
          else
            Switch(
              value: isOn,
              semanticLabel: l.realLatency,
              onChanged: canTurn
                  ? (on) => unawaited(_turn(ref, latency, on))
                  : null,
            ),
        ],
      ),
    );
  }
}

class _RealLatencySheet extends ConsumerWidget {
  const _RealLatencySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final latency = ref.watch(realLatencyProvider);
    return Scaffold(
      title: l.realLatency,
      body: ListTextScope(
        scale: ListTextScale.compact,
        child: ListView(
          shrinkWrap: true,
          padding: context.listInsets.page().copyWith(
            bottom: 20 + context.bottomInset,
            top: context.contentTopPadding,
          ),
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: context.listInsets.leading,
              ).copyWith(top: infoSectionContentGap),
              child: Text(
                '${l.realLatencyHelp}\n\n${l.realLatencyPrice}',
                style: context.listCaptionStyle,
              ),
            ),
            generateSection(
              items: [for (final pair in latency.pairs) _PairRow(pair)],
              footer: latency.unread.isEmpty
                  ? null
                  : l.realLatencyUnread(
                      _listed(l, latency.unread.map((server) => server.name)),
                    ),
              last: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _PairRow extends StatelessWidget {
  const _PairRow(this.pair);

  final RealLatencyPair pair;

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final landing = pair.landing;
    final standing = landing == null ? null : _standingOf(context, [pair]);
    final color = standing?.color ?? SkyColors.of(context).inkMuted;
    return DecorationListItem(
      alignment: ListRowAlignment.top,
      leading: GlyphIcon(
        standing == null
            ? AppGlyphs.addCircle
            : standing.mark ?? AppGlyphs.speed,
        color: color,
      ),
      title: Row(
        spacing: 6,
        children: [
          Flexible(child: Text(pair.relay.name)),
          GlyphIcon(AppGlyphs.chevronForward, size: 16, color: color),
          Flexible(child: Text(landing?.name ?? pair.exit.name)),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            standing?.text ?? l.realLatencyUnpaired(pair.exit.name),
            style: TextStyle(color: color),
          ),
          for (final (server, why) in _troublesOf(l, pair))
            Text(pair.failure == null ? '${server.name}\n$why' : why),
        ],
      ),
      onPressed: landing == null
          ? () => showAddPanelServerSheet(context)
          : null,
    );
  }
}

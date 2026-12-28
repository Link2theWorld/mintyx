import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/features/form/form.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

part 'lines_editor.dart';
part 'lines_new.dart';

Future<void> openPanelLineEditor(
  BuildContext context,
  PanelServer server, {
  PanelLine? line,
}) {
  if (line == null) {
    ProviderScope.containerOf(
      context,
      listen: false,
    ).invalidate(panelOverviewProvider(server.id));
    return showFormSheet<void>(
      context: context,
      props: nestedPagedSheetProps,
      builder: (_) =>
          NestedPagedSheet(builder: (_) => _NewLinePage(server: server)),
    );
  }
  // Not Sky paper like the other panel forms: the paged sheet a new line
  // opens in paints this same editor on the page surface, so edit matches it.
  return showFormSheet<void>(
    context: context,
    builder: (_) =>
        _LineEditor(server: server, initial: line.toInput(), line: line),
  );
}

Glyph panelLineGlyph(String protocol) =>
    ProtocolGlyphs.of(protocol.startsWith('vless') ? 'vless' : protocol);

String _hostPort(String host, int port) =>
    host.contains(':') ? '[$host]:$port' : '$host:$port';

/// A Naive line a REALITY line fronts listens on loopback alone.
String _boundTo(PanelLine line) {
  final fronted =
      line.protocol == PanelProtocols.naive && line.naive?.frontLineId != null;
  final listen = line.listen.isNotEmpty
      ? line.listen
      : (fronted ? '127.0.0.1' : '');
  return listen.isEmpty ? '${line.port}' : _hostPort(listen, line.port);
}

/// The REALITY line handing Naive [line] what it does not recognise.
int? _frontIdOf(PanelLine? line) =>
    line?.protocol == PanelProtocols.naive ? line?.naive?.frontLineId : null;

String _lineName(int id, List<PanelLine>? lines) =>
    lines?.firstWhereOrNull((line) => line.id == id)?.name ?? '#$id';

/// True once the panel deleted [line].
Future<bool> _deleteLine(
  WidgetRef ref,
  PanelServer server,
  PanelLine line,
) async {
  final appLocalizations = currentAppLocalizations;
  final admin = ref.read(panelAdminProvider.notifier);
  if (_frontIdOf(line) case final frontId?) {
    final lines = ref.read(panelLinesProvider(server.id)).value;
    await dialogs.showAlert(
      message: TextSpan(
        text: appLocalizations.panelLineFrontedDelete(
          _lineName(frontId, lines),
        ),
      ),
    );
    return false;
  }
  final confirmed = await dialogs.showMessage(
    message: TextSpan(
      text: line.isForward
          ? appLocalizations.panelLineDeleteForwardTip(line.name)
          : appLocalizations.panelLineDeleteTip(line.name),
    ),
    confirmText: appLocalizations.delete,
    destructive: true,
  );
  if (confirmed != true) {
    return false;
  }
  var applied = false;
  final deleted = await panelRun(() async {
    await admin.deleteLine(server.id, line.id);
    applied = true;
  });
  if (applied) {
    dialogs.showBanner(
      appLocalizations.panelLineDeleted,
      level: BannerLevel.success,
    );
  }
  return deleted;
}

bool _usableHere(PanelLine line) => line.enabled && !line.isForward;

/// Takes [actions] up front, so it finishes once what offered it is gone.
Future<void> _useLineHere(
  PanelActions actions,
  PanelServer server,
  PanelLine line,
) async {
  final appLocalizations = currentAppLocalizations;
  final added = await globalState.safeRun(
    () => actions.useLineHere(server, line),
    title: appLocalizations.panelLineUseHere,
    silence: false,
  );
  switch (added) {
    case true:
      dialogs.showBanner(
        appLocalizations.panelLineUsedHere(line.name),
        level: BannerLevel.success,
      );
    case false:
      dialogs.showBanner(appLocalizations.panelLineAlreadyHere(line.name));
    case null:
  }
}

/// Turns [line] on or off, unless a line in front of it still needs it; asks
/// with [offTip] before off, and calls [onSend] once nothing is left to ask.
Future<void> setPanelLineEnabled(
  WidgetRef ref,
  String serverId,
  PanelLine line,
  bool enabled, {
  String? offTip,
  VoidCallback? onSend,
}) async {
  final frontId = _frontIdOf(line);
  final front = enabled || frontId == null
      ? null
      : ref
            .read(panelLinesProvider(serverId))
            .value
            ?.firstWhereOrNull((item) => item.id == frontId);
  if (front != null && front.enabled) {
    await dialogs.showAlert(
      message: TextSpan(
        text: currentAppLocalizations.panelLineFrontedDisable(front.name),
      ),
    );
    return;
  }
  final admin = ref.read(panelAdminProvider.notifier);
  if (!enabled && offTip != null) {
    final confirmed = await dialogs.showMessage(
      message: TextSpan(text: offTip),
      confirmText: currentAppLocalizations.turnOff,
      destructive: true,
    );
    if (confirmed != true) {
      return;
    }
  }
  onSend?.call();
  await panelRun(() => admin.setLineEnabled(serverId, line.id, enabled));
}

class PanelLineItem extends ConsumerWidget {
  const PanelLineItem({super.key, required this.server, required this.line});

  final PanelServer server;
  final PanelLine line;

  void _edit(BuildContext context) {
    unawaited(openPanelLineEditor(context, server, line: line));
  }

  List<Widget> _details(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations appLocalizations,
  ) {
    final warning = TextStyle(color: context.colorScheme.warning);
    final forward = line.isForward ? line.forward : null;
    final frontId = _frontIdOf(line);
    final front = frontId == null
        ? null
        : ref.watch(
            panelLinesProvider(server.id).select(
              (value) =>
                  value.value?.firstWhereOrNull((item) => item.id == frontId),
            ),
          );
    final exitId = line.exitId;
    final exitName = exitId == null
        ? null
        : ref.watch(
            panelExitsProvider(server.id).select(
              (value) => value.value
                  ?.firstWhereOrNull((exit) => exit.id == exitId)
                  ?.name,
            ),
          );
    final rule = '${line.port}/${line.network}';
    final rttTrouble = line.enabled && line.shadowsocks?.matchRtt == true
        ? panelLineRttTrouble(
            appLocalizations,
            ref.watch(
              panelOverviewProvider(
                server.id,
              ).select((value) => value.value?.engine),
            ),
          )
        : null;
    return [
      if (forward != null)
        Text(
          [
            '→ ${_hostPort(forward.host, forward.port)}/${forward.network}',
            if (forward.sources.isNotEmpty)
              appLocalizations.panelLineSources(forward.sources.length),
          ].join(' · '),
        ),
      if (front != null)
        front.enabled
            ? Text(
                appLocalizations.panelLineNaiveFront(
                  front.name,
                  '${front.port}',
                ),
              )
            : Text(
                appLocalizations.panelLineNaiveFrontOff(front.name),
                style: warning,
              ),
      if (exitId != null)
        Text(appLocalizations.panelLineViaExit(exitName ?? '#$exitId')),
      if (line.enabled && line.firewall == 'closed')
        Text(appLocalizations.panelLineFirewallClosed(rule), style: warning)
      else if (line.enabled && line.firewall == 'unknown')
        Text(appLocalizations.panelLineFirewallUnknown(rule), style: warning),
      if (rttTrouble != null)
        Text(appLocalizations.panelLineRttTrouble(rttTrouble), style: warning),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    return ContextMenuRegion(
      menuItems: [
        PopupMenuItem(
          glyph: AppGlyphs.edit,
          label: appLocalizations.edit,
          onPressed: () => _edit(context),
        ),
        if (_usableHere(line))
          PopupMenuItem(
            glyph: AppGlyphs.devices,
            label: appLocalizations.panelLineUseHere,
            onPressed: () => unawaited(
              _useLineHere(
                ref.read(panelActionsProvider.notifier),
                server,
                line,
              ),
            ),
          ),
        PopupMenuItem(
          glyph: AppGlyphs.delete,
          label: appLocalizations.delete,
          danger: true,
          onPressed: () => unawaited(_deleteLine(ref, server, line)),
        ),
      ],
      child: DecorationListItem(
        leading: GlyphIcon(panelLineGlyph(line.protocol)),
        title: Text(line.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${panelProtocolLabel(line.protocol, appLocalizations)} · '
              '${appLocalizations.port} ${_boundTo(line)}',
            ),
            ..._details(context, ref, appLocalizations),
          ],
        ),
        trailing: Switch(
          value: line.enabled,
          semanticLabel: line.name,
          onChanged: (enabled) =>
              unawaited(setPanelLineEnabled(ref, server.id, line, enabled)),
        ),
        onPressed: () => _edit(context),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/app_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/docker_status.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

const _maxPorts = 4;
const _securePorts = {443, 8443, 9443};

/// Mail, databases and the like: a browser has nothing to show there.
const _otherPorts = {
  21, 22, 25, 53, 110, 143, 465, 587, 993, 995, 1433, 1521, 1883, //
  3306, 5432, 5672, 6379, 11211, 27017,
};

Future<bool> Function(Uri uri) launchDockerApp = launchUrl;

void openPanelDockerLog(
  BuildContext context,
  String serverId,
  PanelDockerContainer container,
) => unawaited(
  BaseNavigator.push(
    context,
    _PanelDockerLogView(serverId: serverId, container: container),
  ),
);

/// The apps by the project they came with, those on their own last.
class PanelDockerApps extends ConsumerStatefulWidget {
  const PanelDockerApps({
    super.key,
    required this.serverId,
    required this.containers,
  });

  final String serverId;
  final List<PanelDockerContainer> containers;

  @override
  ConsumerState<PanelDockerApps> createState() => _PanelDockerAppsState();
}

class _PanelDockerAppsState extends ConsumerState<PanelDockerApps> {
  /// What each app is being asked to do, by container.
  final _sending = <String, String>{};

  Future<void> _run(PanelDockerContainer container, String action) async {
    final l = context.appLocalizations;
    final name = panelDockerName(container);
    final (label, question) = switch (action) {
      'stop' => (l.panelAppStop, l.panelDockerStopConfirm(name)),
      'remove' => (l.delete, l.panelDockerDeleteConfirm(name)),
      _ => ('', null),
    };
    if (question != null) {
      final confirmed = await dialogs.showMessage(
        title: label,
        message: TextSpan(text: question),
        confirmText: label,
        destructive: true,
      );
      if (confirmed != true || !mounted) {
        return;
      }
    }
    final desk = ref.read(panelDeskProvider.notifier);
    final serverId = widget.serverId;
    setState(() => _sending[container.id] = action);
    await panelRun(
      () => action == 'remove'
          ? _remove(desk, serverId, container)
          : desk.runDockerAction(serverId, container.id, action),
    );
    if (mounted) {
      await ref
          .read(panelDockerProvider(serverId).future)
          .then<void>((_) {}, onError: (Object _) {});
    }
    if (mounted) {
      setState(() => _sending.remove(container.id));
    }
  }

  /// The server refuses to delete an app that still runs.
  static Future<void> _remove(
    PanelDesk desk,
    String serverId,
    PanelDockerContainer container,
  ) async {
    if (container.isUp) {
      await desk.runDockerAction(serverId, container.id, 'stop');
    }
    try {
      await desk.removeDockerContainer(serverId, container.id);
    } on PanelException catch (error) {
      // One made to go once it stops is gone by now.
      if (!container.isUp || error.code != 'not_found') {
        rethrow;
      }
    }
  }

  List<(String, List<PanelDockerContainer>)> _groups() {
    final byProject = groupBy(
      widget.containers,
      (container) => container.project,
    );
    final alone = byProject.remove('');
    return [
      for (final MapEntry(:key, :value) in byProject.entries) (key, value),
      if (alone != null)
        (byProject.isEmpty ? '' : context.appLocalizations.other, alone),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    if (widget.containers.isEmpty) {
      return PanelEmptyState(
        glyph: AppGlyphs.appsList,
        title: l.panelDockerEmpty,
        message: l.panelDockerEmptyTip,
      );
    }
    return WidthBuilder(
      builder: (context, width) {
        final margin = context.listInsets.margin;
        final side = math.max(margin, (width - panelContentWidth) / 2);
        final narrow = width < panelNarrowWidth;
        final groups = _groups();
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side,
                context.contentTopPadding,
                side,
                16 + context.bottomInset,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  for (final (index, (project, containers)) in groups.indexed)
                    generateSliverSection(
                      title: project.isEmpty ? null : project,
                      atTop: index == 0,
                      items: containers,
                      itemBuilder: (container) => _AppRow(
                        key: ValueKey(container.id),
                        serverId: widget.serverId,
                        container: container,
                        narrow: narrow,
                        sending: _sending[container.id],
                        onAction: (action) =>
                            unawaited(_run(container, action)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// An app's name, with how it does beside it.
class PanelDockerTitle extends StatelessWidget {
  const PanelDockerTitle({
    super.key,
    required this.name,
    required this.status,
    this.busy = false,
  });

  final String name;
  final PanelSoftwareStatus status;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        PanelStatusPill(status: status, busy: busy),
      ],
    );
  }
}

typedef _Action = ({
  Glyph glyph,
  String label,
  bool danger,
  VoidCallback? onPressed,
});

class _AppRow extends StatelessWidget {
  const _AppRow({
    super.key,
    required this.serverId,
    required this.container,
    required this.narrow,
    required this.sending,
    required this.onAction,
  });

  final String serverId;
  final PanelDockerContainer container;
  final bool narrow;
  final String? sending;
  final ValueChanged<String> onAction;

  List<_Action> _actions(BuildContext context) {
    final l = context.appLocalizations;
    final idle = sending == null && container.state != 'removing';
    _Action change(
      String action,
      Glyph glyph,
      String label, {
      bool danger = false,
    }) => (
      glyph: glyph,
      label: label,
      danger: danger,
      onPressed: idle ? () => onAction(action) : null,
    );
    final state = container.state;
    return [
      if (state == 'running')
        change('restart', AppGlyphs.reset, l.restart)
      else if (!container.isUp && state != 'dead' || state == 'paused')
        change('start', panelAppActionGlyph('start'), l.panelAppStart),
      if (container.isUp)
        change('stop', panelAppActionGlyph('stop'), l.panelAppStop),
      (
        glyph: AppGlyphs.profiles,
        label: l.panelHermesGatewayLog,
        danger: false,
        onPressed: () => openPanelDockerLog(context, serverId, container),
      ),
      change('remove', AppGlyphs.delete, l.delete, danger: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final name = panelDockerName(container);
    final state = panelDockerState(l, container);
    final sending = this.sending;
    final actions = _actions(context);
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final action in actions)
          IconButton(
            tooltip: action.label,
            onPressed: action.onPressed,
            icon: GlyphIcon(
              action.glyph,
              size: 20,
              color: action.onPressed == null
                  ? context.colorScheme.onSurface.opacity38
                  : null,
            ),
          ),
      ],
    );
    final ports = _Ports(serverId: serverId, ports: container.ports);
    return ContextMenuRegion(
      menuItems: [
        for (final action in actions)
          PopupMenuItem(
            glyph: action.glyph,
            label: action.label,
            danger: action.danger,
            section: action.danger ? const PopupMenuSection() : null,
            onPressed: action.onPressed,
          ),
      ],
      child: DecorationListItem(
        leading: PanelAppIcon(monogram: name, size: 44),
        title: PanelDockerTitle(
          name: name,
          status: sending == null
              ? state.status
              : (
                  text: panelDockerBusyText(l, sending),
                  tone: PanelTone.neutral,
                ),
          busy: sending != null,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state.detail.isNotEmpty && sending == null) Text(state.detail),
            if (container.ports.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: ports),
            if (narrow) buttons,
          ],
        ),
        trailing: narrow ? null : buttons,
      ),
    );
  }
}

/// The ports an app answers on, each web page among them a button to it.
class _Ports extends ConsumerWidget {
  const _Ports({required this.serverId, required this.ports});

  final String serverId;
  final List<PanelDockerPort> ports;

  static bool _isInner(PanelDockerPort port) =>
      InternetAddress.tryParse(port.address)?.isLoopback ?? false;

  static Uri? _pageOf(PanelDockerPort port, String host) {
    if (port.proto != 'tcp' ||
        host.isEmpty ||
        _otherPorts.contains(port.container) ||
        _otherPorts.contains(port.host)) {
      return null;
    }
    final any = const {'', '0.0.0.0', '::'}.contains(port.address);
    final secure =
        _securePorts.contains(port.container) ||
        _securePorts.contains(port.host);
    return Uri(
      scheme: secure ? 'https' : 'http',
      host: any ? host : port.address,
      port: port.host,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final host = ref.watch(
      panelServerProvider(serverId).select((server) => server?.host ?? ''),
    );
    final style = DashboardText.label(context);
    final more = ports.length - _maxPorts;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final port in ports.take(_maxPorts))
          if (_isInner(port))
            Text(l.panelDockerInnerPort(port.host), style: style)
          else if (_pageOf(port, host) case final page?)
            Tooltip(
              message: l.panelDockerOpenPort(port.host),
              child: TonalButton(
                size: TonalButtonSize.compact,
                glyph: AppGlyphs.openExternal,
                label: '${port.host}',
                onPressed: () => unawaited(launchDockerApp(page)),
              ),
            )
          else
            Text(
              '${l.portValue(port.host)} ${port.proto.toUpperCase()}',
              style: style,
            ),
        if (more > 0) Text('+$more', style: style),
      ],
    );
  }
}

class _PanelDockerLogView extends ConsumerWidget {
  const _PanelDockerLogView({required this.serverId, required this.container});

  final String serverId;
  final PanelDockerContainer container;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = panelDockerLogProvider(serverId, container.id);
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: panelDockerName(container),
        body: PanelLogPane(
          value: ref.watch(provider),
          onRefresh: () => ref.refresh(provider.future),
        ),
      ),
    );
  }
}

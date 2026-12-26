import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_overview.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/node_exits.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/panel_overview.dart';
import 'package:fl_clash/providers/server_places.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/home_route.dart' show placeCountry;
import 'package:fl_clash/views/home_servers.dart' show FlagDisc;
import 'package:fl_clash/views/node_region.dart';
import 'package:fl_clash/views/profiles/add_panel_server.dart';
import 'package:fl_clash/views/profiles/panel/all_visitors.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel_server.dart';
import 'package:fl_clash/views/profiles/profiles.dart' show serverDiscSize;
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The Mintyx panels under the profiles, in the profiles' columns and by
/// group. Each panel is asked again as the list comes into view and every 30
/// seconds while it stays, none waiting for another.
class PanelServersSliver extends ConsumerStatefulWidget {
  const PanelServersSliver({
    super.key,
    required this.columns,
    required this.spacing,
    required this.itemExtent,
  });

  final int columns;
  final double spacing;
  final double itemExtent;

  @override
  ConsumerState<PanelServersSliver> createState() => _PanelServersSliverState();
}

class _PanelServersSliverState extends ConsumerState<PanelServersSliver>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<PanelServersSliver>,
        RouteMotionHoldMixin<PanelServersSliver> {
  var _mounting = true;

  @override
  Duration get pollInterval => const Duration(seconds: 30);

  @override
  Future<void> poll(PollGuard isCurrent) async {
    if (_mounting) {
      _mounting = false;
      return;
    }
    // Rows show through a page fading out above, which moves nothing here.
    await whenNothingAnimates();
    if (!isCurrent()) {
      return;
    }
    updateWhenRouteSettled(() {
      for (final server in ref.read(panelServersProvider)) {
        panelAskAgain(ref, server.id, [
          panelOverviewProvider(server.id),
          panelReachStatusProvider(server.id),
          panelHostHealthProvider(server.id),
        ]);
      }
    });
  }

  Widget _grid(List<PanelServer> servers) {
    return SliverGrid.builder(
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: widget.columns,
        mainAxisSpacing: widget.spacing,
        crossAxisSpacing: widget.spacing,
        mainAxisExtent: widget.itemExtent,
      ),
      itemCount: servers.length,
      itemBuilder: (_, index) {
        final server = servers[index];
        return PanelServerItem(
          key: ValueKey(server.id),
          server: server,
          minHeight: widget.itemExtent,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final servers = ref.watch(panelServersProvider);
    final groups = groupPanelServers(servers);
    return SliverMainAxisGroup(
      slivers: [
        const SliverToBoxAdapter(child: _PanelServersHeader()),
        if (groups.every((group) => group.name.isEmpty))
          _grid(servers)
        else
          for (final (index, group) in groups.indexed) ...[
            SliverToBoxAdapter(
              child: ListHeader(
                title: group.name.isEmpty
                    ? appLocalizations.panelUngrouped
                    : group.name,
                atTop: index == 0,
              ),
            ),
            _grid(group.servers),
          ],
      ],
    );
  }
}

class _PanelServersHeader extends ConsumerWidget {
  const _PanelServersHeader();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final (:ok, :attention) = ref.watch(panelServersSummaryProvider);
    final caption = [
      if (ok > 0) appLocalizations.panelServersOk(ok),
      if (attention > 0) appLocalizations.panelServersNeedAttention(attention),
    ].join(' · ');
    return ListHeader(
      title: appLocalizations.serversManaged,
      caption: caption.isEmpty ? null : caption,
      actions: [
        IconButtonData(
          glyph: AppGlyphs.account,
          tooltip: appLocalizations.panelAllVisitors,
          onPressed: () => openPanelAllVisitors(context),
        ),
        IconButtonData(
          glyph: AppGlyphs.add,
          tooltip: appLocalizations.addPanelServer,
          onPressed: () => showAddPanelServerSheet(context),
        ),
      ],
    );
  }
}

String _hostIssueLabel(
  AppLocalizations appLocalizations,
  PanelHostIssue issue,
) {
  final danger = issue.level == 'danger';
  return switch (issue.kind) {
    'disk' when danger => appLocalizations.panelHostDiskFull(issue.target),
    'disk' => appLocalizations.panelHostDiskLow(issue.target),
    'memory' when danger => appLocalizations.panelHostMemoryOut,
    'memory' => appLocalizations.panelHostMemoryLow,
    _ => appLocalizations.panelHostLoadHigh,
  };
}

String _issueLabel(AppLocalizations appLocalizations, PanelServerIssue issue) {
  String lines(String verdict) => appLocalizations.panelServerLinesIssue(
    verdict,
    issue.lines.join(appLocalizations.panelRuleListSeparator),
  );
  return switch (issue.kind) {
    PanelServerIssueKind.unreachable =>
      '${appLocalizations.panelUnreachable} · '
          '${userFacingErrorMessage(issue.error!, appLocalizations)}',
    PanelServerIssueKind.needsPairing => appLocalizations.panelNeedsPairing,
    PanelServerIssueKind.xrayMissing => appLocalizations.xrayNotFound,
    PanelServerIssueKind.xrayStopped => appLocalizations.xrayStopped,
    PanelServerIssueKind.xrayRestarting =>
      appLocalizations.panelXrayRestartingOften,
    PanelServerIssueKind.ipBlocked => lines(
      appLocalizations.panelReachVerdictIpBlocked,
    ),
    PanelServerIssueKind.portBlocked => lines(
      appLocalizations.panelReachVerdictPortBlocked,
    ),
    PanelServerIssueKind.linesDown => lines(
      appLocalizations.panelReachVerdictDown,
    ),
    PanelServerIssueKind.hostDanger => [
      for (final host in issue.host) _hostIssueLabel(appLocalizations, host),
    ].join(appLocalizations.panelRuleListSeparator),
  };
}

class PanelServerItem extends ConsumerWidget {
  const PanelServerItem({
    super.key,
    required this.server,
    required this.minHeight,
  });

  final PanelServer server;
  final double minHeight;

  TextSpan _subtitle(
    AppLocalizations appLocalizations,
    ColorScheme colorScheme,
    PanelServerReport check,
  ) {
    final warning = TextStyle(color: colorScheme.warning);
    final warnings = [
      for (final issue in check.warnings)
        _hostIssueLabel(appLocalizations, issue),
    ];
    final overview = check.overview;
    if (check.needsAttention || overview == null) {
      return TextSpan(
        children: [
          TextSpan(
            text: [
              for (final issue in check.issues)
                _issueLabel(appLocalizations, issue),
            ].join(' · '),
          ),
          for (final note in warnings)
            TextSpan(text: ' · $note', style: warning),
        ],
      );
    }
    final status = overview.status;
    return TextSpan(
      children: [
        for (final note in warnings) TextSpan(text: '$note · ', style: warning),
        TextSpan(
          text: [
            appLocalizations.panelLinesCount(status.lineCount),
            appLocalizations.panelVisitorsCount(status.clientCount),
            status.total.traffic.show,
          ].join(' · '),
        ),
      ],
    );
  }

  String? _countryOfHost(WidgetRef ref) {
    final places = ref.watch(serverPlacesProvider);
    return ref.watch(
      nodeExitsProvider.select((exits) {
        for (final place in places) {
          if (place.host == server.host) return placeCountry(place, exits);
        }
        return null;
      }),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final check = ref.watch(panelServerCheckProvider(server.id));
    final isError = check?.needsAttention ?? false;
    final onError = colorScheme.onErrorContainer;
    final title = AppTextStyle.headline.of(context);
    final caption = AppTextStyle.footnote.of(context);
    return ContextMenuRegion(
      menuBuilder: (context) => panelServerMenuItems(context, ref, server),
      child: Card(
        radius: AppCorner.xl,
        isError: isError,
        onPressed: () => openPanelServer(context, server),
        child: ListItem(
          minTileHeight: minHeight,
          leading: FlagDisc(
            country: countryInName(server.name) ?? _countryOfHost(ref),
            glyph: AppGlyphs.dns,
            size: serverDiscSize,
          ),
          title: Text(
            server.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: isError ? title.copyWith(color: onError) : title,
          ),
          subtitle: Text.rich(
            check == null
                ? TextSpan(text: server.host)
                : _subtitle(appLocalizations, colorScheme, check),
            style: isError
                ? caption.copyWith(color: onError).toLight
                : caption.toLighter,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: switch ((check, isError)) {
            (null, _) => const ActivityIndicator(size: 24),
            (_, true) => IconTheme.merge(
              data: IconThemeData(color: onError),
              child: const DisclosureIndicator(),
            ),
            _ => const DisclosureIndicator(),
          },
        ),
      ),
    );
  }
}

void openPanelServer(BuildContext context, PanelServer server) {
  unawaited(BaseNavigator.push(context, PanelServerView(serverId: server.id)));
}

Future<void> _moveToNewGroup(WidgetRef ref, PanelServer server) async {
  final appLocalizations = currentAppLocalizations;
  final servers = ref.read(panelServersProvider.notifier);
  final name = await dialogs.showCommonDialog<String>(
    child: InputDialog(
      title: appLocalizations.panelMoveToGroup,
      value: '',
      labelText: appLocalizations.panelGroupName,
      keyboardType: TextInputType.text,
      inputFormatters: TextInputLimits.limit(TextInputLimits.groupName),
      validator: (value) => (value ?? '').trim().isEmpty
          ? appLocalizations.emptyTip(appLocalizations.panelGroupName)
          : null,
    ),
  );
  final group = name?.trim() ?? '';
  if (group.isNotEmpty) {
    await globalState.safeRun(() => servers.setGroup(server.id, group));
  }
}

List<PopupMenuItem> panelServerMenuItems(
  BuildContext context,
  WidgetRef ref,
  PanelServer server,
) {
  final appLocalizations = context.appLocalizations;
  final groups = panelServerGroupNames(ref.read(panelServersProvider));
  void moveTo(String group) {
    final servers = ref.read(panelServersProvider.notifier);
    unawaited(globalState.safeRun(() => servers.setGroup(server.id, group)));
  }

  return [
    PopupMenuItem(
      glyph: AppGlyphs.openExternal,
      label: appLocalizations.openInBrowser,
      onPressed: () => openPanelInBrowser(ref, server),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.layers,
      label: appLocalizations.panelMoveToGroup,
      subtitle: server.group.isEmpty ? null : server.group,
      subItems: [
        for (final group in groups)
          PopupMenuItem(
            label: group,
            checked: group == server.group,
            onPressed: () => moveTo(group),
          ),
        PopupMenuItem(
          glyph: AppGlyphs.add,
          label: appLocalizations.panelNewGroup,
          section: groups.isEmpty ? null : const PopupMenuSection(),
          onPressed: () => _moveToNewGroup(ref, server),
        ),
        if (server.group.isNotEmpty)
          PopupMenuItem(
            glyph: AppGlyphs.removeCircle,
            label: appLocalizations.panelRemoveFromGroup,
            onPressed: () => moveTo(''),
          ),
      ],
    ),
    PopupMenuItem(
      danger: true,
      glyph: AppGlyphs.delete,
      label: appLocalizations.remove,
      onPressed: () => removePanelServer(ref, server),
    ),
  ];
}

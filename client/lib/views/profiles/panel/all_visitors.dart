import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_overview.dart';
import 'package:fl_clash/common/panel_pairing_issue.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/visitors.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void openPanelAllVisitors(BuildContext context) {
  unawaited(BaseNavigator.push(context, const PanelAllVisitorsView()));
}

/// "—" for a panel too old to tell.
String panelLastActiveLabel(BuildContext context, PanelVisitor visitor) {
  if (!visitor.reportsLastActive) {
    return '—';
  }
  return visitor.lastActiveAt?.getLastUpdateTimeDesc(context) ??
      context.appLocalizations.panelLastActiveNever;
}

/// Every server's visitors on one read-only page; each server's list is
/// asked again as the page comes into view and every 30 seconds while it stays.
class PanelAllVisitorsView extends ConsumerStatefulWidget {
  const PanelAllVisitorsView({super.key});

  @override
  ConsumerState<PanelAllVisitorsView> createState() =>
      _PanelAllVisitorsViewState();
}

class _PanelAllVisitorsViewState extends ConsumerState<PanelAllVisitorsView>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<PanelAllVisitorsView>,
        RouteMotionHoldMixin<PanelAllVisitorsView> {
  /// "" stands for the servers in no group.
  String? _group;
  String? _serverId;
  var _sort = PanelVisitorSort.lastActive;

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
    if (isCurrent()) {
      updateWhenRouteSettled(_askAgain);
    }
  }

  void _askAgain({bool byUser = false}) {
    for (final server in ref.read(panelServersProvider)) {
      panelAskAgain(ref, server.id, [
        panelVisitorsProvider(server.id),
      ], byUser: byUser);
    }
  }

  void _filter({String? group, String? serverId}) {
    setState(() {
      _group = group;
      _serverId = serverId;
    });
  }

  void _sortBy(PanelVisitorSort sort) {
    setState(() {
      _sort = sort;
    });
  }

  List<PopupMenuItem> _filterItems(
    AppLocalizations appLocalizations,
    List<PanelServer> servers,
    String? serverId,
    String? group,
  ) {
    final groups = panelServerGroupNames(servers);
    return [
      PopupMenuItem(
        label: appLocalizations.panelAllServers,
        checked: serverId == null && group == null,
        onPressed: _filter,
      ),
      for (final (index, name) in [
        ...groups,
        if (groups.isNotEmpty && servers.any((item) => item.group.isEmpty)) '',
      ].indexed)
        PopupMenuItem(
          label: name.isEmpty ? appLocalizations.panelUngrouped : name,
          checked: group == name,
          section: index == 0
              ? PopupMenuSection(title: appLocalizations.panelGroups)
              : null,
          onPressed: () => _filter(group: name),
        ),
      for (final (index, server) in servers.indexed)
        PopupMenuItem(
          label: server.name,
          checked: serverId == server.id,
          section: index == 0
              ? PopupMenuSection(title: appLocalizations.panelServers)
              : null,
          onPressed: () => _filter(serverId: server.id),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final servers = ref.watch(panelServersProvider);
    final answers = {
      for (final server in servers)
        server.id: ref.watch(panelVisitorsProvider(server.id)),
    };
    final serverId = servers.any((server) => server.id == _serverId)
        ? _serverId
        : null;
    final group = serverId == null && servers.any((s) => s.group == _group)
        ? _group
        : null;
    final notices = <(PanelServer, Object?)>[];
    final visitors = <PanelServerVisitor>[];
    for (final server in servers) {
      if ((serverId != null && server.id != serverId) ||
          (group != null && server.group != group)) {
        continue;
      }
      switch (answers[server.id]!) {
        case AsyncValue(:final error?):
          notices.add((server, error));
        case AsyncValue(:final value?):
          visitors.addAll([
            for (final visitor in value) (server: server, visitor: visitor),
          ]);
        default:
          notices.add((server, null));
      }
    }
    final sorted = sortPanelVisitors(visitors, _sort);
    final filterName = switch ((serverId, group)) {
      (final id?, _) => servers.firstWhere((server) => server.id == id).name,
      (_, '') => appLocalizations.panelUngrouped,
      (_, final group?) => group,
      _ => null,
    };
    final title = [
      ?filterName,
      appLocalizations.panelVisitorsCount(sorted.length),
    ].join(' · ');
    final actions = [
      IconButtonData(
        glyph: AppGlyphs.filter,
        tooltip: appLocalizations.filter,
        onPressed: null,
        menuItems: () =>
            _filterItems(appLocalizations, servers, serverId, group),
      ),
      IconButtonData(
        glyph: AppGlyphs.sort,
        tooltip: appLocalizations.sort,
        onPressed: null,
        menuItems: () => [
          for (final (sort, label) in [
            (PanelVisitorSort.lastActive, appLocalizations.panelSortLastActive),
            (PanelVisitorSort.usage, appLocalizations.panelSortUsage),
          ])
            PopupMenuItem(
              label: label,
              checked: _sort == sort,
              onPressed: () => _sortBy(sort),
            ),
        ],
      ),
    ];
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: appLocalizations.panelAllVisitors,
        iconActions: [
          IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: appLocalizations.refresh,
            onPressed: () => _askAgain(byUser: true),
          ),
        ],
        body: NullStatusSwitcher(
          isLoading:
              answers.isNotEmpty &&
              answers.values.every(
                (answer) => !answer.hasValue && !answer.hasError,
              ),
          child: ArrivalCacheExtentBuilder(
            builder: (cacheExtent) => CustomScrollView(
              scrollCacheExtent: cacheExtent,
              slivers: [
                SliverPadding(
                  padding: context.listInsets.page().copyWith(
                    top: context.sectionsTopPadding,
                    bottom: 16 + context.bottomInset,
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      if (notices.isNotEmpty)
                        SliverToBoxAdapter(
                          child: generateSection(
                            atTop: true,
                            items: [
                              for (final (server, error) in notices)
                                _ServerNotice(server: server, error: error),
                            ],
                          ),
                        ),
                      if (sorted.isEmpty)
                        SliverToBoxAdapter(
                          child: generateSection(
                            title: title,
                            actions: actions,
                            atTop: notices.isEmpty,
                            items: [
                              DecorationListItem(
                                title: Text(
                                  appLocalizations.panelAllVisitorsEmpty,
                                  style: AppTextStyle.body.of(context).toLight,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        generateSliverSection(
                          title: title,
                          actions: actions,
                          atTop: notices.isEmpty,
                          items: sorted,
                          itemBuilder: (entry) => _VisitorItem(
                            key: ValueKey((entry.server.id, entry.visitor.id)),
                            entry: entry,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A server whose visitors are still on their way, or did not come.
class _ServerNotice extends StatelessWidget {
  const _ServerNotice({required this.server, required this.error});

  final PanelServer server;
  final Object? error;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final error = this.error;
    return DecorationListItem(
      title: Text(server.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: error == null
          ? null
          : Text(
              panelPairingIssueOf(error) == null
                  ? '${appLocalizations.panelUnreachable} · '
                        '${userFacingErrorMessage(error, appLocalizations)}'
                  : appLocalizations.panelNeedsPairing,
              style: TextStyle(color: context.colorScheme.error),
            ),
      trailing: error == null ? const ActivityIndicator(size: 20) : null,
    );
  }
}

class _VisitorItem extends StatelessWidget {
  const _VisitorItem({super.key, required this.entry});

  final PanelServerVisitor entry;

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final (:server, :visitor) = entry;
    final usage = [
      visitor.usageLabel(appLocalizations),
      ?visitor.endingLabel(appLocalizations, DateTime.now()),
    ].join(' · ');
    return DecorationListItem(
      title: Text(visitor.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${server.name} · '),
                TextSpan(
                  text: visitor.stateLabel(appLocalizations),
                  style: TextStyle(
                    color: visitor.stateColor(context.colorScheme),
                  ),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(usage),
          Text(
            appLocalizations.panelVisitorLastActive(
              panelLastActiveLabel(context, visitor),
            ),
          ),
        ],
      ),
      trailing: const DisclosureIndicator(),
      onPressed: () => openPanelVisitor(context, server, visitor),
    );
  }
}

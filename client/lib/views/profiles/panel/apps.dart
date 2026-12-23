import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/desktop/app_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/software.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

String _categoryTitle(AppLocalizations l, String category) =>
    switch (category) {
      'web' => l.panelAppCategoryWeb,
      'container' => l.panelAppCategoryContainer,
      'tools' => l.panelAppCategoryTools,
      'ai' => l.panelAppCategoryAi,
      _ => category,
    };

class PanelAppsView extends ConsumerStatefulWidget {
  const PanelAppsView({
    super.key,
    required this.serverId,
    this.onOpenApp,
    this.onOpenTerminal,
  });

  final String serverId;

  /// Shows an app in a window of its own; null pushes its page over this one.
  final ValueChanged<String>? onOpenApp;
  final ValueChanged<String>? onOpenTerminal;

  @override
  ConsumerState<PanelAppsView> createState() => _PanelAppsViewState();
}

class _PanelAppsViewState extends ConsumerState<PanelAppsView>
    with
        WidgetsBindingObserver,
        ActivePollingMixin<PanelAppsView>,
        PanelAppActions<PanelAppsView> {
  DateTime? _dismissed;

  @override
  String get serverId => widget.serverId;

  /// A gateway's end is told where it was started.
  @override
  bool announces(PanelAppJob job) => job.target.isEmpty;

  void _open(String appId) {
    final opener = widget.onOpenApp;
    if (opener != null) {
      opener(appId);
      return;
    }
    unawaited(
      BaseNavigator.push(
        context,
        PanelAppView(serverId: serverId, appId: appId),
      ),
    );
  }

  Widget _jobSection(PanelAppJob job) {
    final l = context.appLocalizations;
    final colors = context.colorScheme;
    final running = job.isRunning;
    final detail = running || job.error.isEmpty
        ? job.log.lastOrNull
        : job.error;
    return generateSection(
      title: l.panelAppLastAction,
      atTop: true,
      actions: [
        if (!running)
          IconButtonData(
            glyph: AppGlyphs.close,
            tooltip: l.close,
            onPressed: () => setState(() => _dismissed = job.startedAt),
          ),
      ],
      items: [
        DecorationListItem(
          leading: running
              ? const ActivityIndicator(size: 20)
              : GlyphIcon(AppGlyphs.error, color: colors.error),
          title: Text(
            running
                ? '${panelAppName(job.app)} · ${panelAppBusyText(l, job.action)}'
                : panelAppFailedText(l, job),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: detail == null
              ? null
              : Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const DisclosureIndicator(),
          onPressed: () => _open(job.app),
        ),
      ],
    );
  }

  Widget _appRow(PanelApps apps, PanelApp app) {
    final l = context.appLocalizations;
    final job = apps.job;
    final jobAction = job != null && job.isRunning && job.app == app.id
        ? job.action
        : null;
    final busy = sendingApp == app.id || jobAction != null;
    final status = panelAppStatus(l, app);
    final description = panelAppDescription(l, app.id);
    final stacked = ViewScope.isMobileOf(context);
    return ContextMenuRegion(
      key: ValueKey(app.id),
      menuItems: appMenuItems(
        apps,
        app,
        onOpen: () => _open(app.id),
        onOpenTerminal: (command) => openPanelTerminal(
          context,
          serverId: serverId,
          title: panelAppName(app.id),
          command: command,
          onOpenTerminal: widget.onOpenTerminal,
        ),
      ),
      child: DecorationListItem(
        leading: PanelAppIcon(
          art: panelSoftwareArt(app.id),
          monogram: panelAppName(app.id),
          size: 40,
        ),
        title: Text(panelAppLabel(l, app.id)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (description != null)
              Text(description, maxLines: 4, overflow: TextOverflow.ellipsis),
            if (stacked && apps.supported)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: PanelStatusPill(status: status),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (busy)
              const ActivityIndicator(size: 20)
            else if (!stacked && apps.supported)
              Flexible(
                child: Text(
                  status.text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: status.tone.colorOf(context.colorScheme),
                  ),
                ),
              ),
            const DisclosureIndicator(),
          ],
        ),
        onPressed: () => _open(app.id),
      ),
    );
  }

  Widget _body(PanelApps apps) {
    final l = context.appLocalizations;
    final job = apps.job;
    final categories = <String, List<PanelApp>>{};
    for (final app in apps.apps) {
      (categories[app.category] ??= []).add(app);
    }
    final showJob =
        job != null &&
        !panelRetiredApps.contains(job.app) &&
        (job.isRunning ||
            (job.state == 'failed' && job.startedAt != _dismissed));
    return Column(
      children: [
        if (!apps.supported)
          generateSection(
            atTop: true,
            items: [
              DecorationListItem(
                leading: GlyphIcon(
                  AppGlyphs.warning,
                  color: context.colorScheme.warning,
                ),
                title: Text(l.panelAppUnsupported),
                subtitle: Text(panelAppUnsupportedReason(l, apps.reason)),
              ),
            ],
          ),
        if (showJob && apps.supported) _jobSection(job),
        for (final (index, MapEntry(key: category, value: items))
            in categories.entries.indexed)
          generateSection(
            title: _categoryTitle(l, category),
            atTop: index == 0 && apps.supported && !showJob,
            items: [for (final app in items) _appRow(apps, app)],
            footer: index == categories.length - 1 && apps.supported
                ? l.panelAppSource
                : null,
            last: index == categories.length - 1,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: l.panelAppCenter,
        iconActions: [
          IconButtonData(
            glyph: AppGlyphs.refresh,
            tooltip: l.refresh,
            onPressed: refreshApps,
          ),
        ],
        body: PanelAsyncBody(
          value: ref.watch(panelAppsProvider(serverId)),
          onRetry: refreshApps,
          builder: (apps) => ListView(
            padding: context.listInsets.page().copyWith(
              top: context.contentTopPadding,
              bottom: 16 + context.bottomInset,
            ),
            children: [_body(apps)],
          ),
        ),
      ),
    );
  }
}

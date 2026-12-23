import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/dashboard/style.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/catalog.dart';
import 'package:fl_clash/views/profiles/panel/software/charts.dart';
import 'package:fl_clash/views/profiles/panel/software/sites_address.dart';
import 'package:fl_clash/views/profiles/panel/software/sites_form.dart';
import 'package:fl_clash/views/profiles/panel/software/sites_picture.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/views/profiles/panel/software/window.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a site in the user's browser.
@visibleForTesting
Future<bool> Function(Uri uri) launchPanelSite = launchUrl;

/// The websites nginx or Caddy serves. They show while it is stopped too: the
/// one in the way of a line has to be seen to be deleted.
class PanelSitesWindow extends ConsumerWidget {
  const PanelSitesWindow({
    super.key,
    required this.serverId,
    required this.server,
    this.onOpenTerminal,
  });

  final String serverId;

  /// `nginx` or `caddy`.
  final String server;
  final ValueChanged<String>? onOpenTerminal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final sites = panelSitesProvider(serverId, server);
    final log = panelSiteLogProvider(serverId, server);
    return PanelSoftwareWindow(
      serverId: serverId,
      appId: server,
      onOpenTerminal: onOpenTerminal,
      needsRunning: false,
      onRefresh: () => ref
        ..invalidate(sites)
        ..invalidate(log),
      tabs: [
        (
          label: l.panelAppPurposeWebsite,
          builder: (_) => _SitesPage(serverId: serverId, server: server),
        ),
        (
          label: l.overview,
          builder: (_) => _OverviewPage(serverId: serverId, server: server),
        ),
        (
          label: l.logs,
          builder: (_) => _LogPage(serverId: serverId, server: server),
        ),
      ],
    );
  }
}

/// Caddy settings the panel can read but neither check nor load.
bool _isReadOnly(PanelSites sites) =>
    sites.configError.contains('environment variables');

/// What keeps websites from being added or changed, over either page.
List<Widget> _notices(BuildContext context, PanelSites sites, String server) {
  final l = context.appLocalizations;
  return [
    if (!sites.running && sites.sites.isNotEmpty)
      PanelNotice(
        title: l.panelAppNotRunning(panelAppName(server)),
        message: l.panelSiteStoppedTip,
      ),
    if (!sites.configOk)
      _isReadOnly(sites)
          ? PanelNotice(title: l.panelSiteConfigEnv)
          : PanelNotice(
              tone: PanelTone.bad,
              title: l.panelSiteConfigBroken,
              message: l.panelSiteConfigBrokenTip,
              action: sites.configError.isEmpty
                  ? null
                  : SelectableText(
                      sites.configError,
                      style: AppTextStyle.footnote
                          .of(context)
                          .toJetBrainsMono
                          .copyWith(
                            color: context.colorScheme.onErrorContainer,
                          ),
                    ),
            ),
  ];
}

class _SitesPage extends ConsumerStatefulWidget {
  const _SitesPage({required this.serverId, required this.server});

  final String serverId;
  final String server;

  @override
  ConsumerState<_SitesPage> createState() => _SitesPageState();
}

class _SitesPageState extends ConsumerState<_SitesPage> {
  /// The sites after changes the panel made and [of] does not have yet.
  ({PanelSites of, List<PanelSite> sites})? _changedSites;
  String? _deleting;

  PanelSitesProvider get _provider =>
      panelSitesProvider(widget.serverId, widget.server);

  List<PanelSite> _current(PanelSites data) {
    final changed = _changedSites;
    return changed != null && identical(changed.of, data)
        ? changed.sites
        : data.sites;
  }

  /// Puts [site] where the one [id] names was: changing the domain or the port
  /// of a site gives it another id.
  void _changed(String? id, PanelSite? site) {
    final data = mounted ? ref.read(_provider).value : null;
    if (data == null) {
      return;
    }
    final sites = [
      for (final old in _current(data))
        if (old.id == id || old.id != site?.id) old,
    ];
    final at = sites.indexWhere((old) => old.id == id);
    sites.removeWhere((old) => old.id == id);
    if (site != null) {
      sites.insert(at < 0 ? sites.length : at, site);
    }
    setState(() => _changedSites = (of: data, sites: sites));
  }

  Future<void> _edit([PanelSite? site]) async {
    final saved = await showPanelSiteForm(
      context,
      serverId: widget.serverId,
      server: widget.server,
      site: site,
    );
    if (saved != null) {
      _changed(site?.id, saved);
    }
  }

  Future<void> _delete(PanelSite site) async {
    final l = context.appLocalizations;
    final confirmed = await dialogs.showMessage(
      title: l.panelSiteDelete,
      message: TextSpan(text: l.panelSiteDeleteTip(_nameOf(l, site))),
      confirmText: l.delete,
      destructive: true,
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() => _deleting = site.id);
    final desk = ref.read(panelDeskProvider.notifier);
    final deleted = await panelRun(
      () => desk.deleteSite(widget.serverId, widget.server, site.id),
    );
    if (deleted) {
      _changed(site.id, null);
    }
    if (mounted) {
      setState(() => _deleting = null);
    }
  }

  /// Saving would undo what a certificate tool added to the panel's file.
  bool _canEdit(PanelSite site) =>
      site.kind != 'other' && (!site.https || widget.server == 'caddy');

  Widget _addButton(PanelSites data) => FilledButton.icon(
    onPressed: data.running && data.configOk ? () => unawaited(_edit()) : null,
    icon: const GlyphIcon(AppGlyphs.add, fill: 1),
    label: Text(context.appLocalizations.panelSiteAdd),
  );

  Widget _page(PanelSites data) {
    final l = context.appLocalizations;
    final host = ref.watch(panelServerProvider(widget.serverId))?.host ?? '';
    final sites = _current(data);
    final readOnly = _isReadOnly(data);
    return PanelSoftwarePage(
      gap: 12,
      children: [
        ..._notices(context, data, widget.server),
        if (sites.isEmpty)
          PanelEmptyState(
            picture: const PanelSitePicture(kind: 'proxy'),
            title: l.panelSiteEmpty,
            action: _addButton(data),
          )
        else ...[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _addButton(data),
          ),
          for (final (index, site) in sites.indexed)
            _SiteCard(
              key: ValueKey((site.id, index)),
              site: site,
              url: site.urlOn(host),
              running: data.running,
              deleting: _deleting == site.id && site.managed,
              onEdit: data.running && !readOnly && _canEdit(site)
                  ? () => unawaited(_edit(site))
                  : null,
              onDelete: _deleting == null && !readOnly
                  ? () => unawaited(_delete(site))
                  : null,
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: ref.watch(_provider),
      onRetry: () => ref.invalidate(_provider),
      builder: _page,
    );
  }
}

String _nameOf(AppLocalizations l, PanelSite site) {
  final name = site.names.firstOrNull;
  return name == null ? l.panelSiteAnyDomain : panelSiteDomainText(name);
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({
    super.key,
    required this.site,
    required this.url,
    required this.running,
    required this.deleting,
    required this.onEdit,
    required this.onDelete,
  });

  static const _well = 44.0;
  static const _gap = 14.0;

  final PanelSite site;

  /// Null for a name no browser can open.
  final Uri? url;
  final bool running;
  final bool deleting;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  List<Widget> _actions(BuildContext context) {
    final l = context.appLocalizations;
    final url = this.url;
    return [
      if (url != null)
        IconButton(
          tooltip: l.openInBrowser,
          onPressed: running ? () => unawaited(launchPanelSite(url)) : null,
          icon: const GlyphIcon(AppGlyphs.openExternal, size: 20),
        ),
      if (site.managed) ...[
        IconButton(
          tooltip: l.edit,
          onPressed: onEdit,
          icon: const GlyphIcon(AppGlyphs.edit, size: 20),
        ),
        IconButton(
          tooltip: l.delete,
          onPressed: onDelete,
          icon: deleting
              ? const ActivityIndicator(size: 18)
              : const GlyphIcon(AppGlyphs.delete, size: 20),
        ),
      ],
    ];
  }

  Widget _text(BuildContext context) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final muted = colorScheme.onSurfaceVariant;
    final others = site.names.skip(1).map(panelSiteDomainText).join(' · ');
    final usual = site.https ? panelSiteHttpsPort : panelSiteHttpPort;
    final source = panelSiteSource(l, site.kind, site.target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text.rich(
          TextSpan(
            text: _nameOf(l, site),
            children: [
              if (site.visitorPort != usual)
                TextSpan(
                  text: ':${site.visitorPort}',
                  style: TextStyle(color: muted),
                ),
              if (site.https)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 6),
                    child: Tooltip(
                      message: l.panelSiteEncrypted,
                      child: GlyphIcon(
                        AppGlyphs.lock,
                        size: 16,
                        fill: 1,
                        color: colorScheme.success,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.title3.of(context, emphasized: true),
        ),
        if (others.isNotEmpty)
          Text(others, style: DashboardText.label(context)),
        if (source != null || site.file.isNotEmpty)
          Text(
            source ?? site.file,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyle.subheadline.of(context).copyWith(color: muted),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final actions = _actions(context);
    final tag = site.managed
        ? null
        : PanelStatusPill(
            status: (
              text: context.appLocalizations.panelSiteHandmade,
              tone: PanelTone.neutral,
            ),
          );
    final body = Row(
      spacing: _gap,
      children: [
        SizedBox.square(
          dimension: _well,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: SurfaceLevel.inset.colorOf(colorScheme),
              shape: AppShape.circle,
            ),
            child: Center(
              child: GlyphIcon(
                panelSiteGlyph(site.kind),
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Expanded(child: _text(context)),
      ],
    );
    return Card(
      inert: true,
      radius: AppCorner.lg,
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      child: IconTheme.merge(
        data: IconThemeData(color: colorScheme.onSurfaceVariant),
        child: WidthBuilder(
          builder: (_, width) => width < panelNarrowWidth
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    body,
                    Row(
                      children: [
                        if (tag != null) ...[
                          const SizedBox(width: _well + _gap),
                          tag,
                        ],
                        const Spacer(),
                        ...actions,
                      ],
                    ),
                  ],
                )
              : Row(
                  spacing: 12,
                  children: [
                    Expanded(child: body),
                    ?tag,
                    Row(mainAxisSize: MainAxisSize.min, children: actions),
                  ],
                ),
        ),
      ),
    );
  }
}

class _OverviewPage extends ConsumerStatefulWidget {
  const _OverviewPage({required this.serverId, required this.server});

  final String serverId;
  final String server;

  @override
  ConsumerState<_OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends ConsumerState<_OverviewPage> {
  var _reloading = false;

  Future<void> _reload() async {
    final l = context.appLocalizations;
    setState(() => _reloading = true);
    final desk = ref.read(panelDeskProvider.notifier);
    final error = await panelFormChange(
      () => desk.reloadSites(widget.serverId, widget.server),
    );
    if (error == null) {
      dialogs.showBanner(l.panelSiteReloaded, level: BannerLevel.success);
    } else {
      dialogs.showBanner(
        panelErrorField(error) == 'config'
            ? l.panelSiteConfigBroken
            : userFacingErrorMessage(error, l),
        level: BannerLevel.error,
      );
    }
    if (mounted) {
      if (error != null) {
        ref.invalidate(panelSitesProvider(widget.serverId, widget.server));
      }
      setState(() => _reloading = false);
    }
  }

  Widget? _visits() {
    final l = context.appLocalizations;
    final log = ref.watch(panelSiteLogProvider(widget.serverId, widget.server));
    final visits = countPanelSiteVisits(log.value ?? const []);
    final shares = [
      (label: l.panelSiteVisitOk, value: visits.opened),
      (label: l.panelSiteVisitMoved, value: visits.moved),
      (label: l.panelSiteVisitMissing, value: visits.missing),
      (label: l.panelSiteVisitFailed, value: visits.failed),
    ];
    final total = shares.fold(0, (sum, share) => sum + share.value);
    if (total == 0) {
      return null;
    }
    return PanelBlock(
      title: l.panelSiteVisits,
      child: PanelDonut(
        total: '$total',
        label: l.panelSiteVisitsUnit,
        shares: [
          for (final (:label, :value) in shares)
            (label: label, value: value, text: '$value'),
        ],
      ),
    );
  }

  Widget _page(PanelSites data) {
    final l = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final sites = data.sites;
    final readOnly = _isReadOnly(data);
    final encrypted = sites.where((site) => site.https).length;
    final canReload = data.running && !readOnly && !_reloading;
    final reloadColor = canReload ? null : colorScheme.onSurface.opacity38;
    return PanelSoftwarePage(
      children: [
        ..._notices(context, data, widget.server),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Expanded(
                child: PanelStatCard(
                  glyph: AppGlyphs.proxies,
                  title: l.panelAppPurposeWebsite,
                  value: '${sites.length}',
                  caption: encrypted == 0
                      ? ''
                      : '${l.panelSiteEncrypted} · $encrypted',
                ),
              ),
              if (!readOnly)
                Expanded(
                  child: PanelStatCard(
                    glyph: data.configOk
                        ? AppGlyphs.checkCircle
                        : AppGlyphs.error,
                    title: l.panelSiteCheck,
                    value: data.configOk
                        ? l.panelSiteCheckOk
                        : l.panelSiteCheckBad,
                    color: data.configOk
                        ? colorScheme.success
                        : colorScheme.error,
                  ),
                ),
            ],
          ),
        ),
        ?_visits(),
        generateGroup([
          DecorationListItem(
            leading: _reloading
                ? const ActivityIndicator(size: 20)
                : GlyphIcon(AppGlyphs.sync, color: reloadColor),
            title: Text(
              l.panelSiteReload,
              style: TextStyle(color: reloadColor),
            ),
            subtitle: Text(l.panelSiteReloadTip),
            onPressed: canReload ? () => unawaited(_reload()) : null,
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = panelSitesProvider(widget.serverId, widget.server);
    return PanelSoftwareContent(
      serverId: widget.serverId,
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      builder: _page,
    );
  }
}

class _LogPage extends ConsumerWidget {
  const _LogPage({required this.serverId, required this.server});

  final String serverId;
  final String server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = panelSiteLogProvider(serverId, server);
    return PanelLogPane(
      value: ref.watch(provider),
      onRefresh: () => ref.refresh(provider.future),
    );
  }
}

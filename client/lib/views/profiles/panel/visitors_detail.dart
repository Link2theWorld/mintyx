import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/visitors.dart';
import 'package:fl_clash/views/profiles/panel/visitors_apps.dart';
import 'package:fl_clash/views/profiles/panel/visitors_remote.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PanelVisitorView extends ConsumerWidget {
  const PanelVisitorView({
    super.key,
    required this.serverId,
    required this.visitorId,
  });

  final String serverId;
  final int visitorId;

  void _refresh(WidgetRef ref) {
    ref
      ..invalidate(panelVisitorsProvider(serverId))
      ..invalidate(panelShareProvider(serverId, visitorId))
      ..invalidate(panelRemoteLinesProvider(serverId, visitorId))
      ..invalidate(panelLineListProvider(serverId))
      ..invalidate(panelExitsProvider(serverId));
  }

  void _delete(
    BuildContext context,
    WidgetRef ref,
    PanelServer server,
    PanelVisitor visitor,
  ) {
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    unawaited(
      PanelVisitorCommands(ref, server, visitor).delete(
        onDeleted: () {
          if (route == null || !route.isActive) {
            return;
          }
          if (route.isCurrent) {
            navigator.pop();
          } else {
            navigator.removeRoute(route);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final server = ref.watch(panelServerProvider(serverId));
    final visitors = ref.watch(panelVisitorsProvider(serverId));
    final visitor = visitors.value?.firstWhereOrNull(
      (item) => item.id == visitorId,
    );
    final scaffold = Scaffold(
      backgroundColor: SkyColors.of(context).clear,
      title: visitor?.name ?? '',
      iconActions: [
        if (server != null && visitor != null)
          IconButtonData(
            glyph: AppGlyphs.edit,
            tooltip: appLocalizations.edit,
            onPressed: () =>
                openPanelVisitorEditor(context, server, visitor: visitor),
          ),
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: appLocalizations.refresh,
          isLoading: visitors.isLoading,
          onPressed: () => _refresh(ref),
        ),
      ],
      menuItems: server == null || visitor == null
          ? const []
          : panelVisitorMenuItems(
              context,
              ref,
              server: server,
              visitor: visitor,
              hasLocalProfile: false,
              includeEdit: false,
              includeImport: false,
              onDelete: () => _delete(context, ref, server, visitor),
            ),
      body: server == null
          ? const SizedBox.shrink()
          : PanelAsyncBody<List<PanelVisitor>>(
              value: visitors,
              onRetry: () => _refresh(ref),
              builder: (visitors) => switch (visitors.firstWhereOrNull(
                (item) => item.id == visitorId,
              )) {
                final visitor? => _VisitorBody(
                  server: server,
                  visitor: visitor,
                ),
                null => NullStatus(
                  illustration: NullStatusIllustration.data,
                  label: appLocalizations.panelNotFound,
                ),
              },
            ),
    );
    return PanelBackdrop(
      child: PanelVisitorsPolling(serverId: serverId, child: scaffold),
    );
  }
}

class _VisitorBody extends ConsumerWidget {
  const _VisitorBody({required this.server, required this.visitor});

  final PanelServer server;
  final PanelVisitor visitor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final share = ref.watch(panelShareProvider(server.id, visitor.id));
    final remoteLines = ref.watch(
      panelRemoteLinesProvider(server.id, visitor.id),
    );
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: _Usage(server: server, visitor: visitor),
              ),
              SliverToBoxAdapter(
                child: _Access(server: server, visitor: visitor),
              ),
              SliverToBoxAdapter(
                child: _Profile(server: server, visitor: visitor),
              ),
              ..._shareSections(context, share),
              ...panelRemoteLineSections(
                context,
                server: server,
                visitor: visitor,
                remoteLines: remoteLines,
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _shareSections(
    BuildContext context,
    AsyncValue<PanelShare> share,
  ) {
    final appLocalizations = context.appLocalizations;
    final value = share.value;
    if (value == null) {
      return [
        SliverToBoxAdapter(
          child: generateSection(
            title: appLocalizations.panelVisitorSubscriptions,
            items: [panelSectionNote(context, error: share.error)],
          ),
        ),
      ];
    }
    return [
      SliverToBoxAdapter(
        child: generateSection(
          title: appLocalizations.panelVisitorSubscriptions,
          footer: appLocalizations.panelVisitorSubscriptionsHint,
          items: [
            for (final subscription in value.subscriptions)
              _ShareItem(
                key: ValueKey(subscription.format),
                title: panelShareFormatLabel(
                  appLocalizations,
                  subscription.format,
                ),
                value: subscription.url,
                notes: [
                  for (final omitted in subscription.omitted)
                    appLocalizations.panelVisitorOmitted(
                      omitted.lineName,
                      omitted.reason,
                    ),
                ],
              ),
          ],
        ),
      ),
      if (value.links.isEmpty)
        SliverToBoxAdapter(
          child: generateSection(
            title: appLocalizations.panelVisitorLinks,
            items: [
              DecorationListItem(
                title: Text(
                  appLocalizations.panelVisitorNoLinks,
                  style: AppTextStyle.body.of(context).toLight,
                ),
              ),
            ],
          ),
        )
      else
        generateSliverSection(
          title: appLocalizations.panelVisitorLinks,
          footer: appLocalizations.panelVisitorLinksHint,
          items: value.links,
          itemBuilder: (link) => _ShareItem(
            key: ValueKey(link.lineId),
            title: link.lineName,
            value: link.uri,
          ),
        ),
      SliverToBoxAdapter(
        child: PanelVisitorClientApps(
          initialOs: panelDeviceOsOf(
            isAndroid: system.isAndroid,
            isWindows: system.isWindows,
            isMacOS: system.isMacOS,
          ),
        ),
      ),
    ];
  }
}

class _Usage extends ConsumerWidget {
  const _Usage({required this.server, required this.visitor});

  final PanelServer server;
  final PanelVisitor visitor;

  String? _ending(AppLocalizations appLocalizations, DateTime now) {
    final expiresAt = visitor.expiresAt;
    final days = visitor.daysLeft(now);
    if (expiresAt == null || days == null) {
      return null;
    }
    if (!expiresAt.isAfter(now)) {
      return appLocalizations.visitorExpired;
    }
    return days <= 0
        ? appLocalizations.panelVisitorEndsToday
        : appLocalizations.profileDaysLeft(days);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final now = DateTime.now();
    final secondary = AppTextStyle.body.of(context).toLight;
    final warning = TextStyle(color: colorScheme.warning);
    Widget value(String text) => Text(text, style: secondary);
    final fraction = visitor.usedFraction;
    final used = visitor.used.traffic.show;
    final stateColor = switch (visitor.disabled) {
      '' => colorScheme.success,
      'quota' => colorScheme.warning,
      'expired' => colorScheme.error,
      _ => null,
    };
    final resetDay = visitor.quotaResetDay;
    final nextResetAt = visitor.nextResetAt;
    final ending = _ending(appLocalizations, now);
    return generateSection(
      atTop: true,
      footer: visitor.canToggle
          ? null
          : appLocalizations.panelVisitorEnableHint,
      items: [
        ListItem.toggle(
          title: Text(appLocalizations.panelVisitorOn),
          subtitle: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: visitor.stateLabel(appLocalizations),
                  style: TextStyle(color: stateColor),
                ),
                if (visitor.isNearQuota)
                  TextSpan(
                    text: '\n${appLocalizations.panelVisitorNearQuota}',
                    style: warning,
                  ),
                if (visitor.isNearExpiry(now))
                  TextSpan(
                    text: '\n${appLocalizations.panelVisitorNearExpiry}',
                    style: warning,
                  ),
              ],
            ),
          ),
          value: visitor.isEnabled,
          onChanged: visitor.canToggle
              ? (enabled) => PanelVisitorCommands(
                  ref,
                  server,
                  visitor,
                ).setEnabled(enabled)
              : null,
        ),
        DecorationListItem(
          title: Text(appLocalizations.traffic),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                '↑ ${visitor.usedUp.traffic.show}  ↓ ${visitor.usedDown.traffic.show}',
              ),
              if (fraction != null)
                LinearProgressIndicator(
                  value: fraction,
                  backgroundColor: colorScheme.primary.opacity15,
                ),
            ],
          ),
          trailing: value(
            fraction == null
                ? appLocalizations.panelVisitorUsageUnlimited(used)
                : appLocalizations.panelUsage(
                    used,
                    visitor.quotaBytes.traffic.show,
                  ),
          ),
        ),
        DecorationListItem(
          title: Text(appLocalizations.panelVisitorResetDay),
          subtitle: nextResetAt == null
              ? null
              : Text(
                  appLocalizations.panelVisitorNextReset(
                    nextResetAt.showMinute,
                  ),
                ),
          trailing: value(
            resetDay == 0
                ? appLocalizations.panelVisitorResetDayNever
                : appLocalizations.panelVisitorResetDayOption(resetDay),
          ),
        ),
        DecorationListItem(
          title: Text(appLocalizations.panelVisitorExpiry),
          subtitle: ending == null ? null : Text(ending),
          trailing: value(
            visitor.expiresAt?.show ?? appLocalizations.panelVisitorNever,
          ),
        ),
      ],
    );
  }
}

class _Access extends ConsumerWidget {
  const _Access({required this.server, required this.visitor});

  final PanelServer server;
  final PanelVisitor visitor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final secondary = AppTextStyle.body.of(context).toLight;
    final exits = ref.watch(panelExitsProvider(server.id)).value;
    final lines = ref.watch(panelLinesProvider(server.id)).value;
    final exitId = visitor.exitId;
    final lineIds = visitor.lineIds;
    final createdAt = visitor.createdAt;
    return generateSection(
      items: [
        DecorationListItem(
          title: Text(appLocalizations.panelVisitorExit),
          trailing: Text(
            exitId == null
                ? appLocalizations.panelVisitorExitLine
                : exits?.firstWhereOrNull((exit) => exit.id == exitId)?.name ??
                      '#$exitId',
            style: secondary,
          ),
        ),
        DecorationListItem(
          title: Text(appLocalizations.panelVisitorLines),
          subtitle: switch (lineIds) {
            null => Text(appLocalizations.panelVisitorLinesAll),
            [] => Text(
              appLocalizations.panelVisitorNoLines,
              style: TextStyle(color: context.colorScheme.warning),
            ),
            _ => Text(
              [
                for (final id in lineIds)
                  lines?.firstWhereOrNull((line) => line.id == id)?.name ??
                      '#$id',
              ].join('\n'),
            ),
          },
        ),
        if (createdAt != null)
          DecorationListItem(
            title: Text(appLocalizations.panelVisitorCreatedAt),
            trailing: Text(createdAt.showMinute, style: secondary),
          ),
      ],
    );
  }
}

class _Profile extends ConsumerWidget {
  const _Profile({required this.server, required this.visitor});

  final PanelServer server;
  final PanelVisitor visitor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final hasLocalProfile = watchPanelVisitorProfile(ref, server, visitor.id);
    return generateSection(
      items: [
        DecorationListItem(
          leading: GlyphIcon(
            hasLocalProfile ? AppGlyphs.sync : AppGlyphs.cloudDownload,
          ),
          title: Text(
            hasLocalProfile
                ? appLocalizations.refreshSubscription
                : appLocalizations.importAsProfile,
          ),
          onPressed: () {
            final commands = PanelVisitorCommands(ref, server, visitor);
            unawaited(
              hasLocalProfile
                  ? commands.refreshSubscription()
                  : commands.importProfile(),
            );
          },
        ),
      ],
    );
  }
}

/// A subscription or line link: a tap copies it, and [notes] say which lines
/// it leaves out.
class _ShareItem extends StatelessWidget {
  const _ShareItem({
    super.key,
    required this.title,
    required this.value,
    this.notes = const [],
  });

  final String title;
  final String value;
  final List<String> notes;

  void _copy() => unawaited(dialogs.copy(value));

  void _showQrCode() =>
      unawaited(dialogs.showQrCode(title: title, data: value));

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final warning = TextStyle(color: context.colorScheme.warning);
    return ContextMenuRegion(
      menuBuilder: (_) => [
        PopupMenuItem(
          glyph: AppGlyphs.copy,
          label: appLocalizations.copyLink,
          onPressed: _copy,
        ),
        PopupMenuItem(
          glyph: AppGlyphs.qrCode,
          label: appLocalizations.qrcode,
          onPressed: _showQrCode,
        ),
      ],
      child: DecorationListItem(
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(value, maxLines: 2, overflow: TextOverflow.ellipsis),
            for (final note in notes) Text(note, style: warning),
          ],
        ),
        trailing: DetailButton(
          glyph: AppGlyphs.qrCode,
          tooltip: appLocalizations.qrcode,
          onPressed: _showQrCode,
        ),
        onPressed: _copy,
      ),
    );
  }
}

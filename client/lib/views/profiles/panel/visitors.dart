import 'dart:async';

import 'package:collection/collection.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/visitors_detail.dart';
import 'package:fl_clash/views/profiles/panel/visitors_form.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> openPanelVisitorEditor(
  BuildContext context,
  PanelServer server, {
  PanelVisitor? visitor,
}) {
  return showFormSheet<void>(
    context: context,
    props: SheetProps(backgroundColor: SkyColors.of(context).paper),
    builder: (_) => PanelVisitorForm(server: server, visitor: visitor),
  );
}

void openPanelVisitor(
  BuildContext context,
  PanelServer server,
  PanelVisitor visitor,
) {
  unawaited(
    BaseNavigator.push(
      context,
      PanelVisitorView(serverId: server.id, visitorId: visitor.id),
    ),
  );
}

/// Only an SSH panel keeps a visitor's subscription as a local profile, which
/// a refresh then fetches again through the tunnel.
bool watchPanelVisitorProfile(
  WidgetRef ref,
  PanelServer server,
  int visitorId,
) {
  final profileId = server.isSsh ? server.visitorProfiles[visitorId] : null;
  return profileId != null &&
      ref.watch(
        profilesProvider.select(
          (profiles) => profiles.getProfile(profileId) != null,
        ),
      );
}

const _nearQuota = 0.9;
const _nearExpiryDays = 3;

extension PanelVisitorStateExt on PanelVisitor {
  double? get usedFraction => quotaBytes <= 0 ? null : used / quotaBytes;

  bool get isNearQuota => isEnabled && (usedFraction ?? 0) >= _nearQuota;

  /// Calendar days from [now] to the local day the visitor ends on.
  int? daysLeft(DateTime now) {
    final end = expiresAt?.toLocal();
    if (end == null) {
      return null;
    }
    final days = DateTime(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime(now.year, now.month, now.day));
    return (days.inHours / 24).round();
  }

  bool isNearExpiry(DateTime now) =>
      isEnabled && (daysLeft(now) ?? _nearExpiryDays + 1) <= _nearExpiryDays;

  String stateLabel(AppLocalizations appLocalizations) => switch (disabled) {
    '' => appLocalizations.panelVisitorActive,
    'quota' => appLocalizations.visitorQuotaReached,
    'expired' => appLocalizations.visitorExpired,
    _ => appLocalizations.panelVisitorPausedByYou,
  };

  Color? stateColor(ColorScheme colorScheme) => switch (disabled) {
    'quota' => colorScheme.warning,
    'expired' => colorScheme.error,
    _ => null,
  };

  String usageLabel(AppLocalizations appLocalizations) => quotaBytes > 0
      ? appLocalizations.panelUsage(used.traffic.show, quotaBytes.traffic.show)
      : appLocalizations.panelVisitorUsageUnlimited(used.traffic.show);

  /// Null for a visitor without an end date.
  String? endingLabel(AppLocalizations appLocalizations, DateTime now) {
    final expiresAt = this.expiresAt;
    final days = daysLeft(now);
    if (expiresAt == null || days == null) {
      return null;
    }
    if (!expiresAt.isAfter(now)) {
      return appLocalizations.panelVisitorEndedOn(expiresAt.show);
    }
    return days <= 0
        ? appLocalizations.panelVisitorEndsToday
        : appLocalizations.profileDaysLeft(days);
  }
}

/// A visitor's actions; the notifiers are read as one starts, so it still
/// finishes once the row or page that started it is gone.
class PanelVisitorCommands {
  PanelVisitorCommands(WidgetRef ref, this.server, this.visitor)
    : _actions = ref.read(panelActionsProvider.notifier),
      _admin = ref.read(panelAdminProvider.notifier),
      _profiles = ref.read(profilesActionProvider.notifier);

  final PanelServer server;
  final PanelVisitor visitor;
  final PanelActions _actions;
  final PanelAdmin _admin;
  final ProfilesAction _profiles;

  void setEnabled(bool enabled) {
    unawaited(
      panelRun(
        () => _actions.setVisitorEnabled(server.id, visitor.id, enabled),
      ),
    );
  }

  Future<void> importProfile() async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.importAsProfile,
      message: TextSpan(text: appLocalizations.importVisitorTip(visitor.name)),
      confirmText: appLocalizations.import,
    );
    if (confirmed != true) {
      return;
    }
    final added = await globalState.safeRun(
      () => _actions.importVisitor(server, visitor),
    );
    if (added == false) {
      dialogs.showBanner(appLocalizations.profileAlreadyAdded);
    }
  }

  Future<void> refreshSubscription() async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.refreshSubscription,
      message: TextSpan(text: appLocalizations.refreshVisitorTip(visitor.name)),
      confirmText: appLocalizations.refresh,
    );
    if (confirmed != true) {
      return;
    }
    final ok = await globalState.safeRun(() async {
      await _actions.refreshVisitorSubscription(server, visitor);
      return true;
    });
    if (ok == true) {
      dialogs.showBanner(
        appLocalizations.subscriptionRefreshed,
        level: BannerLevel.success,
      );
    }
  }

  Future<void> resetTraffic() async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.panelVisitorResetTraffic,
      message: TextSpan(
        text: appLocalizations.panelVisitorResetTip(visitor.name),
      ),
      confirmText: appLocalizations.reset,
    );
    if (confirmed != true) {
      return;
    }
    if (await panelRun(
      () => _admin.resetVisitorTraffic(server.id, visitor.id),
    )) {
      dialogs.showBanner(
        appLocalizations.panelVisitorResetDone,
        level: BannerLevel.success,
      );
    }
  }

  /// Null when the panel could not say; it finds this device's profiles of
  /// the visitor.
  Future<String?> _shareUrl() async {
    try {
      return await _actions.visitorShareUrl(server.id, visitor.id);
    } catch (error) {
      commonPrint.log(compactError(error), logLevel: LogLevel.warning);
      return null;
    }
  }

  Future<void> rotate() async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      title: appLocalizations.panelVisitorRotateTitle(visitor.name),
      message: TextSpan(text: appLocalizations.panelVisitorRotateTip),
      confirmText: appLocalizations.panelVisitorRotate,
      destructive: true,
    );
    if (confirmed != true) {
      return;
    }
    final previousShareUrl = await _shareUrl();
    if (!await panelRun(() => _admin.rotateVisitor(server.id, visitor.id))) {
      return;
    }
    int? moved;
    try {
      moved = await _actions.followVisitorKeys(
        server,
        visitor,
        previousShareUrl: previousShareUrl,
      );
    } catch (error) {
      commonPrint.log(compactError(error), logLevel: LogLevel.warning);
    }
    dialogs.showBanner(switch (moved) {
      null => appLocalizations.panelVisitorRotateDoneStale,
      0 => appLocalizations.panelVisitorRotateDone,
      _ => appLocalizations.panelVisitorRotateDoneHere,
    }, level: moved == null ? BannerLevel.warning : BannerLevel.success);
  }

  /// An edit keeps the subscription's address, so its profiles only refetch.
  Future<void> followEdit() async {
    final appLocalizations = currentAppLocalizations;
    int? refreshed;
    try {
      refreshed = await _actions.refreshVisitorOnDevice(server, visitor);
    } catch (error) {
      commonPrint.log(compactError(error), logLevel: LogLevel.warning);
    }
    dialogs.showBanner(switch (refreshed) {
      null => appLocalizations.panelVisitorSavedStale,
      0 => appLocalizations.panelVisitorSaved,
      _ => appLocalizations.panelVisitorSavedHere,
    }, level: refreshed == null ? BannerLevel.warning : BannerLevel.success);
  }

  /// Once the panel has deleted the visitor, [onDeleted] runs and the
  /// profiles this device has of it are offered for deletion.
  Future<void> delete({VoidCallback? onDeleted}) async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      message: TextSpan(
        text: appLocalizations.panelVisitorDeleteTip(visitor.name),
      ),
      confirmText: appLocalizations.delete,
      destructive: true,
    );
    if (confirmed != true) {
      return;
    }
    final shareUrl = await _shareUrl();
    if (!await panelRun(() => _admin.deleteVisitor(server.id, visitor.id))) {
      return;
    }
    onDeleted?.call();
    dialogs.showBanner(
      appLocalizations.panelVisitorDeleted,
      level: BannerLevel.success,
    );
    final profiles = _actions.visitorProfilesOnDevice(
      server.id,
      visitor.id,
      shareUrl: shareUrl,
    );
    await globalState.safeRun(
      () => _actions.forgetVisitor(server.id, visitor.id),
    );
    if (profiles.isNotEmpty) {
      await _offerProfileDeletion(profiles);
    }
  }

  Future<void> _offerProfileDeletion(List<Profile> profiles) async {
    final appLocalizations = currentAppLocalizations;
    final confirmed = await dialogs.showMessage(
      message: TextSpan(
        text: profiles.length == 1
            ? appLocalizations.panelVisitorDeleteProfilesTip(
                profiles.single.realLabel,
              )
            : appLocalizations.panelVisitorDeleteProfilesTipMany(
                profiles
                    .map(
                      (profile) =>
                          appLocalizations.panelQuotedName(profile.realLabel),
                    )
                    .join(appLocalizations.panelRuleListSeparator),
              ),
      ),
      confirmText: appLocalizations.delete,
      destructive: true,
    );
    if (confirmed != true) {
      return;
    }
    await globalState.safeRun(() async {
      for (final profile in profiles) {
        await _profiles.deleteProfile(profile.id);
      }
    });
  }
}

/// What a visitor's row menu holds; [onDelete] stands in for a plain delete
/// where the caller has to leave a page once it is done.
List<PopupMenuItem> panelVisitorMenuItems(
  BuildContext context,
  WidgetRef ref, {
  required PanelServer server,
  required PanelVisitor visitor,
  required bool hasLocalProfile,
  bool includeEdit = true,
  bool includeImport = true,
  VoidCallback? onDelete,
}) {
  final appLocalizations = context.appLocalizations;
  PanelVisitorCommands commands() => PanelVisitorCommands(ref, server, visitor);
  return [
    if (includeEdit)
      PopupMenuItem(
        glyph: AppGlyphs.edit,
        label: appLocalizations.edit,
        onPressed: () =>
            openPanelVisitorEditor(context, server, visitor: visitor),
      ),
    if (includeImport)
      if (hasLocalProfile)
        PopupMenuItem(
          glyph: AppGlyphs.sync,
          label: appLocalizations.refreshSubscription,
          onPressed: () => commands().refreshSubscription(),
        )
      else
        PopupMenuItem(
          glyph: AppGlyphs.cloudDownload,
          label: appLocalizations.importAsProfile,
          onPressed: () => commands().importProfile(),
        ),
    PopupMenuItem(
      glyph: AppGlyphs.reset,
      label: appLocalizations.panelVisitorResetTraffic,
      onPressed: () => commands().resetTraffic(),
    ),
    PopupMenuItem(
      glyph: AppGlyphs.key,
      label: appLocalizations.panelVisitorRotate,
      onPressed: () => commands().rotate(),
    ),
    PopupMenuItem(
      danger: true,
      glyph: AppGlyphs.delete,
      label: appLocalizations.delete,
      section: const PopupMenuSection(),
      onPressed: onDelete ?? () => commands().delete(),
    ),
  ];
}

class PanelVisitorItem extends ConsumerWidget {
  const PanelVisitorItem({
    super.key,
    required this.server,
    required this.visitor,
  });

  final PanelServer server;
  final PanelVisitor visitor;

  List<Widget> _notes(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final colorScheme = context.colorScheme;
    final warning = TextStyle(color: colorScheme.warning);
    final now = DateTime.now();
    final nextResetAt = visitor.nextResetAt;
    final timing = [
      visitor.endingLabel(appLocalizations, now),
      if (nextResetAt != null)
        appLocalizations.panelVisitorNextReset(nextResetAt.show),
    ].nonNulls.join(' · ');
    final exitId = visitor.exitId;
    final lineIds = visitor.lineIds;
    return [
      Text.rich(
        TextSpan(
          children: [
            TextSpan(text: visitor.usageLabel(appLocalizations)),
            if (!visitor.isEnabled)
              TextSpan(
                text: ' · ${visitor.stateLabel(appLocalizations)}',
                style: TextStyle(color: visitor.stateColor(colorScheme)),
              ),
            if (visitor.isNearQuota)
              TextSpan(
                text: ' · ${appLocalizations.panelVisitorNearQuota}',
                style: warning,
              ),
            if (visitor.isNearExpiry(now))
              TextSpan(
                text: ' · ${appLocalizations.panelVisitorNearExpiry}',
                style: warning,
              ),
          ],
        ),
      ),
      if (timing.isNotEmpty) Text(timing),
      if (exitId != null)
        Text(
          appLocalizations.panelVisitorExitNote(
            ref.watch(
                  panelExitsProvider(server.id).select(
                    (exits) => exits.value
                        ?.firstWhereOrNull((exit) => exit.id == exitId)
                        ?.name,
                  ),
                ) ??
                '#$exitId',
          ),
        ),
      if (lineIds != null)
        if (lineIds.isEmpty)
          Text(appLocalizations.panelVisitorNoLines, style: warning)
        else
          Text(
            appLocalizations.panelVisitorLinesNote(
              ref.watch(
                panelLinesProvider(server.id).select(
                  (lines) => [
                    for (final id in lineIds)
                      lines.value
                              ?.firstWhereOrNull((line) => line.id == id)
                              ?.name ??
                          '#$id',
                  ].join(appLocalizations.panelRuleListSeparator),
                ),
              ),
            ),
          ),
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasLocalProfile = watchPanelVisitorProfile(ref, server, visitor.id);
    return ContextMenuRegion(
      menuBuilder: (_) => panelVisitorMenuItems(
        context,
        ref,
        server: server,
        visitor: visitor,
        hasLocalProfile: hasLocalProfile,
      ),
      child: DecorationListItem(
        title: Text(visitor.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: _notes(context, ref),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(
              value: visitor.isEnabled,
              semanticLabel: visitor.name,
              onChanged: visitor.canToggle
                  ? (enabled) => PanelVisitorCommands(
                      ref,
                      server,
                      visitor,
                    ).setEnabled(enabled)
                  : null,
            ),
            const DisclosureIndicator(),
          ],
        ),
        onPressed: () => openPanelVisitor(context, server, visitor),
      ),
    );
  }
}

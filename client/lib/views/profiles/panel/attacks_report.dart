import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_admin.dart';
import 'package:fl_clash/state.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/attacks_common.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

@visibleForTesting
Future<bool> Function(Uri uri) launchAttackReportMail = launchUrl;

/// The draft as a new message in the mail app; null without a recipient.
Uri? attackReportMailto(PanelAttackReport report) {
  if (report.to.isEmpty) {
    return null;
  }
  return Uri(
    scheme: 'mailto',
    path: report.to,
    query:
        'subject=${Uri.encodeComponent(report.subject)}'
        '&body=${Uri.encodeComponent(report.body)}',
  );
}

/// Everything a webmail user pastes, in one block.
String attackReportText(PanelAttackReport report) =>
    'To: ${report.to}\nSubject: ${report.subject}\n\n${report.body}';

/// One attacking address: what it did, where it is from, and a draft abuse
/// report to its network.
class PanelAttackerView extends ConsumerWidget {
  const PanelAttackerView({
    super.key,
    required this.serverId,
    required this.attacker,
    required this.lookupEnabled,
  });

  final String serverId;
  final PanelAttacker attacker;
  final bool lookupEnabled;

  Future<void> _openMail(AppLocalizations appLocalizations, Uri uri) async {
    final opened = await globalState.safeRun(() => launchAttackReportMail(uri));
    if (opened == false) {
      dialogs.showBanner(
        appLocalizations.panelAttackReportNoMailApp,
        level: BannerLevel.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final report = ref.watch(panelAttackReportProvider(serverId, attacker.ip));
    final draft = report.value;
    final mailto = draft == null ? null : attackReportMailto(draft);
    return PanelBackdrop(
      child: Scaffold(
        backgroundColor: SkyColors.of(context).clear,
        title: attacker.ip,
        primaryAction: IconButtonData(
          glyph: AppGlyphs.send,
          tooltip: appLocalizations.panelAttackReportOpenMail,
          onPressed: mailto == null
              ? null
              : () => unawaited(_openMail(appLocalizations, mailto)),
        ),
        iconActions: [
          IconButtonData(
            glyph: AppGlyphs.copy,
            tooltip: appLocalizations.panelAttackReportCopyAll,
            onPressed: draft == null
                ? null
                : () => dialogs.copy(attackReportText(draft)),
          ),
        ],
        menuItems: [
          PopupMenuItem(
            glyph: AppGlyphs.copy,
            label: appLocalizations.panelAttackCopyIp,
            onPressed: () => dialogs.copy(attacker.ip),
          ),
        ],
        body: ListView(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 16 + context.bottomInset,
          ),
          children: [
            generateSection(
              atTop: true,
              items: [
                _ValueItem(
                  title: appLocalizations.panelAttackStatHits,
                  value: attackCount(attacker.hits),
                ),
                _ValueItem(
                  title: appLocalizations.panelAttackFirstSeen,
                  value: attackTimeText(attacker.firstAt),
                ),
                _ValueItem(
                  title: appLocalizations.panelAttackLastSeenTitle,
                  value: attackTimeText(attacker.lastAt),
                ),
              ],
            ),
            generateSection(
              title: appLocalizations.panelAttackDid,
              items: [
                for (final count in sortAttackKinds(
                  attacker.kinds,
                  (count) => count.kind,
                ))
                  DecorationListItem(
                    leading: AttackKindSwatch(kind: count.kind, size: 14),
                    title: Text(attackKindLabel(appLocalizations, count.kind)),
                    trailing: Text(
                      appLocalizations.panelAttackHits(count.hits),
                      style: context.listSubtitleStyle.toTabular,
                    ),
                  ),
              ],
            ),
            generateSection(
              title: appLocalizations.panelAttackOrigin,
              items: _origin(context, appLocalizations),
            ),
            generateSection(
              title: appLocalizations.panelAttackReport,
              items: switch (draft) {
                final draft? => _report(context, draft),
                null when report.isLoading || !report.hasError => [
                  panelSectionNote(context),
                ],
                null => [
                  DecorationListItem(
                    title: Text(
                      panelErrorMessage(report.error!),
                      style: AppTextStyle.body.of(context).toLight,
                    ),
                    trailing: DetailButton(
                      glyph: AppGlyphs.refresh,
                      tooltip: appLocalizations.retry,
                      onPressed: () => ref.invalidate(
                        panelAttackReportProvider(serverId, attacker.ip),
                      ),
                    ),
                  ),
                ],
              },
              footer:
                  '${appLocalizations.panelAttackReportIntro}\n'
                  '${appLocalizations.panelAttackReportHint}',
              last: true,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _origin(
    BuildContext context,
    AppLocalizations appLocalizations,
  ) {
    if (!attacker.lookedUp) {
      return [
        DecorationListItem(
          title: Text(
            attackerOrigin(
              appLocalizations,
              attacker,
              lookupEnabled: lookupEnabled,
            ),
            style: AppTextStyle.body.of(context).toLight,
          ),
        ),
      ];
    }
    final abuseEmail = attacker.abuseEmail;
    return [
      _ValueItem(
        title: appLocalizations.panelAttackCountry,
        value: attacker.country.isEmpty
            ? appLocalizations.unknown
            : attackCountryText(appLocalizations, attacker.country),
        stacked: true,
      ),
      if (attacker.network.isNotEmpty)
        _ValueItem(
          title: appLocalizations.panelAttackNetwork,
          value: attacker.network,
          stacked: true,
        ),
      if (attacker.netRange.isNotEmpty)
        _ValueItem(
          title: appLocalizations.panelAttackNetRange,
          value: attacker.netRange,
          stacked: true,
        ),
      if (attacker.registry.isNotEmpty)
        _ValueItem(
          title: appLocalizations.panelAttackRegistry,
          value: attacker.registry,
          stacked: true,
        ),
      if (abuseEmail.isEmpty)
        _ValueItem(
          title: appLocalizations.panelAttackAbuseContact,
          value: appLocalizations.panelAttackNoAbuse,
          stacked: true,
        )
      else
        _CopyItem(
          title: appLocalizations.panelAttackAbuseContact,
          value: abuseEmail,
          tooltip: appLocalizations.panelAttackCopyEmail,
        ),
    ];
  }

  List<Widget> _report(BuildContext context, PanelAttackReport draft) {
    final appLocalizations = context.appLocalizations;
    final warning = context.colorScheme.warning;
    return [
      if (draft.to.isEmpty)
        DecorationListItem(
          alignment: ListRowAlignment.top,
          leading: GlyphIcon(AppGlyphs.warning, color: warning),
          title: Text(
            lookupEnabled
                ? appLocalizations.panelAttackReportNoAddress
                : appLocalizations.panelAttackReportLookupOff,
          ),
        )
      else
        _CopyItem(
          title: appLocalizations.panelAttackReportTo,
          value: draft.to,
          tooltip: appLocalizations.copy,
        ),
      _CopyItem(
        title: appLocalizations.panelAttackReportSubject,
        value: draft.subject,
        tooltip: appLocalizations.copy,
      ),
      _CopyItem(
        title: appLocalizations.panelAttackReportBody,
        value: draft.body,
        tooltip: appLocalizations.copy,
        selectable: true,
      ),
    ];
  }
}

/// A short [value] trails its title; a [stacked] one sits under it.
class _ValueItem extends StatelessWidget {
  const _ValueItem({
    required this.title,
    required this.value,
    this.stacked = false,
  });

  final String title;
  final String value;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    if (stacked) {
      return DecorationListItem(
        alignment: ListRowAlignment.top,
        title: Text(title),
        subtitle: EmojiText(value),
      );
    }
    return DecorationListItem(
      title: Text(title),
      trailing: Text(value, style: context.listSubtitleStyle.toTabular),
    );
  }
}

class _CopyItem extends StatelessWidget {
  const _CopyItem({
    required this.title,
    required this.value,
    required this.tooltip,
    this.selectable = false,
  });

  final String title;
  final String value;
  final String tooltip;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    return ContextMenuRegion(
      menuItems: [
        PopupMenuItem(
          glyph: AppGlyphs.copy,
          label: tooltip,
          onPressed: () => dialogs.copy(value),
        ),
      ],
      child: DecorationListItem(
        alignment: ListRowAlignment.top,
        title: Text(title),
        subtitle: selectable ? SelectableText(value) : Text(value),
        trailing: DetailButton(
          glyph: AppGlyphs.copy,
          tooltip: tooltip,
          onPressed: () => dialogs.copy(value),
        ),
      ),
    );
  }
}

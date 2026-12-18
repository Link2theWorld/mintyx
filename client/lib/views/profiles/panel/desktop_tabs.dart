import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/l10n/l10n.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/destinations.dart';
import 'package:fl_clash/views/profiles/panel/lines.dart';
import 'package:fl_clash/views/profiles/panel/sign_in.dart';
import 'package:fl_clash/views/profiles/panel/visitors.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

IconButtonData panelAddLineAction(BuildContext context, PanelServer server) =>
    IconButtonData(
      glyph: AppGlyphs.add,
      tooltip: context.appLocalizations.panelAddLine,
      onPressed: () => openPanelLineEditor(context, server),
    );

IconButtonData panelAddVisitorAction(
  BuildContext context,
  PanelServer server,
) => IconButtonData(
  glyph: AppGlyphs.add,
  tooltip: context.appLocalizations.panelAddVisitor,
  onPressed: () => openPanelVisitorEditor(context, server),
);

/// The panel's lines, a page of the desktop of their own.
class PanelLinesTab extends ConsumerWidget {
  const PanelLinesTab({super.key, required this.server, this.titled = true});

  final PanelServer server;

  /// False in a window of its own, whose bar carries the title and add button.
  final bool titled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final lines = ref.watch(panelLinesProvider(server.id));
    return _TabPage(
      top: titled ? context.sectionsTopPadding : context.contentTopPadding,
      slivers: _section(
        context,
        title: titled ? appLocalizations.panelLines : null,
        value: lines,
        empty: appLocalizations.panelLinesEmpty,
        footer: switch (lines.value) {
          final lines? => _firewallReminder(appLocalizations, lines),
          null => null,
        },
        actions: [if (titled) panelAddLineAction(context, server)],
        itemBuilder: (line) =>
            PanelLineItem(key: ValueKey(line.id), server: server, line: line),
      ),
    );
  }
}

/// The panel's visitors, reloaded every 30 seconds while in view.
class PanelVisitorsTab extends ConsumerWidget {
  const PanelVisitorsTab({super.key, required this.server, this.titled = true});

  final PanelServer server;

  final bool titled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appLocalizations = context.appLocalizations;
    final visitors = ref.watch(panelVisitorsProvider(server.id));
    return PanelVisitorsPolling(
      serverId: server.id,
      child: _TabPage(
        top: titled ? context.sectionsTopPadding : context.contentTopPadding,
        slivers: _section(
          context,
          title: titled ? appLocalizations.panelVisitors : null,
          value: visitors,
          empty: appLocalizations.panelVisitorsEmpty,
          actions: [if (titled) panelAddVisitorAction(context, server)],
          itemBuilder: (visitor) => PanelVisitorItem(
            key: ValueKey(visitor.id),
            server: server,
            visitor: visitor,
          ),
        ),
      ),
    );
  }
}

/// The management pages as a home screen of tiles, with the panel's sign-in
/// under them.
class PanelManageGrid extends ConsumerWidget {
  const PanelManageGrid({
    super.key,
    required this.server,
    required this.onOpen,
  });

  final PanelServer server;
  final ValueChanged<PanelManagePage> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signsIn = ref.watch(loginKeysProvider) != null;
    return _TabPage(
      top: context.contentTopPadding,
      slivers: [
        SliverToBoxAdapter(child: _ManageTiles(onOpen: onOpen)),
        if (signsIn)
          SliverToBoxAdapter(child: PanelSignInSection(server: server)),
      ],
    );
  }
}

class _TabPage extends StatelessWidget {
  const _TabPage({required this.top, required this.slivers});

  final double top;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: context.listInsets.page().copyWith(
            top: top,
            bottom: 16 + context.bottomInset,
          ),
          sliver: SliverMainAxisGroup(slivers: slivers),
        ),
      ],
    );
  }
}

List<Widget> _section<T>(
  BuildContext context, {
  required String? title,
  required AsyncValue<List<T>> value,
  required String empty,
  required List<IconButtonData> actions,
  required Widget Function(T item) itemBuilder,
  String? footer,
}) {
  final items = value.value;
  if (items == null) {
    return [
      SliverToBoxAdapter(
        child: generateSection(
          title: title,
          atTop: title == null,
          actions: actions,
          items: [panelSectionNote(context, error: value.error)],
        ),
      ),
    ];
  }
  if (items.isEmpty) {
    return [
      SliverToBoxAdapter(
        child: generateSection(
          title: title,
          atTop: title == null,
          actions: actions,
          items: [
            DecorationListItem(
              title: Text(empty, style: AppTextStyle.body.of(context).toLight),
            ),
          ],
        ),
      ),
    ];
  }
  return [
    generateSliverSection(
      title: title,
      atTop: title == null,
      actions: actions,
      footer: footer,
      items: items,
      itemBuilder: itemBuilder,
    ),
  ];
}

String? _firewallReminder(
  AppLocalizations appLocalizations,
  List<PanelLine> lines,
) {
  final blocked = lines
      .where(
        (line) =>
            line.enabled &&
            (line.firewall == 'closed' || line.firewall == 'unknown'),
      )
      .toList();
  if (blocked.isEmpty) {
    return null;
  }
  final rules = blocked
      .map((line) => '${line.port}/${line.network}')
      .join(appLocalizations.panelRuleListSeparator);
  return blocked.any((line) => line.firewall == 'unknown')
      ? appLocalizations.panelLinesFirewallUnknown(rules)
      : appLocalizations.panelLinesFirewallClosed(rules);
}

/// The narrowest a tile stands, its label's room included.
const _tileExtent = 92.0;
const _minTileColumns = 3;
const _maxTileColumns = 5;

/// iOS's app icon on a phone.
const _tilePlate = 60.0;
const _tileGlyph = 28.0;
const _tileLabelGap = 8.0;
const _tileRowGap = 20.0;

/// As many tiles a row as the width holds, three to five, spread over rows of
/// even length so no row ends with one tile under a full row.
class _ManageTiles extends StatelessWidget {
  const _ManageTiles({required this.onOpen});

  final ValueChanged<PanelManagePage> onOpen;

  @override
  Widget build(BuildContext context) {
    const pages = PanelManagePage.values;
    return WidthBuilder(
      builder: (context, width) {
        final fits = (width / _tileExtent).floor().clamp(
          _minTileColumns,
          _maxTileColumns,
        );
        final rows = (pages.length / fits).ceil();
        final columns = (pages.length / rows).ceil();
        return Column(
          spacing: _tileRowGap,
          children: [
            for (var start = 0; start < pages.length; start += columns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var index = start; index < start + columns; index++)
                    Expanded(
                      child: index < pages.length
                          ? _ManageTile(
                              page: pages[index],
                              onPressed: () => onOpen(pages[index]),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// A rounded square holding the page's glyph, its name under it; the whole
/// tile swells under a press and lifts under a pointer.
class _ManageTile extends StatelessWidget {
  const _ManageTile({required this.page, required this.onPressed});

  final PanelManagePage page;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return ElasticPress(
      child: ElasticHover(
        child: MergeSemantics(
          child: Column(
            spacing: _tileLabelGap,
            children: [
              PressSurface(
                fill: context.raisedSurfaceLevel.colorOf(colorScheme),
                shape: AppShape.md,
                look: PressLook.none,
                onPressed: onPressed,
                child: SizedBox.square(
                  dimension: _tilePlate,
                  child: Center(
                    child: GlyphIcon(
                      page.glyph,
                      fill: 1,
                      size: _tileGlyph,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
              GestureDetector(
                onTap: onPressed,
                excludeFromSemantics: true,
                child: Text(
                  page.label(context.appLocalizations),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.footnote
                      .of(context)
                      .copyWith(color: colorScheme.onSurface),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

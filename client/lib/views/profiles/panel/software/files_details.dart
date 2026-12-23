import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/files_icon.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' show posix;

Future<void> showPanelFileDetails(
  BuildContext context, {
  required String serverId,
  required String path,
  required PanelFileEntry entry,
}) => showFormSheet<void>(
  context: context,
  props: panelSheetProps(context),
  builder: (_) => _Details(serverId: serverId, path: path, entry: entry),
);

class _Details extends ConsumerWidget {
  const _Details({
    required this.serverId,
    required this.path,
    required this.entry,
  });

  final String serverId;
  final String path;
  final PanelFileEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.appLocalizations;
    final type = PanelFileType.of(entry);
    final inside = entry.kind == 'dir'
        ? ref.watch(panelFolderProvider(serverId, path)).value
        : null;
    final facts = [
      (
        l.contentKind,
        switch (entry.kind) {
          'link' => l.panelFilesKindLink,
          'other' => l.panelFilesKindSpecial,
          _ => type.label(l),
        },
      ),
      if (entry.isLink)
        (l.panelFilesPointsTo, panelShownFileName(entry.target)),
      if (inside != null)
        (l.panelFilesInside, l.itemsCount(inside.entries.length)),
      if (entry.kind == 'file') (l.panelFilesSize, entry.size.traffic.show),
      if (entry.modifiedAt case final time?)
        (l.panelFilesChanged, time.showMinute),
      (l.panelFilesLocation, panelShownFileName(posix.dirname(path))),
      if (entry.owner.isNotEmpty) (l.panelFilesOwner, entry.owner),
      if (!entry.isLink && entry.mode.isNotEmpty) ...[
        (l.panelFilesWhoReads, entry.readers.label(l)),
        (l.panelFilesWhoWrites, entry.writers.label(l)),
      ],
    ];
    return Scaffold(
      title: l.panelFilesDetails,
      body: SingleChildScrollView(
        padding: context.listInsets.page().copyWith(
          top: context.contentTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Column(
              spacing: 8,
              children: [
                PanelFileIcon(type: type, size: 72, isLink: entry.isLink),
                SelectableText(
                  entry.shownName,
                  textAlign: TextAlign.center,
                  style: AppTextStyle.headline.of(context),
                ),
              ],
            ),
            generateGroup([
              for (final (label, value) in facts)
                DecorationListItem(
                  title: Text(label),
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 240),
                    child: Text(value, textAlign: TextAlign.end),
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}

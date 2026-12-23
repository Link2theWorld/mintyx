import 'dart:async';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/widgets.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' show posix;

const panelHomeFolder = '/root';
const _maxFolderName = 200;

/// Control characters, and what the panel writes for a byte that is not UTF-8:
/// a command line cannot say either.
final _unspeakable = RegExp('[\\x00-\\x1f\\x7f\uEF80-\uEFFF]');

/// Asks which of the server's folders to use, from [start] on; null when the
/// user backs out.
Future<String?> showPanelFolderPicker(
  BuildContext context, {
  required String serverId,
  String start = panelHomeFolder,
}) => showFormSheet<String>(
  context: context,
  props: panelSheetProps(context),
  builder: (_) => _FolderPicker(serverId: serverId, start: start),
);

class _FolderPicker extends ConsumerStatefulWidget {
  const _FolderPicker({required this.serverId, required this.start});

  final String serverId;
  final String start;

  @override
  ConsumerState<_FolderPicker> createState() => _FolderPickerState();
}

class _FolderPickerState extends ConsumerState<_FolderPicker> {
  late var _path = widget.start;

  void _enter(String path) => setState(() => _path = path);

  void _backOutOfMissing(Object? error) {
    if (error is PanelException &&
        error.code == 'not_found' &&
        !error.isOutdated &&
        _path != '/') {
      _enter(posix.dirname(_path));
    }
  }

  bool _shows(PanelFileEntry entry) =>
      (entry.kind == 'dir' || entry.targetKind == 'dir') &&
      !entry.name.startsWith('.') &&
      !_unspeakable.hasMatch(entry.name);

  Future<void> _create() async {
    final l = context.appLocalizations;
    final name = await showFloatingDialog<String>(
      context: context,
      child: InputDialog(
        title: l.panelAuditActionFileFolder,
        value: '',
        maxLength: _maxFolderName,
        validator: (value) {
          final name = value?.trim() ?? '';
          return name.isEmpty ||
                  name.startsWith('.') ||
                  name.contains(RegExp(r'[/\x00-\x1f]'))
              ? l.panelAgentFolderNameInvalid
              : null;
        },
      ),
    );
    if (name == null || !mounted) {
      return;
    }
    final path = posix.join(_path, name.trim());
    final created = await panelRun(
      () => ref
          .read(panelDeskProvider.notifier)
          .createFolder(widget.serverId, path),
    );
    if (created && mounted) {
      _enter(path);
    }
  }

  Widget _row({
    required Glyph glyph,
    required String label,
    required VoidCallback onPressed,
    bool enters = true,
  }) => DecorationListItem(
    leading: GlyphIcon(glyph),
    title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    trailing: enters ? const DisclosureIndicator() : null,
    onPressed: onPressed,
  );

  Widget _list(PanelFolder folder) {
    final l = context.appLocalizations;
    final names = [
      for (final entry in folder.entries)
        if (_shows(entry)) entry.name,
    ];
    return PrismListView(
      padding: context.listInsets.page().copyWith(
        top: context.contentTopPadding,
        bottom: 20 + context.bottomInset,
      ),
      itemCount: 1,
      itemBuilder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(
            _path,
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
          generateGroup([
            if (_path != '/')
              _row(
                glyph: AppGlyphs.arrowUp,
                label: l.panelSiteFolderUp,
                enters: false,
                onPressed: () => _enter(posix.dirname(_path)),
              ),
            for (final name in names)
              _row(
                glyph: AppGlyphs.folder,
                label: name,
                onPressed: () => _enter(posix.join(_path, name)),
              ),
          ]),
          if (names.isEmpty)
            PanelEmptyState(
              glyph: AppGlyphs.folder,
              title: l.panelSiteFolderNone,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final provider = panelFolderProvider(widget.serverId, _path);
    ref.listen(provider, (_, next) => _backOutOfMissing(next.error));
    final folder = ref.watch(provider);
    return Scaffold(
      title: l.panelAgentPickFolder,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.add,
          tooltip: l.panelAuditActionFileFolder,
          onPressed: folder.hasValue ? () => unawaited(_create()) : null,
        ),
      ],
      confirmationAction: IconButtonData(
        glyph: AppGlyphs.check,
        tooltip: l.panelSiteFolderUse,
        onPressed: folder.hasValue
            ? () => Navigator.of(context).pop(_path)
            : null,
      ),
      body: PanelAsyncBody(
        value: folder,
        onRetry: () => ref.invalidate(provider),
        builder: _list,
      ),
    );
  }
}

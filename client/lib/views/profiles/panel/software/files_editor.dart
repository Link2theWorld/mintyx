import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpStatus;

import 'package:code_forge/code_forge.dart'
    show CodeForgeKeyboardShortcuts, UndoRedoController;
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/panel_client.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/pages/editor.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/providers/panel.dart';
import 'package:fl_clash/providers/panel_desk.dart';
import 'package:fl_clash/ui/icons/icons.dart';
import 'package:fl_clash/views/profiles/panel/common.dart';
import 'package:fl_clash/views/profiles/panel/software/files_model.dart';
import 'package:fl_clash/widgets/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' show posix;
import 'package:rust_api/rust_api.dart' show isRustLibInitialized;

enum _Conflict { reload, overwrite }

/// Edits a text file of the server in place, starting from [file].
class PanelFileEditor extends ConsumerStatefulWidget {
  const PanelFileEditor({
    super.key,
    required this.serverId,
    required this.path,
    required this.file,
  });

  final String serverId;
  final String path;
  final PanelTextFile file;

  @override
  ConsumerState<PanelFileEditor> createState() => _PanelFileEditorState();
}

class _PanelFileEditorState extends ConsumerState<PanelFileEditor> {
  final _editorKey = GlobalKey<EditorViewState>();
  final _undo = UndoRedoController();
  late var _revision = widget.file.revision;

  /// The editor keeps lines by themselves, so a file from Windows would lose
  /// how it ends them.
  late var _windowsLines = _hasWindowsLines(widget.file.text);
  CodeForgeDocument? _document;
  int? _savedVersion;
  var _saving = false;
  var _agreed = false;
  var _bar = (dirty: false, undo: false, redo: false);

  /// Most of them, not any: one stray would turn a whole script into lines the
  /// server cannot run.
  static bool _hasWindowsLines(String text) =>
      '\r\n'.allMatches(text).length * 2 > '\n'.allMatches(text).length;

  bool get _dirty {
    final controller = _editorKey.currentState?.controller;
    if (controller == null) {
      return false;
    }
    final saved = _savedVersion;
    return saved == null
        ? controller.isModified
        : controller.isComposingActive || controller.contentVersion != saved;
  }

  @override
  void initState() {
    super.initState();
    _undo.addListener(_syncBar);
    if (isRustLibInitialized) {
      unawaited(_show(widget.file));
    }
  }

  @override
  void dispose() {
    _undo.dispose();
    _document?.dispose();
    super.dispose();
  }

  Future<void> _show(PanelTextFile file) async {
    final document = await CodeForgeDocument.fromText(file.text);
    if (!mounted) {
      document.dispose();
      return;
    }
    final previous = _document;
    setState(() {
      _document = document;
      _revision = file.revision;
      _windowsLines = _hasWindowsLines(file.text);
      _savedVersion = null;
    });
    previous?.dispose();
  }

  void _syncBar() {
    final next = (dirty: _dirty, undo: _undo.canUndo, redo: _undo.canRedo);
    if (mounted && next != _bar) {
      setState(() => _bar = next);
    }
  }

  void _onReady() {
    _editorKey.currentState?.controller?.addListener(_syncBar);
    _syncBar();
  }

  Future<PanelTextFile> _latest() async => (await ref.read(
    panelApiProvider(widget.serverId).future,
  )).textFile(widget.path);

  /// Whether the text is on the server now.
  Future<bool> _save() async {
    final controller = _editorKey.currentState?.controller;
    if (controller == null || _saving) {
      return false;
    }
    controller.commitComposition();
    if (!_dirty) {
      return true;
    }
    setState(() => _saving = true);
    var saved = false;
    await panelRun(() async {
      if (!_agreed) {
        if (!await _askSave() || !mounted) {
          return;
        }
        setState(() => _agreed = true);
      }
      final version = controller.contentVersion;
      var text = await controller.readText();
      if (_windowsLines) {
        text = text.replaceAll(RegExp(r'\r?\n'), '\r\n');
      }
      if (utf8.encode(text).length > panelMaxTextBytes) {
        throw MessageException(currentAppLocalizations.panelFilesTextTooLarge);
      }
      if (!await _write(text)) {
        return;
      }
      saved = true;
      _savedVersion = version;
    });
    if (mounted) {
      setState(() => _saving = false);
      _syncBar();
    }
    return saved;
  }

  Future<bool> _askSave() async {
    final l = currentAppLocalizations;
    return await dialogs.showMessage(
          title: panelShownFileName(posix.basename(widget.path)),
          message: TextSpan(text: l.panelFilesSaveTip),
          confirmText: l.save,
        ) ??
        false;
  }

  /// False once the user chose otherwise.
  Future<bool> _write(String text) async {
    final desk = ref.read(panelDeskProvider.notifier);
    Future<void> put(String revision) async {
      _revision = await desk.saveTextFile(
        widget.serverId,
        widget.path,
        text: text,
        revision: revision,
      );
    }

    try {
      await put(_revision);
      return true;
    } on PanelException catch (error) {
      final gone = error.status == HttpStatus.notFound && !error.isOutdated;
      if (!gone && !error.conflictsOn('revision')) {
        rethrow;
      }
      final choice = await _askConflict(gone: gone);
      if (choice == null) {
        return false;
      }
      if (gone) {
        await put('');
        return true;
      }
      final latest = await _latest();
      if (choice == _Conflict.overwrite) {
        await put(latest.revision);
        return true;
      }
      await _show(latest);
      return false;
    }
  }

  Future<_Conflict?> _askConflict({required bool gone}) {
    final l = currentAppLocalizations;
    return dialogs.showChoices<_Conflict>(
      title: panelShownFileName(posix.basename(widget.path)),
      message: TextSpan(
        text: gone ? l.panelFilesEditGone : l.panelFilesEditConflict,
      ),
      choices: [
        if (!gone) (_Conflict.reload, l.panelFilesReload),
        (_Conflict.overwrite, gone ? l.save : l.panelFilesOverwrite),
      ],
    );
  }

  Future<bool> _onPop(BuildContext context) async {
    _editorKey.currentState?.controller?.commitComposition();
    if (_saving) {
      return false;
    }
    if (!_dirty) {
      return true;
    }
    final l = currentAppLocalizations;
    return switch (await dialogs.showChoices<bool>(
      title: panelShownFileName(posix.basename(widget.path)),
      message: TextSpan(text: l.saveChanges),
      choices: [(false, l.panelFilesDiscard), (true, l.save)],
    )) {
      true => _saveAgreed(),
      false => true,
      null => false,
    };
  }

  Future<bool> _saveAgreed() {
    _agreed = true;
    return _save();
  }

  void _search() => _editorKey.currentState?.search();

  Widget _title(BuildContext context) {
    final l = context.appLocalizations;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Flexible(
          child: Text(
            panelShownFileName(posix.basename(widget.path)),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (_bar.dirty)
          HoverTooltip(
            message: l.panelFilesEdited,
            child: Semantics(
              label: l.panelFilesEdited,
              child: SizedBox.square(
                dimension: 9,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.colorScheme.primary,
                    shape: AppShape.circle,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  List<PopupMenuItem> _menu(BuildContext context) {
    final l = context.appLocalizations;
    final wraps = ref.watch(
      appSettingProvider.select((state) => state.editorLineWrap),
    );
    final fontSize = ref.watch(
      appSettingProvider.select((state) => state.editorFontSize),
    );
    final settings = ref.read(appSettingProvider.notifier);
    return [
      PopupMenuItem(
        glyph: AppGlyphs.undo,
        label: l.undo,
        onPressed: _bar.undo ? _undo.undo : null,
      ),
      PopupMenuItem(
        glyph: AppGlyphs.redo,
        label: l.redo,
        onPressed: _bar.redo ? _undo.redo : null,
      ),
      PopupMenuItem(
        glyph: AppGlyphs.textSize,
        label: l.fontSize,
        subItems: [
          for (final size in EditorFontSize.values)
            PopupMenuItem(
              label: switch (size) {
                EditorFontSize.standard => l.standard,
                EditorFontSize.large => l.large,
                EditorFontSize.extraLarge => l.extraLarge,
              },
              checked: size == fontSize,
              onPressed: () => settings.update(
                (state) => state.copyWith(editorFontSize: size),
              ),
            ),
        ],
      ),
      PopupMenuItem(
        glyph: AppGlyphs.wrap,
        label: l.lineWrap,
        checked: wraps,
        onPressed: () =>
            settings.update((state) => state.copyWith(editorLineWrap: !wraps)),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.appLocalizations;
    final find = CodeForgeKeyboardShortcuts.forPlatform(defaultTargetPlatform);
    return PopGuard(
      onPop: _bar.dirty || _saving ? _onPop : null,
      child: PanelBackdrop(
        child: CallbackShortcuts(
          bindings: {
            controlSingleActivator(LogicalKeyboardKey.keyS): () =>
                unawaited(_save()),
            find.showFindBar: _search,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              titleWidget: _title(context),
              iconActions: [
                IconButtonData(
                  glyph: AppGlyphs.search,
                  tooltip: l.search,
                  onPressed: _document == null ? null : _search,
                ),
              ],
              confirmationAction: IconButtonData(
                glyph: AppGlyphs.check,
                tooltip: l.save,
                isLoading: _saving && _agreed,
                onPressed: _bar.dirty && !_saving
                    ? () => unawaited(_save())
                    : null,
              ),
              menuItems: _menu(context),
              body: AbsorbPointer(
                absorbing: _saving,
                child: EditorView(
                  key: _editorKey,
                  document: _document,
                  language: panelFileLanguage(widget.path),
                  // Holds no keys, so the app's own words are not offered.
                  schema: EditorSchema.shareLinks,
                  undoController: _undo,
                  onReady: _onReady,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
